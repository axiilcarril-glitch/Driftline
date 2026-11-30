# First screen recording — notes for plan 2 (fishing)

Source: owner's recording `Enregistrement de l'écran 2026-11-30 à 19.18.20.mov` (86 s, 2940×1912 px,
whole screen, Roblox **windowed** with menu bar and Dock visible). Frames sampled every 3 s.

## Setup facts
- Display captured at 2940×1912 px → macOS "More Space" scaling (1470×956 pt at 2×), not the
  2560×1664 default reported by system_profiler. Detection must use the Roblox window frame, not
  assumptions about the screen.
- Roblox runs in a window (title bar visible). The Dock overlaps nothing but sits below it.
- Persistent UI on screen: top-left Roblox buttons, top-right player/rolls panel, bottom-left
  stats (blue/purple/gold counters), bottom-centre "Auto roll · ON | Roll | Quick roll · ON",
  bottom-right toolbar, left-edge vertical button column. Notification toasts stack at right
  ("Aura Auto Added", "Coin Notification", "Item Collected").
- Bottom-left also shows a time label like `DAYTIME [11:14]`.

## Reset
- Esc opens the Roblox menu with **Leave (L) / Respawn (R) / Resume (Esc)** buttons at the bottom
  — confirms Esc → R (→ Enter) works as the reset.
- After respawn, character stands on the spawn pad (star-shaped tile) facing the "MOST ROLLED" /
  "COLLECTED STAT" leaderboards. Good spawn landmark: those two boards.

## Route to the fishing spot (0–24 s)
- From spawn, the owner walks left/forward across the main island toward a cliff edge with a
  bench and a lamp; the water is below the cliff to the right.
- Arriving shows a centred panel: **"Fishing" / "Location · Sol's World · Main Island"** with a
  red **Exit** button (and a small icon right). Great **arrival checkpoint**: text "Fishing" +
  "Main Island" via OCR.

## Fishing loop (27–51 s)
1. **Waiting:** same panel, flavour text changes ("The world feels slower out here", "No rush…
   fishing's all about waiting", "They're taking their time today"). Exit button still there.
2. **Bite:** panel becomes a bar with a teal fill labelled **"Ready!"** and text
   **"This feels promising!"**.
3. **Reel minigame:** panel shows a horizontal bar: teal (dark-cyan) region with a **green zone**
   at the right part, a **marker** (↕ icon) above the bar, a white **progress bar** underneath,
   and text **"Click / Touch Screen to Reel"**. → Input is **mouse clicks**, not keys. The
   foundation's input layer is keyboard-only; plan 2 must add a sanitized left-click.
4. **Result:** popup **"Fish Caught…?"** with an item image and **"You've got <item>…"**
   (e.g. "Old Boot"). Then back to waiting.

## Other things seen (54–84 s)
- Walking back to spawn area, NPC **Jake** (dialog "Welcome" with a Talk prompt) opens
  **Jake's Workshop** (crafting UI: Gear / Aura / Item tabs, recipes, "Add Ingredients").
  Not in v1 scope.
- The last frames go dark/black (scene transition or teleport) — a detector must treat a mostly
  black frame as "loading", not "lost".

## What plan 2 needs next (ask the owner)
- A short recording of **only the reel minigame**, a few rounds, to learn how the marker moves
  and what clicking does (hold vs tap).
- Whether the fishing spot can be reached by a simpler route (e.g. a teleport button) than
  walking.

## Owner screenshot (night, cast prompt)
- Full Roblox window 2000×1162 px: cast-prompt panel centred horizontally, lower third
  (panel ≈ x 0.37–0.63, y 0.65–0.80); **Fish** button centre ≈ (0.43, 0.775) of the window.
- Night lighting darkens the world but the panel colours are unchanged.
- An NPC "Rig" with an **E · Talk** prompt stands right next to the fishing spot — never press E there.
- Bottom-left shows the version and biome: `v5.103`, `[ NORMAL ]`, `NIGHTTIME (20 : 32)`.
- The owner plays Roblox **windowed** (title bar visible), not fullscreen. Windowed is the primary
  supported mode; all coordinates are relative to the Roblox window frame.

## Merchants (owner, 2026-12-01)
- The game announces merchants in the chat: `[Merchant]: <Name> has arrived on the island.`
  Names seen/known: **Mari**, **Jester**, **Rin**. Basis for plan 3 (merchant alerts via chat OCR).
- Acting on a merchant requires the **Merchant Controller** game pass (and the Merchant Teleporter
  item seen in the owner's inventory). The owner will record how a merchant spawn should be handled
  and put the video in `~/Desktop/sols-captures`.
