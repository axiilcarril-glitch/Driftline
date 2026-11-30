# Driftline Fishing Implementation Plan (plan 2 of 3)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Driftline walks from spawn to the fishing spot, confirms it arrived, and fishes in a loop (cast → wait → bite → reel minigame → catch), recovering by reset or stopping with an alert when lost.

**Architecture:** All perception and decisions live in `DriftlineCore` as pure, checked code: an RGBA image type, a pixel detector for the reel bar, an OCR wrapper (Apple Vision) plus a text classifier for fishing screens, a reel controller, a navigator and a fishing state machine. The app target only captures frames, posts input and runs the loop under the existing `SupervisorPolicy`.

**Tech Stack:** Swift 6, CoreGraphics, Vision (`VNRecognizeTextRequest`), ScreenCaptureKit, CGEvent. No third-party packages.

**Spec:** `docs/superpowers/specs/2026-11-30-sols-rng-macro-design.md` (§7.2 modules 3, 6, 7, 10, 11). Observations: `docs/captures/2026-11-30-first-recording-notes.md`. Fixtures: `Fixtures/fishing/*.png` (crops of the owner's recording, 1176×517).

## Global Constraints

- Everything from plan 1 still holds (no modifiers/Q ever, no main-thread blocking, F1/F2, reset Esc→R→Enter, reset budget 5 / 10 min).
- Mouse input: **left button only, no modifier flags, only at points inside the Roblox window frame**; everything goes through a sanitizer like keys.
- Detectors work on the **Roblox window image only**, in coordinates normalized to that image (0–1), never absolute screen pixels.
- Fishing screens (from fixtures): cast prompt = "Fishing" + "Location · Sol's World - Main Island" + blue **Fish** button; waiting = "Fishing" + flavour text + red **Exit**; bite = bar with "Ready!" + "This feels promising!"; reeling = teal timer bar with green zone, ↓ marker above, white progress bar below, "Click / Touch Screen to Reel"; result = "You've got <item>…".
- Never click **Exit**.
- Tests: `swift run checks`.

## Review Focus

1. **Different screen size / window size than the owner's** → detectors still find the bar and text (they scan the image, no hard-coded pixels). Test: run the reel detector on fixtures scaled to 50% and 150%.
2. **Fishing UI not on screen when expected** (lag, wrong spot) → navigator retries then resets, never clicks blindly. Test in Task 6.
3. **Something unexpected covers the screen** (menu, merchant dialog, black loading frame) → loop does not click; it waits, then recovers. Test in Task 7 (unknown screen for 20 s → recover).
4. **User touches mouse while Driftline is clicking** → our own clicks/moves don't count as user input, but a real move does. Test in Task 5.
5. **Reel minigame faster or slower than recorded** → controller only depends on marker vs zone positions each frame. Test in Task 4 with two simulated speeds.

---

### Task 1: RGBA image and reel-bar detector

**Files:** Create `Sources/DriftlineCore/Vision/RGBAImage.swift`, `Sources/DriftlineCore/Vision/ReelBarDetector.swift`, `Sources/checks/ReelDetectorChecks.swift`, `Sources/checks/Fixtures.swift`

**Interfaces — Produces:**
- `public struct RGBAImage: Sendable { width, height: Int; pixels: [UInt8] /*RGBA*/; init(cgImage: CGImage); func scaled(by: Double) -> RGBAImage; subscript(x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) }`
- `public struct ReelReading: Equatable, Sendable { barY: Double; barLeft: Double; barRight: Double; zoneStart: Double; zoneEnd: Double; marker: Double; progress: Double? }` — all normalized 0–1 to the image; `var markerInZone: Bool`.
- `public enum ReelBarDetector { static func read(_ img: RGBAImage) -> ReelReading? }` — find the row band with the longest run of teal (g>140, b>140, r<100); zone = union of green pixels on that band (dark g>100 & g>r+40 & g>b+30, or bright g>180 & r<140); marker = centroid x of near-white pixels (all channels >215) in the band from 3.5 to 0.7 bar-heights above the bar; progress = filled-white fraction of the first mostly-white/bordered row band within 3 bar-heights below.
- `Fixtures.load(_ name: String) -> RGBAImage` in checks (path from `#filePath`).

- [ ] **Step 1: Failing checks:** `ready`, `reel-early`, `reel-mid`, `reel-late`, `reel-end` → reading non-nil, `barLeft < zoneStart < zoneEnd <= barRight`, `barLeft < marker < barRight`; `waiting-1`, `waiting-2`, `result`, `fish-button`, `walking` → nil; `reel-mid` and `reel-late` → `markerInZone`; progress: `reel-early` < 0.3, `reel-late` > 0.85; `reel-mid` scaled ×0.5 and ×1.5 → still `markerInZone`.
- [ ] **Step 2:** `swift run checks` → FAIL. **Step 3:** implement. **Step 4:** PASS. **Step 5:** commit `feat(core): reel bar detector checked against real frames`.

### Task 2: OCR and fishing screen classifier

**Files:** Create `Sources/DriftlineCore/Vision/TextReader.swift`, `Sources/DriftlineCore/Fishing/FishingScreen.swift`, `Sources/checks/ScreenChecks.swift`

**Interfaces — Produces:**
- `public struct TextBox: Equatable, Sendable { text: String; rect: CGRect /*normalized, origin top-left*/ }`
- `public enum TextReader { static func read(_ img: CGImage) throws -> [TextBox] }` — `VNRecognizeTextRequest`, `.accurate`, language correction off, rects converted to top-left normalized.
- `public enum FishingScreen: Equatable, Sendable { case castPrompt(fishButton: CGPoint); case waiting; case bite; case reeling; case result(item: String); case unknown }`
- `public enum FishingScreenClassifier { static func classify(texts: [TextBox], reel: ReelReading?) -> FishingScreen }` — rules in order: reel reading with any "Reel" text or no "Ready" → `.reeling`; "Ready" or "promising" → `.bite`; "You've got" → `.result(item)` (text after "got", trailing dots trimmed); "Fishing" + box whose text is exactly "Fish" → `.castPrompt(center of that box)`; "Fishing" + "Exit" → `.waiting`; else `.unknown`. Case-insensitive.

- [ ] **Step 1: Failing checks** on fixtures via `TextReader` + `ReelBarDetector` + classifier: `fish-button` → `.castPrompt` with point x in 0.3…0.6, y in 0.7…0.95; `waiting-1`,`waiting-2` → `.waiting`; `ready` → `.bite`; `reel-mid` → `.reeling`; `result` → `.result(item: "Old Boot")`; `walking` → `.unknown`. Pure classifier check: `[TextBox("Exit"), TextBox("Fishing")]` → `.waiting`.
- [ ] **Steps 2–5:** FAIL → implement → PASS → commit `feat(core): read and classify fishing screens`.

### Task 3: Mouse input and activity fix

**Files:** Create `Sources/DriftlineCore/Input/ClickTarget.swift`; Modify `Sources/DriftlineCore/Input/InputGate.swift` (ActivityEstimate), `Sources/Driftline/Platform/InputPoster.swift`, `Sources/Driftline/Platform/UserActivity.swift`; Test `Sources/checks/ClickChecks.swift`

**Interfaces — Produces:**
- `public enum ClickTarget { static func screenPoint(normalized p: CGPoint, inWindow frame: CGRect) -> CGPoint? }` — nil unless 0≤x,y≤1; result inset 2 pt from the frame edges.
- `ActivityEstimate.secondsSinceUser(terms: [Double], sinceSynthetic: Double) -> Double` — any term within 0.05 s of our last synthetic event is ignored (keys **and** mouse). Keep the old 3-arg function as a wrapper.
- `InputPoster.click(atNormalized: CGPoint) async throws`, `mouseDown(atNormalized:) throws`, `mouseUp()` — require armed + frontmost, flags `[]`, refuse while a physical modifier is held, mark `SyntheticInputClock`; `releaseAll()` also releases a held mouse button.

- [ ] **Step 1: Failing checks:** point (0.5,0.5) in frame (100,100,800,600) → (500,400); (1.2,0.5) → nil; corner (0,0) → (102,102); activity: mouse term 0.01 with synthetic 0.01 and other term 30 → 30; mouse term 1.0 with synthetic 0.01 → 1.0.
- [ ] **Steps 2–5:** FAIL → implement (Core) → PASS → implement InputPoster/UserActivity (build) → commit `feat: sanitized mouse clicks inside the Roblox window`.

### Task 4: Reel controller

**Files:** Create `Sources/DriftlineCore/Fishing/ReelController.swift`, `Sources/checks/ReelControllerChecks.swift`

**Interfaces — Produces:**
- `public struct ReelTuning: Codable, Equatable, Sendable { var mode: Mode /* .tap, .hold */ = .tap; var maxTapsPerSecond: Double = 12; var lead: Double = 0.04 /* fraction of bar */ }` stored in `AppConfig.reelTuning` (lenient decode).
- `public struct ReelController: Sendable { init(_ t: ReelTuning); mutating func decide(_ r: ReelReading, at time: Double) -> ReelAction }` with `public enum ReelAction: Equatable, Sendable { case press, release, none }` — estimate marker velocity from the last reading; target = zone centre; if predicted marker (marker + velocity·0.1 s) < target − lead → press (tap mode: at most `maxTapsPerSecond`, alternating press/release), if > target + lead → release, else hold current.

- [ ] **Step 1: Failing check** with a simulator in the checks target: marker falls left at 0.35 bar/s, each tap pushes +0.04 (or holding pushes right at 0.6 bar/s in hold mode), zone width 0.15 moving sinusoidally (period 3 s, then a second run at period 1.5 s); 6 s at 30 fps → marker inside zone ≥ 60% of frames in both modes and both speeds.
- [ ] **Steps 2–5:** FAIL → implement → PASS → commit `feat(core): reel controller`.

### Task 5: Routes, recorder and navigator

**Files:** Create `Sources/DriftlineCore/Navigation/Route.swift`, `Sources/DriftlineCore/Navigation/Navigator.swift`, `Sources/Driftline/Features/RouteRecorder.swift`, `Sources/checks/NavigatorChecks.swift`

**Interfaces — Produces:**
- `public struct RouteStep: Codable, Equatable, Sendable { var key: GameKey; var down: Bool; var atMs: Int }`; `public struct Route: Codable, Equatable, Sendable { var name: String; var steps: [RouteStep]; var durationMs: Int }`; `RouteStore` saving `routes/<name>.json` in the data directory (0600). Route validation: every key that goes down comes up; steps sorted by `atMs`.
- `public enum NavPhase: Equatable, Sendable { case resetting, settling, walking, verifying, arrived, failed(String) }`
- `public struct Navigator: Sendable { init(maxAttempts: Int = 3, settleMs: Int = 3500, verifyMs: Int = 6000); mutating func next(observed: FishingScreen?, elapsedMs: Int, budgetOK: Bool) -> NavCommand }` with `public enum NavCommand: Equatable, Sendable { case reset, wait(Int), playRoute, done, giveUp(String) }` — sequence: reset → wait settle → playRoute → verify until `.castPrompt` seen (done) or verifyMs elapses → next attempt; no budget or attempts exhausted → giveUp.
- `RouteRecorder` (app): after a reset, records W/A/S/D/space down/up with timestamps via `NSEvent.addGlobalMonitorForEvents` + local monitor; stop with F2; saves as route "fishing-spot".

- [ ] **Step 1: Failing checks:** route JSON round-trip; validation rejects a route with a key left down; navigator happy path (reset, wait 3500, playRoute, verify sees `.castPrompt` → done); never sees prompt → 3 attempts then `giveUp`; budget exhausted → immediate `giveUp`.
- [ ] **Steps 2–5:** FAIL → implement Core → PASS → implement recorder (build) → commit `feat: routes, recorder and checkpointed navigator`.

### Task 6: Fishing loop state machine

**Files:** Create `Sources/DriftlineCore/Fishing/FishingLoop.swift`, `Sources/checks/FishingLoopChecks.swift`

**Interfaces — Produces:**
- `public enum FishingCommand: Equatable, Sendable { case click(CGPoint); case startReeling; case wait(Int); case caught(String); case needNavigation; case recover(String) }`
- `public struct FishingLoop: Sendable { init(waitTimeoutMs: Int = 90_000, unknownTimeoutMs: Int = 20_000, bitePoint: CGPoint = CGPoint(x: 0.5, y: 0.5)); mutating func next(_ s: FishingScreen, nowMs: Int) -> FishingCommand }` — castPrompt → click Fish (once per 2 s max); waiting → wait 300 (recover after waitTimeout); bite → click bitePoint; reeling → startReeling; result → caught(item) once per result; unknown → wait 300, after unknownTimeout → needNavigation; never emits a click for `.waiting` or `.unknown`.

- [ ] **Step 1: Failing checks:** full cycle castPrompt→waiting→bite→reeling→result yields click(fish), wait, click(bite), startReeling, caught("Old Boot"); result seen twice in a row → one `caught`; unknown for 21 s → `needNavigation`; waiting 91 s → `recover`.
- [ ] **Steps 2–5:** FAIL → implement → PASS → commit `feat(core): fishing state machine`.

### Task 7: Runner, Fishing tab and live debug view

**Files:** Create `Sources/Driftline/Features/FishingRunner.swift`, `Sources/Driftline/UI/FishingView.swift`; Modify `AppModel.swift`, `MainWindow.swift`, `Platform/ScreenGrabber.swift`

**Interfaces — Consumes:** everything above; `SupervisorPolicy`, `ResetBudget` (plan 1).
- `ScreenGrabber.grabRobloxWindow()` returns `(image: CGImage, frame: CGRect)`.
- `@MainActor final class FishingRunner { func run(model: AppModel) async }` — loop every 300 ms (reeling: as fast as capture allows, target ≥ 15 fps, logged): supervisor decision first (pause/refocus/recover/stop); capture → detect + OCR (OCR off the main actor) → classify → navigator or fishing loop → act via `InputPoster`. `caught` increments `model.catches`; no Discord alert for catches in this plan. On `giveUp`/budget exhausted → `model.stop(reason:)` with alert.
- `AppModel.start()` assigns `runTask = Task { await FishingRunner.shared.run(model: self) }`; requires a recorded route, else status "Record the route to the fishing spot first".
- Fishing tab: route status + "Record route" (instructions: stand at spawn, click Record, Driftline resets you, walk to the spot, press F2), catches count, current phase, live debug (last screen classification, marker/zone numbers, fps).

- [ ] **Step 1:** implement; `swift build` clean; `swift run checks` all PASS.
- [ ] **Step 2:** `scripts/build-app.sh --local`, install to /Applications, owner acceptance: record route once; F1 → walks to the spot, fishes ≥ 3 catches unattended; move mouse → pauses; F2 → stops with no stuck keys.
- [ ] **Step 3:** commit `feat(app): fishing runner and Fishing tab`.
