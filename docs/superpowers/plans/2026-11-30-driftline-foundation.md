# Driftline Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A working, signed Driftline.app that gets permissions right, reads Roblox's log safely in the background, sends biome alerts (macOS + Discord), sends input to Roblox through a ⌘-proof choke point, and records capture sessions for the fishing/merchant work that follows.

**Architecture:** Swift Package with three targets: `DriftlineCore` (pure logic, no UI, fully checked), `Driftline` (SwiftUI menu-bar app + macOS platform glue, verified manually), `checks` (our own test runner, because `swift test` needs full Xcode and this Mac has only Command Line Tools). Platform code depends on Core; Core never imports AppKit/ScreenCaptureKit.

**Tech Stack:** Swift 6 (tools 6.0, language mode 6), SwiftUI, AppKit, ScreenCaptureKit, CoreGraphics (CGEvent), Carbon (`RegisterEventHotKey`), IOKit (power assertion), URLSession. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-11-30-sols-rng-macro-design.md`

**Scope:** This is plan 1 of 3. Plan 2 (vision layer, calibration/debug view, navigator, fishing loop, and the running supervisor loop that applies `SupervisorPolicy`) and plan 3 (merchant detection) are written after the owner's captures exist, because their detectors depend on what the screen actually shows.

## Global Constraints

- Minimum macOS 14; universal binary (arm64 + x86_64).
- No third-party packages.
- Bundle id `io.github.driftline.app` (placeholder until the owner names their GitHub account); app name `Driftline`.
- Data directory: `~/Library/Application Support/Driftline/` containing `config.json`, `routes/`, `templates/`, `logs/`, `captures/`.
- **No input event may ever carry ⌘ (or any modifier flag) to Roblox.** All synthetic input goes through `KeySanitizer`.
- **Never parse Roblox log history at launch**; start reading at end of file, on a background queue.
- Never block the main thread on file I/O, parsing, networking or capture.
- Network: only GitHub release check (notify only, never self-install) and user-configured Discord webhook URLs.
- Signing: stable self-signed certificate named `Driftline Self-Signed`; fall back to ad-hoc with a printed warning.
- Start/stop hotkeys default F1 / F2 (configurable).
- Character reset sequence: Esc → R → Enter. Reset budget: max 5 resets per rolling 10 minutes, then stop + alert.
- Tests: `swift run checks` must print `PASS`/`FAIL` lines and exit non-zero on any failure.

## Review Focus

1. **Roblox starts a new session while Driftline runs** (new `*_last.log` file appears) → tailer switches to the newest file within 2 s and keeps emitting events. Test in Task 4.
2. **Huge Roblox log at launch (75 MB+)** → Driftline opens instantly; nothing before the launch moment is parsed. Test in Task 4 (100k-line file, tailer reports zero historical events and starts in < 0.5 s).
3. **Line written in two chunks** (no trailing newline yet) → held until the newline arrives, then parsed once. Test in Task 4.
4. **Discord webhook bad URL / 404 / 429 rate limit** → no crash, error surfaced in UI, 429 honors `retry_after`, alerts not lost or duplicated. Test in Task 6.
5. **Corrupted or partial `config.json`** (from older version or hand-edit) → missing keys take defaults, unreadable file is renamed `config.broken-<timestamp>.json` and defaults are used. Test in Task 2.

---

### Task 1: Repository scaffold and check runner

**Files:**
- Create: `Package.swift`, `.gitignore`, `LICENSE` (MIT), `Sources/DriftlineCore/DriftlineCore.swift`, `Sources/Driftline/DriftlineApp.swift`, `Sources/checks/main.swift`, `Sources/checks/Check.swift`, `Sources/checks/CoreSmokeChecks.swift`

**Interfaces:**
- Produces: `CheckRunner` in `Sources/checks/Check.swift`:
  - `@MainActor final class CheckRunner { func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") ; func run(_ suite: String, _ body: () throws -> Void); func runAsync(_ suite: String, _ body: () async throws -> Void) async; var failures: Int }`
  - `main.swift` calls every suite, prints `N passed, M failed`, `exit(failures == 0 ? 0 : 1)`.
  - `DriftlineCore.version: String = "0.1.0"`.

- [ ] **Step 1:** `git init`; `.gitignore` with `.build/`, `*.app`, `dist/`, `.DS_Store`, `*.p12`.
- [ ] **Step 2:** `Package.swift` (tools 6.0, `.macOS(.v14)`): library target `DriftlineCore`; executable target `Driftline` depending on `DriftlineCore`, linker settings for `ScreenCaptureKit`, `Carbon`, `IOKit`; executable target `checks` depending on `DriftlineCore`.
- [ ] **Step 3: Write the smoke check** in `CoreSmokeChecks.swift`: `check("version is semver", DriftlineCore.version.split(separator: ".").count == 3)`, plus a deliberately failing check guarded behind env `DRIFTLINE_SELFTEST_FAIL=1` (`check("runner reports failure", false)`).
- [ ] **Step 4:** `swift run checks` → `PASS version is semver`, exit 0. `DRIFTLINE_SELFTEST_FAIL=1 swift run checks; echo $?` → a `FAIL` line and `1`.
- [ ] **Step 5:** `Driftline` target: minimal `@main struct DriftlineApp: App` with an empty `MenuBarExtra("Driftline", systemImage: "fish")`. `swift build` succeeds.
- [ ] **Step 6: Commit** `chore: scaffold package, app shell and check runner`.

### Task 2: Configuration

**Files:**
- Create: `Sources/DriftlineCore/Config/AppConfig.swift`, `Sources/DriftlineCore/Config/ConfigStore.swift`, `Sources/checks/ConfigChecks.swift`

**Interfaces:**
- Produces:
  - `public struct AppConfig: Codable, Equatable, Sendable` with fields: `startHotkey: HotkeySpec` (default F1), `stopHotkey: HotkeySpec` (default F2), `webhooks: [WebhookConfig]` (default `[]`), `notifyBiomes: Set<String>` (default `[]` = all non-NORMAL), `macNotifications: Bool` (true), `resetBudget: ResetBudgetConfig` (`maxResets: 5, windowSeconds: 600`), `userInputPauseSeconds: Double` (3.0), `captureIntervalSeconds: Double` (2.0), `checkForUpdates: Bool` (true).
  - `public struct HotkeySpec: Codable, Equatable, Sendable { public var keyCode: UInt16; public var name: String }` — F1 = 122, F2 = 120.
  - `public struct WebhookConfig: Codable, Equatable, Sendable { var name: String; var url: String; var enabled: Bool; var biomes: Bool; var merchants: Bool; var errors: Bool }`
  - `public struct ConfigStore: Sendable { init(directory: URL); func load() -> (config: AppConfig, warning: String?); func save(_ c: AppConfig) throws }` — decoding uses `decodeIfPresent` for every field so missing keys get defaults; atomic writes.

- [ ] **Step 1: Write failing checks** in `ConfigChecks.swift` (each uses a fresh temp dir):
  - `load on empty dir returns defaults, no warning` → `config == AppConfig()`, `warning == nil`.
  - `save then load round-trips`.
  - `partial json keeps given keys and defaults the rest`: file `{"userInputPauseSeconds": 7}` → `userInputPauseSeconds == 7`, `startHotkey.keyCode == 122`.
  - `garbage file is moved aside`: file `not json` → returns defaults, `warning` non-nil, a file matching `config.broken-*.json` exists, `config.json` absent until next save.
- [ ] **Step 2:** `swift run checks` → these FAIL (types missing → build error counts as fail).
- [ ] **Step 3:** Implement `AppConfig`, `HotkeySpec`, `WebhookConfig`, `ResetBudgetConfig` and `ConfigStore` as specified.
- [ ] **Step 4:** `swift run checks` → all PASS.
- [ ] **Step 5: Commit** `feat(core): config with defaults, partial decode and broken-file recovery`.

### Task 3: Roblox log line parser

**Files:**
- Create: `Sources/DriftlineCore/RobloxLog/RobloxLogEvent.swift`, `Sources/DriftlineCore/RobloxLog/BloxstrapParser.swift`, `Sources/checks/ParserChecks.swift`

**Interfaces:**
- Produces:
  - `public enum RobloxLogEvent: Equatable, Sendable { case biome(String); case equipped(String?); case inMainMenu }`
  - `public enum BloxstrapParser { public static func parse(line: String) -> [RobloxLogEvent] }` — finds `[BloxstrapRPC] ` then JSON; ignores lines without it and malformed JSON; `command` must be `SetRichPresence`. From `data.largeImage.hoverText` → `.biome(text)`; from `data.state`: `"In Main Menu"` → `.inMainMenu`, `Equipped "X"` → `.equipped("X")`, `Equipped _None_` → `.equipped(nil)`.
  - `public struct BiomeTracker: Sendable { mutating func ingest(_ e: RobloxLogEvent) -> BiomeChange? }` with `public struct BiomeChange: Equatable, Sendable { let from: String?; let to: String }` — emits only on change; first biome seen emits with `from: nil`.

- [ ] **Step 1: Write failing checks** using these real lines (prefix as in Roblox logs):
  - `2026-11-30T13:07:40.123Z,1.0,f4cc9300,6 [FLog::Output] [BloxstrapRPC] {"command":"SetRichPresence","data":{"state":"Equipped \"Arcane_Dark\"","largeImage":{"hoverText":"WINDY","assetId":1}}}` → `[.equipped("Arcane_Dark"), .biome("WINDY")]` (order: state first, then biome).
  - same with `"state":"In Main Menu"` and `"hoverText":"NORMAL"` → `[.inMainMenu, .biome("NORMAL")]`.
  - `"hoverText":"モンストロ"` → contains `.biome("モンストロ")`.
  - `"state":"Equipped _None_"` → contains `.equipped(nil)`.
  - non-RPC line, truncated JSON, `"command":"SetLaunchData"` → `[]`.
  - `BiomeTracker`: NORMAL, NORMAL, WINDY, WINDY, NORMAL → changes `[(nil→NORMAL), (NORMAL→WINDY), (WINDY→NORMAL)]`.
- [ ] **Step 2:** `swift run checks` → FAIL.
- [ ] **Step 3:** Implement with `JSONSerialization` (or small `Decodable` structs) on the substring after the marker.
- [ ] **Step 4:** `swift run checks` → PASS.
- [ ] **Step 5: Commit** `feat(core): parse Sol's RNG rich-presence lines into biome/equip events`.

### Task 4: Roblox log tailer

**Files:**
- Create: `Sources/DriftlineCore/RobloxLog/LogTailer.swift`, `Sources/DriftlineCore/RobloxLog/LogDirectory.swift`, `Sources/checks/TailerChecks.swift`

**Interfaces:**
- Consumes: `BloxstrapParser.parse(line:)` (Task 3).
- Produces:
  - `public enum LogDirectory { static let defaultURL: URL /* ~/Library/Logs/Roblox */ ; static func newestPlayerLog(in dir: URL) -> URL? }` — newest by modification date among files matching `*_Player_*_last.log` (exclude `CrashHandler`).
  - `public final class LogTailer: @unchecked Sendable { init(directory: URL, pollInterval: TimeInterval = 0.5, onLine: @escaping @Sendable (String) -> Void); func start(); func stop(); var currentFile: URL? { get } }`
  - Behavior: on `start()` pick newest file and seek to **end**; every poll, read appended bytes, split on `\n`, keep the trailing partial in a buffer; if a newer file appears, switch to it reading from its **start** (a new session's early lines matter); if the current file shrinks, reopen from start. All work on a private serial `DispatchQueue`; `onLine` called on that queue. Decode as UTF-8 with lossy replacement.

- [ ] **Step 1: Write failing checks** (temp dir, `pollInterval: 0.05`, wait helpers with 2 s timeout):
  - `ignores history`: write 100 000 lines into `a_Player_x_last.log`, start → `start()` returns in < 0.5 s; after 0.3 s zero lines received.
  - `emits appended lines`: append `"one\ntwo\n"` → receives `["one","two"]` in order.
  - `partial line held until newline`: append `"thr"`, wait 0.2 s → nothing new; append `"ee\n"` → receives `"three"` exactly once.
  - `switches to newer session file`: create `b_Player_y_last.log` with `"fresh\n"` (newer mtime) → receives `"fresh"`; `currentFile` is `b…`.
  - `ignores CrashHandler logs`: newer `c_Player_z_CrashHandler_last.log` does not become `currentFile`.
  - `stop halts delivery`: after `stop()`, appended lines are not delivered.
- [ ] **Step 2:** `swift run checks` → FAIL.
- [ ] **Step 3:** Implement `LogDirectory` and `LogTailer` (FileHandle + `seekToEnd`, timer on the private queue).
- [ ] **Step 4:** `swift run checks` → PASS.
- [ ] **Step 5: Commit** `feat(core): background Roblox log tailer that never parses history`.

### Task 5: ⌘-proof input model

**Files:**
- Create: `Sources/DriftlineCore/Input/GameKey.swift`, `Sources/DriftlineCore/Input/KeySanitizer.swift`, `Sources/DriftlineCore/Input/HeldKeys.swift`, `Sources/checks/InputChecks.swift`

**Interfaces:**
- Produces:
  - `public enum GameKey: String, CaseIterable, Codable, Sendable { case w, a, s, d, space, e, r, escape, enter, slash, leftShift, f, one, two, three }` with `var keyCode: UInt16` (macOS virtual key codes: w 13, a 0, s 1, d 2, space 49, e 14, r 15, escape 53, enter 36, slash 44, leftShift 56, f 3, one 18, two 19, three 20).
  - `public struct KeyEventSpec: Equatable, Sendable { let keyCode: UInt16; let down: Bool; let flags: UInt64 }`
  - `public enum KeySanitizer { static func event(_ key: GameKey, down: Bool) -> KeyEventSpec; static func validate(_ spec: KeyEventSpec) -> Bool }` — `event` always returns `flags == 0`; `validate` returns false if `flags != 0` or keyCode is a modifier (55, 54, 58, 61, 59, 62, 63) or Q (12).
  - `public struct HeldKeys: Sendable { mutating func pressed(_ k: GameKey); mutating func released(_ k: GameKey); var all: Set<GameKey>; mutating func releaseAll() -> [KeyEventSpec] }` — `releaseAll` returns key-up specs for everything held and empties the set.
  - `public enum ResetSequence { static let steps: [(GameKey, holdMs: Int, gapMs: Int)] }` = escape → r → enter, holdMs 60, gapMs 250.

- [ ] **Step 1: Write failing checks:**
  - every `GameKey` → `KeySanitizer.event(k, down: true).flags == 0` and `validate` true.
  - `validate(KeyEventSpec(keyCode: 12, down: true, flags: 0x100000))` (⌘Q) → false; keyCode 55 (⌘) → false; any nonzero flags → false.
  - no `GameKey` has keyCode 12 (Q) or 55.
  - `HeldKeys`: press w, a; release a; `releaseAll()` → `[keyCode 13 up]` and set empty afterwards.
  - `ResetSequence.steps.map(\.0) == [.escape, .r, .enter]`.
- [ ] **Step 2:** `swift run checks` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift run checks` → PASS.
- [ ] **Step 5: Commit** `feat(core): input model that cannot express modifier keys`.

### Task 6: Notifications and Discord webhooks

**Files:**
- Create: `Sources/DriftlineCore/Notify/AlertEvent.swift`, `Sources/DriftlineCore/Notify/DiscordWebhook.swift`, `Sources/checks/WebhookChecks.swift`

**Interfaces:**
- Consumes: `WebhookConfig` (Task 2), `BiomeChange` (Task 3).
- Produces:
  - `public enum AlertEvent: Equatable, Sendable { case biome(BiomeChange); case merchant(name: String); case stopped(reason: String); case error(String) }` with `var category: AlertCategory` (`.biomes`, `.merchants`, `.errors`).
  - `public enum DiscordPayload { static func make(_ e: AlertEvent, at: Date) -> Data }` — JSON `{"username":"Driftline","embeds":[{"title":…,"description":…,"timestamp":ISO8601}]}`; titles: `Biome: <to>`, `Merchant: <name>`, `Driftline stopped`, `Driftline error`.
  - `public protocol HTTPTransport: Sendable { func post(_ url: URL, body: Data) async throws -> (status: Int, headers: [String: String], body: Data) }` and `URLSessionTransport` implementing it.
  - `public actor WebhookSender { init(transport: HTTPTransport, sleep: @escaping @Sendable (Double) async -> Void); func send(_ e: AlertEvent, to hooks: [WebhookConfig]) async -> [WebhookResult] }` where `public enum WebhookResult: Equatable, Sendable { case sent(String); case skipped(String); case failed(String, reason: String) }` keyed by hook name. Rules: skip disabled hooks and hooks whose category flag is off; invalid URL (not `https://discord.com/api/webhooks/` or `https://discordapp.com/api/webhooks/` prefix) → `.failed(…, "invalid URL")` without a request; status 429 → read `retry_after` (seconds, JSON body) → sleep → retry once; other non-2xx → `.failed(name, "HTTP <code>")`; thrown error → `.failed(name, error description)`.

- [ ] **Step 1: Write failing checks** with a fake transport recording calls and returning scripted responses, and a fake sleep recording durations:
  - payload for `.biome(nil→"WINDY")` decodes to embed title `Biome: WINDY`.
  - disabled hook → `.skipped`, zero calls; hook with `biomes: false` + biome event → `.skipped`.
  - `http://example.com` URL → `.failed(_, "invalid URL")`, zero calls.
  - 429 with body `{"retry_after": 1.5}` then 204 → sleep called with `1.5`, result `.sent`, exactly 2 calls.
  - 500 → `.failed(_, "HTTP 500")`; transport throws → `.failed` (no crash).
- [ ] **Step 2:** `swift run checks` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift run checks` → PASS.
- [ ] **Step 5: Commit** `feat(core): Discord webhook sender with validation and rate-limit retry`.

### Task 7: Reset budget and supervisor decisions

**Files:**
- Create: `Sources/DriftlineCore/Supervisor/ResetBudget.swift`, `Sources/DriftlineCore/Supervisor/SupervisorPolicy.swift`, `Sources/checks/SupervisorChecks.swift`

**Interfaces:**
- Consumes: `ResetBudgetConfig` (Task 2).
- Produces:
  - `public struct ResetBudget: Sendable { init(_ c: ResetBudgetConfig); mutating func request(at: Date) -> Bool }` — true and records if fewer than `maxResets` within the trailing `windowSeconds`; else false.
  - `public struct SupervisorInput: Sendable { var robloxRunning: Bool; var robloxFrontmost: Bool; var secondsSinceUserInput: Double; var secondsSinceProgress: Double }`
  - `public enum SupervisorAction: Equatable, Sendable { case proceed; case refocusRoblox; case pauseForUser; case recover; case stop(reason: String) }`
  - `public struct SupervisorPolicy: Sendable { var userInputPauseSeconds: Double; var watchdogSeconds: Double = 90; func decide(_ i: SupervisorInput) -> SupervisorAction }` — priority: not running → `.stop("Roblox closed")`; user input within `userInputPauseSeconds` → `.pauseForUser`; not frontmost → `.refocusRoblox`; no progress > `watchdogSeconds` → `.recover`; else `.proceed`.

- [ ] **Step 1: Write failing checks:**
  - budget 5/600 s: 5 requests at t=0…4 s true, 6th at t=5 false, request at t=601 true.
  - policy table: (running false) → stop; (user input 1 s ago, pause 3) → pauseForUser even if not frontmost; (frontmost false) → refocusRoblox; (progress 120 s ago) → recover; normal → proceed.
- [ ] **Step 2:** `swift run checks` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift run checks` → PASS.
- [ ] **Step 5: Commit** `feat(core): reset budget and supervisor policy`.

### Task 8: Platform layer (window, input, capture, permissions, hotkeys, awake)

**Files:**
- Create: `Sources/Driftline/Platform/RobloxWindow.swift`, `InputPoster.swift`, `ScreenGrabber.swift`, `Permissions.swift`, `Hotkeys.swift`, `KeepAwake.swift`, `UserActivity.swift`

**Interfaces:**
- Consumes: `KeySanitizer`, `HeldKeys`, `GameKey`, `ResetSequence` (Task 5); `HotkeySpec` (Task 2).
- Produces:
  - `enum RobloxWindow { static let bundleID = "com.roblox.RobloxPlayer"; static func runningApp() -> NSRunningApplication?; static func isFrontmost() -> Bool; static func activate(); static func frame() -> CGRect? }` (frame via `CGWindowListCopyWindowInfo`, largest on-screen window of that pid).
  - `@MainActor final class InputPoster { func press(_ k: GameKey, holdMs: Int) async; func down(_ k: GameKey); func up(_ k: GameKey); func releaseAll(); func runReset() async }` — builds `CGEvent(keyboardEventSource:virtualKey:keyDown:)`, sets `flags = []` explicitly, asserts `KeySanitizer.validate` before `post(tap: .cghidEventTap)`, refuses to post unless `RobloxWindow.isFrontmost()`. Registers `releaseAll` for app termination (`NSApplication.willTerminateNotification`) and SIGINT/SIGTERM.
  - `enum ScreenGrabber { static func grabRobloxWindow() async throws -> CGImage }` via `SCScreenshotManager.captureImage` of the Roblox `SCWindow`.
  - `enum Permissions { static var accessibility: Bool; static var screenRecording: Bool; static func requestAccessibility(); static func openSettings(_ pane: Pane) }` with `enum Pane { case accessibility, screenRecording }` deep-linking to `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` / `?Privacy_ScreenCapture`.
  - `final class Hotkeys { init(start: HotkeySpec, stop: HotkeySpec, onStart: @escaping () -> Void, onStop: @escaping () -> Void) }` using Carbon `RegisterEventHotKey` (no Input Monitoring needed).
  - `final class KeepAwake { func begin(); func end() }` via `IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep…)`.
  - `enum UserActivity { static func secondsSinceUserInput() -> Double }` = min of `CGEventSource.secondsSinceLastEventType(.hidSystemState, …)` for keyDown, mouseMoved, leftMouseDown — **ignoring our own events**: InputPoster records `lastSyntheticEventAt`; UserActivity returns `.infinity` when the last HID event is within 50 ms of a synthetic one.

- [ ] **Step 1:** Implement the files above. `swift build` succeeds with no warnings about Sendable in these files.
- [ ] **Step 2: Manual verification** (owner's Mac, documented in commit message): add a temporary debug menu item "Test: tap Space in Roblox in 3 s" → with Roblox frontmost the character jumps once; with Finder frontmost nothing is sent and the menu shows "Roblox not frontmost". Remove the debug item before commit or keep it under a `#if DEBUG`.
- [ ] **Step 3: Commit** `feat(app): platform layer for window, input, capture, permissions, hotkeys`.

### Task 9: App shell, permissions screen and biome alerts

**Files:**
- Create: `Sources/Driftline/AppModel.swift`, `Sources/Driftline/UI/MenuContent.swift`, `Sources/Driftline/UI/MainWindow.swift`, `Sources/Driftline/UI/PermissionsView.swift`, `Sources/Driftline/UI/SettingsView.swift`, `Sources/Driftline/Features/BiomeAlerts.swift`
- Modify: `Sources/Driftline/DriftlineApp.swift`

**Interfaces:**
- Consumes: `ConfigStore` (2), `LogTailer`, `BiomeTracker`, `BloxstrapParser` (3–4), `WebhookSender`, `AlertEvent` (6), `Permissions`, `Hotkeys`, `KeepAwake` (8).
- Produces: `@MainActor @Observable final class AppModel { var config: AppConfig; var currentBiome: String?; var equippedAura: String?; var lastAlertResults: [WebhookResult]; var permissionsOK: Bool; var running: Bool; func start(); func stop() }` — later plans plug the fishing loop into `start()`/`stop()`.
  - `BiomeAlerts` subscribes to tailer lines → parser → tracker; on change: update `AppModel` on main actor, post macOS notification (`UNUserNotificationCenter`) if enabled and biome passes `notifyBiomes` filter (empty set = everything except NORMAL), send to webhooks.
  - Main window: status (Roblox running? current biome, aura), Start/Stop buttons (disabled until permissions OK), Webhooks editor (name, URL, toggles, "Send test" button showing the `WebhookResult`), hotkey display.
  - PermissionsView: one row per permission with live status (re-checked every 1 s while visible) and "Open Settings" button; shown automatically when any is missing.
  - Update check: on launch if enabled, GET `https://api.github.com/repos/<owner>/<repo>/releases/latest` (owner/repo constants in `AppInfo.swift`, placeholder `OWNER/Driftline`), compare `tag_name` to `DriftlineCore.version`, show "Update available" link — never downloads.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `swift build` succeeds; `swift run checks` still all PASS.
- [ ] **Step 3: Manual verification:** with Roblox open in Sol's RNG, launch Driftline → window appears in < 1 s even with a large Roblox log; biome label shows the next biome change; with a real Discord webhook, "Send test" posts an embed; with a fake URL shows "invalid URL".
- [ ] **Step 4: Commit** `feat(app): main window, permissions screen and biome alerts`.

### Task 10: Capture session tool

**Files:**
- Create: `Sources/Driftline/Features/CaptureSession.swift`, `Sources/Driftline/UI/CaptureView.swift`

**Interfaces:**
- Consumes: `ScreenGrabber`, `RobloxWindow` (8), `AppConfig.captureIntervalSeconds` (2).
- Produces: `@MainActor final class CaptureSession { func begin(label: String); func snapNow(note: String); func end() async throws -> URL }` — saves PNGs of the Roblox window (`<seq>-<label>-<note>.png`) every `captureIntervalSeconds` plus on demand, writes `session.json` (Driftline version, macOS version, screen size and scale, Roblox window frame, timestamps), and zips the folder to `captures/<date>-<label>.zip` (via `/usr/bin/ditto -c -k`), then reveals it in Finder.
  - UI: label field with presets ("spawn", "walk to fishing spot", "fishing minigame", "merchant", "biome"), Start/Stop, "Snap now" (also bound to F3 via `Hotkeys`).

- [ ] **Step 1:** Implement.
- [ ] **Step 2: Manual verification:** a 30 s session at 2 s interval produces ~15 PNGs of only the Roblox window plus `session.json`, zipped and revealed in Finder; UI stays responsive while capturing.
- [ ] **Step 3: Commit** `feat(app): capture sessions for building detectors`.

### Task 11: Build, signing and README

**Files:**
- Create: `scripts/make-signing-cert.sh`, `scripts/build-app.sh`, `Resources/Info.plist`, `README.md`

**Interfaces:**
- Produces: `scripts/build-app.sh [--release]` → `dist/Driftline.app` and `dist/Driftline-<version>.zip`.

- [ ] **Step 1:** `make-signing-cert.sh`: creates a self-signed code-signing identity `Driftline Self-Signed` in the login keychain (openssl → p12 → `security import`, trust for code signing), idempotent (exits 0 if it exists). Prints that the owner must keep the `.p12` safe and reuse it for every release.
- [ ] **Step 2:** `build-app.sh`: `swift build -c release --arch arm64 --arch x86_64 --product Driftline`; assemble `Driftline.app/Contents/{MacOS,Resources,Info.plist}` (bundle id, version from `DriftlineCore.version`, `LSUIElement` false, `NSScreenCaptureUsageDescription`/`NSAppleEventsUsageDescription` strings, `LSMinimumSystemVersion` 14.0); `codesign --force --options runtime --sign "Driftline Self-Signed"` or, if missing, `--sign -` with a warning that permissions will reset on each build; `ditto -c -k --keepParent` to zip.
- [ ] **Step 3: Verify:** `scripts/build-app.sh --release` → `codesign -dv dist/Driftline.app` shows `Authority=Driftline Self-Signed`; `lipo -archs dist/Driftline.app/Contents/MacOS/Driftline` → `x86_64 arm64`; app launches; after a rebuild, Accessibility grant is still on.
- [ ] **Step 4:** README: what it does (v1 status), install (download zip → Applications → *System Settings → Privacy & Security → Open Anyway*), permissions and why, hotkeys, Discord setup, the Roblox ToS risk stated plainly, building from source (`swift run checks`, `scripts/build-app.sh`), privacy (no telemetry; only GitHub + your webhooks).
- [ ] **Step 5: Commit** `build: universal signed app bundle, release zip and README`.
