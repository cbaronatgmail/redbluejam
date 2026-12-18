# Red Blue Jam — Playtest & Live Designer Inspector (`rbj_inspector`)

Phase 4 lightweight visual playtester and live Designer Inspector running directly on `packages/rbj_core` and `packages/rbj_gen` (`rbj_gen_core`).

## Quick Start

```powershell
cd apps/rbj_inspector
flutter run -d chrome
```

*(Also supports `-d edge`, or `-d windows` when the Visual Studio C++ Desktop workload is installed.)*

## Controls

- **Move (1 square at a time):** `WASD` or Arrow keys, or click any walkable tile.
- **Pick Up / Link / Place:** Click an item to pick it up; while holding a Connector, Color Converter, or Jammer, click any target to toggle links/aim, hover any empty Floor or Pressure Plate to preview dotted live beams, and click to place.
- **Shortcuts:** `Z` Undo · `R` Reset · `C` Clear Held Links · `Space` Step Optimal Solution · `1` Keep · `2` Polish · `3` Discard.
- **Designer HUD:** Switch between Play and Live Tile Editor (`Floor`, `Wall`, `Window`, `Barrier`, `Move @`) with real-time Two-Pass Necessity Verification, one-click `Prune Clutter`, `Copy JSON`, and `Generate W1–W4`.
