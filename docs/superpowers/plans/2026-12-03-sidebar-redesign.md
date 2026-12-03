# Sidebar redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A sidebar window with coloured category icons, a glass header, coloured biome tick boxes and one potion list.
**Architecture:** Pure data (potion list, Heavenly merge, biome style names) lives in DriftlineCore and is checked. The look lives in Sources/Driftline/UI (Theme.swift, MainWindow.swift, the tab views).
**Tech Stack:** Swift 6, SwiftUI (NavigationSplitView, glassEffect on macOS 26), the `swift run checks` runner.
**Spec:** docs/superpowers/specs/2026-12-03-sidebar-redesign-design.md

## Global Constraints
- Soft colours only, on icons and ticks; surfaces stay glass or material.
- The behaviour and the config keys don't change, apart from the Heavenly merge.
- Minimum window size stays 620×560.

## Review Focus
- A config saved by 0.2.8 with "Heavenly Potion I": 2 → loads as "Heavenly Potion": 2. Checked in Task 1.
- A config with both Heavenly names → keeps the larger count. Checked in Task 1.
- A biome name the game adds later → generic symbol and grey colour, no crash. Checked in Task 2.
- The Terms and Permissions screens still show before the sidebar (MainWindow's first branches are kept).
- Start/Stop stay disabled in the same cases as now (same `.disabled` expressions).

---

### Task 1: One potion list
**Files:** Modify `Sources/DriftlineCore/Potions/Potions.swift`, `Sources/checks/PotionChecks.swift`; Modify `Sources/Driftline/UI/PotionsView.swift`.
**Produces:** `PotionCatalog.potions: [String]` (owners + others, no "Heavenly Potion I", alphabetical); `PotionConfig` decode maps `"Heavenly Potion I"` to `"Heavenly Potion"` (max of the two).
- [ ] Check: `PotionCatalog.potions` contains "Heavenly Potion" once and not "Heavenly Potion I"; no name twice; is sorted.
- [ ] Check: decoding `{"pops":{"Heavenly Potion I":2}}` gives `pops["Heavenly Potion"] == 2` and no "Heavenly Potion I" key; with both 1 and 3 → 3.
- [ ] Run checks: FAIL. Implement. Run checks: PASS. PotionsView shows one "Potions" section. Commit.

### Task 2: Biome style
**Files:** Create `Sources/DriftlineCore/Potions/BiomeStyle.swift`, `Sources/checks/BiomeStyleChecks.swift`.
**Produces:** `BiomeStyle.symbol(_ biome: String) -> String` (SF Symbol name) and `BiomeStyle.hue(_ biome: String) -> BiomeStyle.Hue` (`enum Hue { blue, teal, green, amber, orange, red, pink, purple, grey }`).
- [ ] Check: every `PotionConfig.allBiomes` has a non-generic symbol; an unknown name gives "circle.dashed" and `.grey`; case-insensitive.
- [ ] Run checks: FAIL. Implement. PASS. Commit.

### Task 3: Theme, tick style, sidebar and header
**Files:** Modify `Sources/Driftline/UI/Theme.swift` (Hue → Color, `TickStyle: ToggleStyle` with a colour, `CategoryIcon` view), `Sources/Driftline/UI/MainWindow.swift` (NavigationSplitView, `AppTab.hue`, one-line glass `HeaderCard`).
- [ ] Build; open the app and look at each tab. Commit.

### Task 4: Ticks everywhere
**Files:** PotionsView (biome chips with BiomeStyle), FishSaleView, SettingsView, MerchantsView: `.toggleStyle(.checkbox)` → `.toggleStyle(TickStyle(color:))` in the tab's colour.
- [ ] Build; look at the tabs; checks pass; secret scan; commit.
