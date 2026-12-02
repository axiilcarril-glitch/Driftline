# Security

## Why Driftline asks for permissions
- **Accessibility:** to press game keys in Roblox. Every key goes through a single filter that
  cannot send ⌘, ⌥, ⌃, ⇧, fn or Q, and refuses to press anything while you physically hold a
  modifier, so it can't trigger shortcuts like ⌘Q.
- **Screen Recording:** to see the Roblox window, and only that window.
- **Input Monitoring** (only if asked): while you record a route, Driftline notes the movement keys
  you press (W A S D, Space, arrows). While it runs, it also notices *that* you clicked or typed (not
  what), to pause and let you take over.

## What the extras do (all off by default)
- **Discord captures:** pictures of the Roblox window only (inventory and Aura Storage), scaled down,
  kept in memory and sent only to the webhooks where you ticked Screenshots.
- **Auto-rejoin:** quits Roblox and opens your private server link. Only roblox.com server links are
  accepted; the link is stored in your settings file like the webhooks and never written to the logs.

## Verifying a download
Only download Driftline from this repository's **Releases** page. Each release lists the SHA-256
checksum of its zip; compare it with:

```bash
shasum -a 256 Driftline-<version>.zip
```

Driftline only updates when you click **Update now**, only from this repository's releases, and
only if the new version is signed with the same Driftline certificate. It never asks for your
administrator password.

## Reporting a vulnerability
Please don't open a public issue for security problems. Use GitHub's
**Security → Report a vulnerability** on this repository instead.
