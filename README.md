# SpellBoard for iPhone & iPad

A native Universal SwiftUI iOS & iPadOS tabletop crossword tile game supporting **vs. Computer (Easy/Medium/Hard)**, **2-Player Face-to-Face Tabletop** on iPad, and **2–4 Player Pass & Play**, styled with Apple's **Liquid Glass** design system.

## Features
- **2-Player Face-to-Face Tabletop Mode**: Both players see their tile racks simultaneously — Player 2's station at the top is rotated 180° for sitting across the iPad, while Player 1's station at the bottom is upright.
- **Rotatable 15×15 Board**: One-tap **Flip 180°** and **Rotate 90°** board controls with smooth spring animation.
- **Instant 1:1 Touch-and-Drag**: Touch down and drag tiles directly from rack to board, across board squares, off the board to return, or within your rack to reorder. Floating tiles automatically rotate to match the board's orientation as you drag over it. Tap-to-place is also supported.
- **Per-Player Countdown Timers**: Configurable chess-clock timers (`Off`, `10 min`, `15 min`, `25 min`) with color warnings under 2:00 / 0:30 and a Pause/Resume control.
- **Classic Rules & Scoring**: 100-tile bag, standard bonus multipliers (`DL`, `TL`, `DW`, `TW`, center `★`), cross-word scoring, blank tile A–Z picker, +50 full-rack bonus, tile swap, and endgame rack adjustments.
- **Clean English Dictionary**: Bundled with 63,532 English words using everyday 2-letter dictionary words (no abbreviations), plus an optional House Rules toggle.
- **Native Apple Design**: Liquid Glass UI on iPadOS 26+ (with frosted material fallback on iPadOS 17–25), standard Apple San Francisco UI typography paired with tactile rounded-letter wooden tiles, and a native iOS app icon.

## Building in Xcode
1. Open `SpellBoard.xcodeproj` in Xcode (15+ for iPadOS 17+, Xcode 26+ for native Liquid Glass).
2. Select the **SpellBoard** target → **Signing & Capabilities** → choose your Apple Development Team.
3. Select an iPad or iPad Simulator destination and press **⌘R** to run.

## Project Structure
- `SpellBoard/SpellBoardApp.swift` — App entry point
- `SpellBoard/Models/WordGameModels.swift` — Tiles, bonus squares, players, move records
- `SpellBoard/Engine/WordDictionary.swift` — Bundled dictionary loader (`Resources/words.txt`)
- `SpellBoard/Engine/WordGameEngine.swift` — Crossword tile rules, scoring, and per-player timer engine
- `SpellBoard/Engine/TileDragController.swift` — Rotation-aware 1:1 touch-and-drag controller
- `SpellBoard/Views/LiquidGlassStyle.swift` — Native Liquid Glass modifiers & ambient backdrop
- `SpellBoard/Views/TileView.swift` — Tactile letter tile component
- `SpellBoard/Views/BoardView.swift` — Interactive rotatable 15×15 board
- `SpellBoard/Views/RackView.swift` — Liquid Glass tile rack
- `SpellBoard/Views/SheetsAndOverlays.swift` — Pass curtain, blank picker, swap, new game, game over, rules
- `SpellBoard/Views/ContentView.swift` — Responsive iPad Tabletop & Pass-and-Play layouts
