# Driftline

<img src="docs/logo/driftline-logo-1024.png" alt="Driftline logo" width="128">

A macOS helper for the Roblox game **Sol's RNG**: AFK fishing, merchants, selling fish, biome
potions and alerts. Built to never freeze, never close your game, and never sell or use anything you
didn't choose.

> **Status: 0.1.** Fishing, merchant alerts and Mari visits, selling fish to Captain Flarg, biome
> potions, and biome alerts (macOS notifications and Discord) work. See the **Coming Soon** tab for
> what's next (Auto Basic Blessing, Auto Grail of Resonance, Crafting).

## Why another macro?

Existing Mac macros replay recorded key presses blindly, so one lag spike sends your character
somewhere random. Driftline instead:

- checks before acting: it reads the screen before every sale, purchase or potion, and keeps
  anything it can't recognise;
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
   - Recording a route to Captain Flarg may also ask for **Input Monitoring**, to note the movement
     keys you press while recording.

Requires macOS 14 or later. Works on Apple silicon and Intel.

**Updating:** when a new version is out, Driftline shows **Update now**. It downloads the release
from this repository, checks that it is signed with the same Driftline certificate, and replaces
itself. Your settings and permissions are kept. An update signed by anyone else is refused.

## Fishing

1. Open Roblox (windowed or fullscreen) and join the game. You can be anywhere: Driftline resets
   your character and walks to the fishing spot by itself (the same route for everyone).
2. Press **Start** (F1) and leave the keyboard and mouse buttons alone. Driftline casts, hooks,
   plays the reel minigame, closes the result window ("Fish Caught" or "Fishing Failed") and
   starts again.
3. Clicking or typing pauses it; **F2** stops it. If the fishing panel disappears (you moved, a game
   event), Driftline walks back to the spot; if it can't get there, it stops and alerts you.

## Merchants

Every 20 s while waiting for a bite, Driftline reads the chat. When **Mari** arrives it can alert you
and, if you turn it on and own the Merchant Teleporter, leave fishing, teleport to her, buy the
items on your wishlist (exact names only, never below your coin minimum), then walk back to fishing.

**Jester** works the same way, paid in Dark Points. In the Merchants tab, tick what Driftline may
trade him in his Item Exchanger (Void Coins too) and how many of each to keep at least, then pick
what to buy from his shop. Driftline exchanges first, then buys, never going below your Dark Points
minimum. Trades can't be undone, so nothing is ticked until you choose.

## Fish Sale

When your fish inventory is full, Driftline can go to **Captain Flarg** and sell. A fish is sold only
when **both** its species and its mutation are ticked in the Fish Sale tab; anything it can't
recognise is kept. If everything is ticked, it uses **Sell All**. Record your own route to Captain
Flarg in the Fish Sale tab (Driftline resets you, turns the camera to the red portal, then notes your
movement keys).

If Captain Flarg can't be found (or nothing is set to sell), the macro doesn't stop: it stops fishing,
tells you on Discord, and keeps doing everything else (merchants, potions, biome items, captures,
aura lock) until you press Stop.

## Biome potions

In the Potions tab, tick the biomes (Glitched, Dreamspace, Radiant Forest, Cyberspace…) and choose how
many of each potion to use (1, 2, 3… or Max). When one of those biomes starts, Driftline leaves
fishing, searches each potion in your inventory, checks it really selected that potion, uses it, and
goes back to fishing on the same spot when the biome ends. **Pop now** tries it right away.

The **Biome items** at the top of that tab (Strange Controller, Biome Randomizer) are used every X
minutes (never more often than the game allows), only while none of the ticked biomes is on.

## Extras

- **Discord captures:** every 30 min / 1 h / 2 h / 4 h, a picture of your inventory (Items) and of your
  Aura Storage, posted to the webhooks with **Screenshots** ticked. New to webhooks? Follow
  [the step-by-step guide](docs/discord-webhooks.md).
- **Aura auto-lock:** pick a rarity (from 1 in 10,000 to 1 in 1,000,000,000); every hour Driftline
  presses **Lock** on the unlocked auras at least that rare. It never presses Remove or Unlock.
- **Auto-rejoin:** paste your private server link; every day right after the game's day change
  (midnight UTC, shown in your own time) Driftline quits Roblox, opens your server, clicks **Play** and
  walks back to fishing. The link is kept private like the webhooks and never written to the logs.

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
update exists; it never installs anything itself) and to the Discord webhooks you add. The Discord
captures are pictures of the Roblox window only, sent only to webhooks with Screenshots ticked.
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
