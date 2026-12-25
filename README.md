# Driftline

<img src="docs/logo/driftline-logo-1024.png" alt="Driftline logo" width="128">

A Mac macro for **Sol's RNG** on Roblox. Press Start and it fishes AFK, sells your fish, visits
Mari and Jester, pops potions when a good biome starts and keeps your rare auras locked.

## Install

1. Download the latest `Driftline-<version>.zip` from [Releases](../../releases), unzip it and move
   **Driftline.app** to **Applications**.
2. Open it. macOS will block it the first time (it isn't notarized): go to **System Settings →
   Privacy & Security**, click **Open Anyway**, and confirm.
3. Allow **Accessibility** (to press keys) and **Screen Recording** (to see the Roblox window only).

macOS 14 or later, Apple silicon or Intel. New versions show an **Update** button in the app; your
settings are kept.

## Use

Join the game, then press **Start (F1)**. **F2** stops it, and clicking or typing pauses it.
If the F-keys change brightness on your Mac, hold **fn**.

Each tab is one feature. Turn on what you want:

- **Fishing:** walks to the spot by itself, or fishes right where you are if the Fish button is
  already showing. With fishing off, it stays at the spawn and does everything else.
- **Fish Sale:** when the inventory is full, it sells to Captain Flarg. Everything by default, or
  only the fish you tick.
- **Merchants:** alerts you when Mari or Jester shows up, and can teleport to them to buy your list
  (needs the Merchant Teleporter). It never spends below the minimum you set, and can
  trade the items you tick to Jester.
- **Crafting:** walks to Jake every hour, reads the recipes you chose and tells you what is still
  missing. Or stand at Jake or the cauldron and let it press Add Everything and Craft for you.
- **Potions:** pick the biomes and the potions to use when one of them starts.
- **Extras:** Discord pictures of your inventory, aura auto-lock, daily rejoin of your private server.
- **Settings:** Discord webhooks for alerts. New to webhooks? See
  [the guide](docs/discord-webhooks.md).

## Is it safe?

Driftline only looks at the Roblox window and presses keys. It doesn't read the game's memory or
inject anything. A ban is unlikely but not impossible, since automating Roblox is against its rules
however it's done. Use it at your own risk: see the [Disclaimer](DISCLAIMER.md) and
[Terms of Use](TERMS.md).

No accounts, no tracking. Driftline only talks to GitHub (for updates) and to your own Discord
webhooks. More in [PRIVACY.md](PRIVACY.md) and [SECURITY.md](SECURITY.md).

Not affiliated with Roblox or the Sol's RNG developers.

## Build from source

Needs Apple's Command Line Tools (`xcode-select --install`).

```bash
swift run checks                  # tests
scripts/build-app.sh --release    # builds dist/Driftline-<version>.zip
```

Run `scripts/make-signing-cert.sh` once to create the signing certificate, and sign every release
with it, otherwise users have to grant the permissions again after each update.

## Credits

The code was written by **Claude** (Anthropic's AI, through Claude Code). The ideas, the testing in
game and every decision came from Driftline's owner.

## License

[MIT](LICENSE)
