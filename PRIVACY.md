# Privacy

Driftline is designed to collect nothing about you.

## What stays on your Mac
- **Settings** (`~/Library/Application Support/Driftline/config.json`), including any Discord
  webhook URLs you add.
- **Captures** you choose to record (`~/Library/Application Support/Driftline/captures/`).
- Driftline **reads** Roblox's own log files (`~/Library/Logs/Roblox`) to detect biome changes.
  It does not copy, upload or keep them.
- Screen Recording is used to look at **the Roblox window only**, in memory, while Driftline
  runs. Nothing is saved unless you start a capture yourself.

## What leaves your Mac
- **GitHub:** if "Check for updates" is on, Driftline asks GitHub's public API for the latest
  release version. No personal information is sent beyond what any web request contains (your IP
  address, seen by GitHub).
- **Discord:** only if you add a webhook. Alerts (biome name, merchant name, stop/error messages)
  are sent to the webhook URLs you entered, and nowhere else.

## What Driftline never does
- No accounts, licence keys, analytics, telemetry, crash reporting or hardware IDs.
- It never reads your keystrokes for any purpose other than its own hotkeys and noticing that you
  touched the keyboard or mouse (to pause).
- It never reads Roblox's memory, your browser, your passwords or your files.

You can delete everything Driftline stores by deleting
`~/Library/Application Support/Driftline/`.
