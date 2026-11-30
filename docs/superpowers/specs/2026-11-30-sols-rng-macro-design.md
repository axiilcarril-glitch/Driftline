# Sol's RNG Macro for macOS — Design

Date: 2026-11-30
Working name: **Driftline** (placeholder; the owner may rename before publishing)

## 1. Intent and why

The owner plays the Roblox game **Sol's RNG** on a Mac and wants an AFK macro that actually works.
They used **MacScope 1.1.0** (ScopeDevelopment/MacScope on GitHub) and it failed in three ways,
confirmed from its logs and the macOS log on 2026-11-30:

1. **It wanders.** Navigation is a blind replay of timed key presses (see MacScope's
   `basic_fishing.json`: ~15 s of `hold A 4358 ms`, jumps, etc.). Any lag, FPS change, camera angle
   or spawn difference compounds, so the character ends up somewhere random and keeps pressing keys.
2. **It doesn't fish.** Most likely a consequence of (1): it never reaches the fishing spot. Its
   pixel-based minigame detection may also not fit the owner's screen.
3. **It crashed / froze.**
   - During its "Strange Controller" step it sent a key with ⌘ held, which macOS delivered to
     Roblox as **⌘Q → Roblox quit**, every run (seen in 9 of 9 sessions).
   - On launch it parsed Roblox's current log (75 MB, 512k lines, an ISO-8601 date parse per
     line) **on the main thread**, so the app hung before showing a window.

The owner wants their own app that does what MacScope does, reliably, and plans to **publish it on
GitHub** for others. Reliability on *other people's* Macs therefore matters, not only the owner's.

## 2. Goals (version 1)

1. **Fishing that works**, end to end: get to the fishing spot, fish repeatedly, recover when
   something goes wrong.
2. **Self-checking navigation**: after every movement leg, confirm arrival from the screen; correct
   or reset to spawn; **stop and alert** if it cannot confirm its position. Never "keep going blind".
3. **Biome detection** from Roblox's log, with optional Discord webhook alerts.
4. **Merchant detection** from the screen (merchant chat message and/or shop UI), with Discord
   webhook alerts.
5. **Never harms the game session**: never sends ⌘ (or any modifier) to Roblox, never freezes.

## 3. Non-goals (v1)

- Obby, potion auto-use, crafting, quest board, Jester/Mari purchasing, aura/item sniping,
  private-server rejoin. These come after v1, built on the same engine.
- Windows support.
- License keys, accounts, hardware IDs, or any server of our own.

## 4. Anti-goals (failure even if it "works")

- Pressing keys when it doesn't know where it is or what's on screen.
- Any code that can quit, close, or crash Roblox.
- Blocking the UI thread on I/O or parsing.
- Collecting user data or phoning home (only GitHub update checks, user-configured Discord
  webhooks, and nothing else).
- Injecting into or reading Roblox's memory. Screen reading + synthetic input only.

## 5. Constraints and known facts

- **Owner's machine**: Apple silicon, macOS 27.2, built-in Retina display 2560×1664 (points
  1280×832 or as scaled), Swift 6.4.2 Command Line Tools installed (no full Xcode confirmed).
- **Other users**: arbitrary screen sizes, scaling, Retina/non-Retina, windowed or fullscreen
  Roblox. Detection must be resolution-independent.
- **Permissions needed**: Accessibility (synthetic input), Screen Recording (capture). Input
  Monitoring only if we use a global hotkey via event tap; prefer `NSEvent` global monitor /
  `RegisterEventHotKey` that avoids it if possible.
- **Distribution**: unsigned or Developer-ID-signed but **not notarized** (no paid Apple account
  assumed). README must document *System Settings → Privacy & Security → Open Anyway*.
- **Roblox log** (`~/Library/Logs/Roblox/*_Player_*_last.log`): Sol's RNG emits
  `[BloxstrapRPC] {"command":"SetRichPresence","data":{"state":…,"largeImage":{"hoverText":"<BIOME>"}}}`.
  Observed `hoverText` values: NORMAL, WINDY, SNOWY, plus Japanese-text ones (e.g. モンストロ,
  ビバリウム) that are event biomes. `state` carries `Equipped "<aura>"` or `In Main Menu`.
  Logs can reach **75 MB+** in long sessions (spam: `Stack Begin/End`, renderer errors).
