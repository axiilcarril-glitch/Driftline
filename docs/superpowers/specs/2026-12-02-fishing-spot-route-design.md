# Route to the fishing spot — design (2026-12-02)

Owner-approved ("yes this one", 2026-12-02 22:55).

## Why
The walk back to the fishing spot guessed (straight, turn, jump legs) and failed after resets that
spawned a few studs off; the 22:13 run ended "Couldn't find the fishing spot again after selling".
With one fixed route, Start also works from anywhere: no need to walk to the spot first.

## Goals / anti-goals
- One route, recorded once by the owner, shipped to everyone (like the Captain Flarg route).
- Must not depend on the biome's colours; must never get stuck turning the camera.

## Approaches
- **Picked:** turn the camera until the "MOST ROLLED" leaderboard's title (read as text) is at 0.7 of the
  window width (±0.02), then replay the recorded keys; stop as soon as the Fishing panel shows.
- Rejected: the red portal as the landmark (colour-based, a biome's haze shifts it; kept for Flarg).
- Rejected: keep the search walk (the cause of the failures).

## Design
- `LeaderboardFinder`: title in one box ("MOST ROLLED", misreads like "ROLLEO") or two ("MOST" + "ROLLED"),
  below the player list (its "Rolls" column never counts).
- `CameraAimer(target:tolerance:)`: gives up after ~30 looks without the board; the caller caps at 45 steps.
- Recorder: Fishing tab → "Route to the fishing spot" → Record. Reset, aim at the board, record W A S D,
  Space, ← →; ends when the Fishing panel shows. Saved as `merchants.spotRoute`.
- Replay: every walk back and at Start when not at the spot. Missed: short steps around the end, then
  reset and replay, up to `returnResets` tries. Board not lined up: reset and try again.
- No route at all: the old search walk, unchanged.
- Before each release: copy the owner's `merchants.spotRoute` into `SpotRoute.builtIn`.
