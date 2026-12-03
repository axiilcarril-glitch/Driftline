# Sidebar redesign and one potion list (2026-12-03)

## Why
The owner finds the current window plain. They want it nicer to look at and more precise to use.
Approved from a mockup on 2026-12-03, with "a little bit more liquid glassy".

## What changes
- **Sidebar:** the categories move from the segmented bar to a sidebar on the left. Each category
  has a small rounded icon in its own soft colour: Fishing blue, Merchants amber, Fish Sale green,
  Potions purple, Extras pink, Capture orange. Settings and Coming Soon sit apart at the bottom, in grey.
- **Header:** one Liquid Glass line holding the status pill (Running/Paused/Idle), the biome
  (with its icon), catches, the last merchant, and Start/Stop.
- **Biomes:** each biome gets its own SF Symbol and colour. The tick box is a custom rounded box
  that fills with the biome's colour and shows a check mark.
- **Tick boxes:** the same rounded tick style everywhere else (webhook boxes, fish sale species),
  in the category's colour.
- **Glass:** more Liquid Glass than the mockup: the sidebar, header and cards stay glass on
  macOS 26, and frosted material on older systems.
- **Potions:** one "Potions" list holding every potion, alphabetical, with each potion once.
  The duplicate "Heavenly Potion I" is removed; "Heavenly Potion" stays. A saved choice for
  "Heavenly Potion I" moves over to "Heavenly Potion".

## Not changing
What the macro does, the settings saved in config.json (apart from the Heavenly merge), the text
of explanations, and the window's minimum size.

## Approaches
1. **SwiftUI NavigationSplitView with a custom sidebar row and a custom ToggleStyle (picked).**
   Native, keeps Liquid Glass, and touches only UI files and Theme.swift.
2. A hand-made HStack sidebar: more control over the look, but it loses the native sidebar's glass
   and resizing.
3. Restyling the segmented bar only: cheapest, but it isn't what the owner asked for.

## Left to the builder
The exact SF Symbols and colour values (soft, never saturated) and spacing. A biome without an
obvious symbol uses a generic one.