- **Merchants do not appear in the log.** Must be detected on screen.
- **Rules**: Roblox ToS disallows automation software; enforcement targets injection, not screen
  + input tools, but risk is non-zero. Sol's RNG's own macro policy was not found. README states
  the risk plainly.

## 6. Approaches considered

| Approach | Trade-off | Verdict |
|---|---|---|
| **Native Swift app** (SwiftUI + ScreenCaptureKit + Vision + CGEvent) | One double-click download; permissions attach to the app by name; fast capture/OCR. Slower to tune per change. | **Chosen.** Mitigate tuning cost with config files + in-app calibration/debug view. |
| Python program (+ OpenCV, pyobjc) | Fastest to iterate; but every user must install Python + packages and grant permissions to Terminal. Fragile for a public release. | Rejected for public distribution. |
| Python engine first, wrap later | Good for solo tuning, but a rewrite before publishing. | Rejected once "post on GitHub" was stated. |

The owner asked "what is the most reliable" for a GitHub release; Swift was recommended and
accepted.

## 7. Design

### 7.1 Shape
- macOS app, SwiftUI, menu-bar icon + main window. Built with **Swift Package Manager** from the
  command line (no Xcode project required), producing an `.app` bundle via a build script.
- Minimum macOS: 14 (ScreenCaptureKit maturity). Universal binary (arm64 + x86_64).
- Start/stop with a global hotkey (default F1 / F2, configurable) and UI buttons.

### 7.2 Modules
1. **RobloxWindow** — finds the Roblox player window (bundle id `com.roblox.RobloxPlayer`), its
   frame, scale factor and whether it is frontmost. All coordinates elsewhere are **normalized to
   the game viewport (0–1)**, never absolute pixels.
2. **Capture** — ScreenCaptureKit stream of the Roblox window only, at a modest rate (e.g. 10–30
   fps; higher only during the fishing minigame). Off the main thread.
3. **Vision layer** — three tools, chosen per detector:
   - template matching (scale-tolerant) for fixed UI elements and landmarks,
   - color/region checks for fast signals (e.g. minigame bar positions),
   - Apple Vision OCR for text (merchant chat lines, UI labels).
   Each detector returns a value **and a confidence**; callers act only above a threshold.
4. **Input** — CGEvent keyboard/mouse posted **to the Roblox process** (`postToPid`) where
   possible. A single choke-point function that **strips all modifier flags** and refuses ⌘
   entirely. Every held key is tracked and released on stop, error or app quit.
5. **LogWatcher** — tails the newest Roblox log on a background queue: seek to end on start
   (never parse history at launch), then follow appended lines; switch files when Roblox starts a
   new one. Parses BloxstrapRPC lines → `biome`, `equipped`, `inMenu` events.
6. **Navigator** — routes are **legs**, each with a checkpoint: `do movement → verify checkpoint
   on screen → else retry/correct (bounded) → else reset to spawn and restart route → else stop
   & alert`. Routes and checkpoints live in JSON + reference images, editable without rebuilding.
   Before any route, normalize state: close menus, reset camera to a known orientation, confirm
   spawn landmark.
7. **Fishing loop** — state machine: `GoToSpot → Cast → WaitBite → Minigame → Collect → (repeat)
   ; any unexpected screen → Recover`. Per-state timeouts. Minigame handled by a fast detector
   loop driving input.
8. **Merchant detector** — OCR on the chat region (and/or template match on the shop UI) for
   merchant arrival messages; de-duplicated; emits event with screenshot.
9. **Notifier** — Discord webhooks (user-provided URLs only) for biome changes, merchants,
   "stopped: lost" and errors; macOS notifications locally.
10. **Supervisor** — owns the run: watchdog (no progress for N seconds → recover → stop), Roblox
    not frontmost → pause, Roblox gone → stop. Never fights the user: any real keyboard/mouse
    input from the user pauses the macro.
11. **Calibration & debug view** — live view of what each detector sees with boxes/confidence;
    "capture reference image" tool for checkpoints; recorder that turns a manual walk into a route
    skeleton the user then adds checkpoints to.

### 7.3 Data on disk
`~/Library/Application Support/Driftline/` — `config.json` (settings, thresholds, hotkeys,
webhooks), `routes/*.json`, `templates/*.png`, `logs/` (our own logs, rotated, small). Defaults
ship inside the app bundle and are copied on first run.

### 7.4 Safety
- Stop hotkey always works, including while a route is mid-leg.
- On stop/crash, all keys released (also via `atexit` and signal handlers).
- No auto-updater that runs `sudo` or replaces itself silently; update check only notifies and
  links to the GitHub release.

