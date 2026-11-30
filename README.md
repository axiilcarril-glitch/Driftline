# Driftline

A macOS helper for the Roblox game **Sol's RNG**: AFK fishing and biome alerts, with merchant
alerts next. Built to never wander blindly, never freeze, and never close your game.

> **Status: 0.1.** Fishing (cast, bite, reel minigame, closing the result window, repeat) and
> biome alerts (macOS notifications and Discord) work. Merchant alerts are in progress.

## Why another macro?

Existing Mac macros replay recorded key presses blindly, so one lag spike sends your character
somewhere random. Driftline instead:

- never walks blindly: it fishes where you put it and **stops and tells you** if the fishing
  panel disappears;
- plays the reel minigame by watching it (up to 60 frames per second), not on a timer;
- reads Roblox's log in the background, so it opens instantly even after hours of play;
- **cannot** send ⌘ or any modifier key to Roblox (no accidental ⌘Q);
- releases every key the moment you stop it, and pauses when you touch the keyboard or mouse.

## Install

1. Download `Driftline-<version>.zip` from the [Releases](../../releases) page and unzip it.
2. Move **Driftline.app** to your **Applications** folder.
3. Open it. macOS will say it can't check the app (Driftline is not notarized by Apple).
   Click **Done**, then open **System Settings → Privacy & Security**, scroll to **Security**,
   and click **Open Anyway** next to *"Driftline" was blocked*. Confirm with your password.
4. Driftline asks for two permissions:
   - **Accessibility**: to press game keys in Roblox.
   - **Screen Recording**: to see the Roblox window (and only that window).

Requires macOS 14 or later. Works on Apple silicon and Intel.

**Updating:** when a new version is out, Driftline shows **Update now**. It downloads the release
from this repository, checks that it is signed with the same Driftline certificate, and replaces
itself. Your settings and permissions are kept. An update signed by anyone else is refused.

## Fishing

1. In Roblox (windowed or fullscreen), walk to a fishing spot until the **Fishing** panel with the
   **Fish** button shows.
2. Press **Start** (F1) and leave the keyboard and mouse buttons alone. Driftline casts, hooks,
   plays the reel minigame, closes the result window ("Fish Caught" or "Fishing Failed") and
   starts again.
3. Clicking or typing pauses it; **F2** stops it. If the fishing panel disappears (you moved,
   disconnected, a game event), Driftline stops and alerts you instead of wandering off.

## Use

| Action | Default |
|---|---|
| Start | **F1** |
| Stop | **F2** |
| Capture snapshot (while capturing) | **F3** |

On many Macs the F-keys control brightness/volume; hold **fn** or turn on *Use F1, F2, etc.
keys as standard function keys* in System Settings → Keyboard.

**Discord alerts:** in Discord, *Server Settings → Integrations → Webhooks → New Webhook → Copy URL*.
Paste it in Driftline → Settings → Discord webhooks, then click **Send test**.

Biome alerts fire on *changes*: the biome that is already active when Driftline starts is shown
but not announced.

**Capture tool:** the Capture tab records screenshots of the Roblox window into a zip
(`~/Library/Application Support/Driftline/captures/`). Sharing one in an issue helps tune
detection for your screen.

## Is this allowed?

Driftline itself is legal to download and use, but **using it in Roblox may break Roblox's Terms
of Use and the game's own rules**, and can get your account banned. It only looks at the screen
and presses keys (no memory reading or injection), which lowers the risk without removing it.
Read the [Disclaimer](DISCLAIMER.md) and [Terms of Use](TERMS.md) before using it; Driftline asks
you to accept them on first launch.

Driftline is not affiliated with Roblox Corporation or the developers of Sol's RNG.

## Privacy

No accounts, no telemetry, no hardware IDs. Driftline only talks to GitHub (to tell you an
update exists; it never installs anything itself) and to the Discord webhooks you add.
Details: [PRIVACY.md](PRIVACY.md). Security and permissions: [SECURITY.md](SECURITY.md).

## Build from source

Needs only Apple's Command Line Tools (`xcode-select --install`); full Xcode is not required.

```bash
swift run checks          # run the test suite
scripts/build-app.sh --release   # builds dist/Driftline.app and dist/Driftline-<version>.zip
```

`swift test` is not used because Command Line Tools ship without XCTest; `checks` is a small
built-in test runner.

**Signing:** run `scripts/make-signing-cert.sh` once to create a self-signed
"Driftline Self-Signed" certificate. Sign every release with that same certificate (keep the
generated `.p12` safe and out of git), otherwise users must re-grant permissions after each
update.

## License

[MIT](LICENSE). See also the [Disclaimer](DISCLAIMER.md) and [Terms of Use](TERMS.md).
