# Discord captures, aura auto-lock, auto-rejoin — design (2026-12-02)

Owner-approved ("pour le reste, oui, vas-y", 2026-12-02). Shipped together in the next big release (with the logo).

## Why
- **Discord captures:** the player checks their inventory and auras from their phone while the macro runs.
- **Aura auto-lock:** a full Aura Storage (owner: 95/101) can lose a good aura when a new one is rolled.
- **Auto-rejoin:** the private server refreshes at the day change; the macro should rejoin and carry on unattended.

## Non-goals (owner)
- **No aura notifications on Discord.** Players check the Sol's RNG server.
- Never Remove an aura, never Unlock one.

## Approaches (picked: reuse what exists)
- **Captures:** reuse the inventory-opening code (potions/merchants) and the existing webhook sender, with an image attachment (multipart).
  - Rejected: a separate bot, since webhooks already exist per player.
- **Lock:** OCR the Aura Storage: the selected aura's "1 in N" and the Lock button; tiles without a padlock.
  - Rejected: a hard-coded rarity table, which goes stale with every game update.
- **Rejoin:** quit Roblox, open the private server link, wait for "Play" (OCR), click it, then use the existing walk back to the fishing spot.

## 1. Discord captures
- Setting: every 30 / 60 / 120 min, or off.
- New per-webhook toggle **Screenshots** (lenient decode, default off for existing hooks).
- Only at a calm moment (waiting/cast prompt), like potions and biome items.
- Steps:
  1. Leave fishing.
  2. Open the inventory, Items tab, capture the Roblox window.
  3. Close the inventory.
  4. Open the Aura Storage, capture, close it.
  5. Send both images in one message.
  6. Fish again.
- Images go only to webhooks with Screenshots on. They stay in memory and are never written to disk.

## 2. Aura auto-lock
- Setting: off, or a rarity "lock from 1 in N" (N picked from a list: 10k, 100k, 1M, 10M, 100M, 1B).
- Every hour (30 min at first; review 2026-12-02: a full storage takes minutes), at a calm moment:
  1. Open the Aura Storage.
  2. For each tile without a padlock: click it, read "1 in N".
  3. If N ≥ the threshold and the button reads **Lock**, click it.
  4. Close the storage.
- **Unverified:** the unlocked state's button text ("Lock"), and the padlock detection. A screenshot is still to come from the owner. Until confirmed, the macro clicks only a button whose text reads exactly "Lock".

## 3. Auto-rejoin
- Settings:
  - the private server link (SecureField, never logged, kept like the webhooks);
  - the rejoin time, by default 00:02 UTC (the day change) shown in local time (owner: 1:00 in France in winter), editable.
- At that time, at a calm moment:
  1. Quit Roblox.
  2. `open` the link.
  3. Wait for the "Play" button: OCR, up to 3 min. Click "Taking too long? Click here to skip." if it shows.
  4. Click Play.
  5. If fishing is on, walk back to the spot. Otherwise stay and resume.
- Once per day.

## Left to the builder
- Exact Aura Storage icon in the left menu: find it by trying icons, title "Aura Storage" read by OCR.
- Multipart upload format for Discord (`files[0]`).