## 8. Testing approach
- Unit tests for parsers (BloxstrapRPC lines, log rotation/tailing), state machines (fishing,
  navigator) with fake detector/input, and the input choke-point (⌘ is impossible).
- Detector tests against a folder of saved screenshots (fixtures) with expected results.
- Manual acceptance on the owner's Mac: 60 minutes of unattended fishing with zero "wandering"
  and zero Roblox quits; deliberate disruptions (lag, moved camera, opened menu) must lead to
  recovery or a clean stop + alert.

## 8a. Decisions settled during review (builder's calls, owner may override)

- **Item steps are out of v1.** Strange Controller, Biome Randomizer and any inventory/item use are
  non-goals for v1 (they are also the path that caused MacScope's ⌘Q bug). v1 = fishing, biome
  detection, merchant detection only.
- **Ship working defaults + calibration fallback.** Routes, checkpoints and templates are recorded
  on the owner's Mac and shipped in the bundle, stored in viewport-normalized form and matched
  scale-tolerantly. The calibration/recorder tools are the fallback for users whose setup differs.
  v1 "done" = the acceptance test on the owner's Mac; other machines are best-effort until users
  report back.
- **Signing: stable self-signed code-signing certificate, no notarization.** Ad-hoc signing changes
  the app's identity on every build, which makes macOS drop Accessibility/Screen Recording grants
  after each update. A locally created self-signed certificate, reused for every release, keeps
  the identity stable. The app also shows a "permissions missing" screen with deep links to the
  right System Settings panes. Developer ID + notarization can be added later if the owner pays.
- **Fixture capture in one go.** A "Capture session" tool records the screenshots/short clips the
  detectors need (fishing spot, each minigame phase, merchant message/UI, spawn landmarks) into a
  zip, plus a self-test mode that produces a diagnostic bundle, so work never stalls waiting on
  one screenshot at a time.

- **The Mac is dedicated to the game while macroing (owner's answer: "if I'm macroing, I'm most
  probably away").** Input is posted at HID level with Roblox frontmost; no background-input mode.
  Supervisor: if another app steals focus (notification, dialog) and there has been no real user
  input, re-activate Roblox and re-verify state before continuing; if real keyboard/mouse input
  from the user is detected, pause and wait for the start hotkey. Also keep the Mac awake while
  running (power assertion) so sleep/screensaver can't interrupt.

- **Character reset is free (owner's answer).** Resetting (Esc → R → Enter) costs nothing in Sol's
  RNG, so "reset to spawn and restart the route" is the default recovery whenever a checkpoint
  fails after a bounded retry. Every route starts from a reset, giving a known starting point. Cap
  resets (e.g. 5 in 10 minutes) and stop + alert beyond that, so a broken route can't loop forever.

## 9. Left to the builder
- Exact fishing minigame mechanics and the fishing spot: to be discovered from **screenshots and
  a short screen recording from the owner** in the first milestone, before writing detectors.
- Exact merchant message text and UI: same, from screenshots.
- Template-matching implementation (Accelerate/vImage vs Core Image vs Metal).
- UI layout details, app icon, final name.

## 10. Addendum (2026-11-30): one-click signed updates

**Why:** the owner wants users to update without re-downloading by hand. Supersedes "update check
only notifies" (§7.4); the rest of §7.4 stands (no sudo, nothing installs without a click).

**Design (approved in conversation):**
- On launch (if enabled) read `releases/latest` of the app's own GitHub repo; if newer, show
  **Update to vX**.
- The asset must be a `.zip` whose download URL starts with
  `https://github.com/<owner>/<repo>/releases/download/`; anything else is refused.
- Download to a temp folder, unzip with `ditto`, find exactly one `.app`.
- **Verify the new app satisfies the running app's own designated requirement** (same bundle id
  and the same signing certificate leaf). A release signed by anyone else is refused, even if it
  is on the right GitHub page.
- Replace: move the running bundle to the Trash, move the new one into its place, relaunch.
  If the location isn't writable, explain and stop (never ask for an admin password).
- Settings, routes and permissions are kept (data lives in Application Support; same signature).

**Approaches considered:** Sparkle (standard, but a third-party dependency and needs its own
EdDSA keys and appcast hosting) vs. a small built-in updater using GitHub Releases + the existing
code-signing certificate. Built-in chosen: no dependencies, reuses the certificate as the trust root.
