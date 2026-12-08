# Bhanchha art pipeline

Everything the game draws is rendered here with Blender 5.3 (`brew install --cask blender`), then packed into
`mobile/assets/bhanchha/` by `pack.py`. The game never loads 3D at runtime: it draws a pre-rendered kitchen,
one cut-out layer per map row (so cooks walk behind counters in front of them), item sprites and cook sprite sheets.

Source kits (all CC0, unpacked in `~/Documents/Jhamgat-art/bhanchha-src/`):

- KayKit Restaurant Bits 1.0 (free tier), Kay Lousberg: https://kaylousberg.itch.io/restaurant-bits
- KayKit Character Pack: Adventurers 2.0 (free tier), Kay Lousberg: https://kaylousberg.itch.io/kaykit-adventurers
- Kenney Food Kit 2.0: https://kenney.nl/assets/food-kit

Our own models (in `foods.py`): momo, dough, wrappers, chopped cabbage, tea leaves, bamboo tray, chef hat.
Sound effects are synthesised by `sfx.py` (no samples).

Render (paths in the scripts point at the scratch folder used when they were written; change `OUT` args as needed):

    B=/Applications/Blender.app/Contents/MacOS/Blender
    $B -b --factory-startup --python items.py   -- <this dir> <out>/items
    $B -b --factory-startup --python kitchen.py -- <this dir> <out>/k          # FAST=1 for a quick preview
    COOK="asha:Rogue:0.0:1.1:0.85" $B -b --factory-startup --python chars.py -- <this dir> <out>/cooks
    COOK="bir:Mage:0.6:1.0:1.0"    $B -b --factory-startup --python chars.py -- <this dir> <out>/cooks
    python3 pack.py

Camera: orthographic, 50° from straight down, 64 px per Blender unit (a tile is 2 units = 128 px).
The kitchen map in `kitchen.py` must match `_map` in `mobile/lib/features/games/bhanchha.dart`.
