# Red Blue Jam — Game Design & Formal Mechanics Specification (`DESIGN.md`)

This document is the authoritative Phase 1 rules specification for **Red Blue Jam (v1)**. Every rule, geometric hitbox, stateless evaluation step, and interaction defined here serves as the exact contract for the pure Dart rules engine (`packages/rbj_core`), the Two-Pass Necessity Verifier (`packages/rbj_gen`), and the Flutter client (`apps/rbj_mobile`).

---

## 1. Core Gameplay Loop & Player Actions

### 1.1 Turn-Based Stateless Structure & Landscape Grid Standards
- **Red Blue Jam** is played on a bounded 2D rectangular grid of width `W` (columns) and height `H` (rows) on a single flat plane (no vertical elevation or stacking tools on Crates).
- **100% Stateless Equilibrium:** Gameplay is strictly turn-based, deterministic, and history-free. Every configuration of placed tools and crates resolves from a canonical boot state to **one unique board equilibrium**—what you see on the grid is 100% of the puzzle state.
- **Landscape Single-Screen Standard (`W > H`):**
  - Target platform is iOS and Android smartphones in **landscape** orientation (`~19.5:9` to `20:9` display aspect ratio).
  - UI controls (`Held Tool`, `Clear Links`, `Undo`, `Reset`, `Menu`) sit in a slim **vertical side rail** so the board uses almost 100% of screen height on a **single fixed screen (zero camera panning or zooming)**.
  - Standard room dimensions always satisfy `W > H` (`~1.6:1` to `1.75:1` board aspect ratio, including outer perimeter walls), keeping tiles large (`~36–52 dp`) and fat-finger friendly while promoting natural left-to-right chamber flow:
    - **Compact / Intro Tier:** `11 x 7` or `12 x 7`
    - **Standard Campaign Tier:** `13 x 8` or `15 x 9`
    - **Large Synthesis Ceiling:** `16 x 9` or `17 x 10` *(hard maximum so touch targets never become cramped)*
- **Win Condition:** The level is solved immediately when the player reaches the **Exit** tile.

### 1.2 Player Inventory, Optical-Transparent Body & One-Square Movement
- **Optical-Transparent Body & Live Plate Preview:** The player's body **does not block laser beams** and **does not block Jammer rays**. Standing directly on an unoccupied **Pressure Plate** temporarily activates it while the player remains on that tile (providing instant zero-text feedback and live laser/gate preview); the instant the player steps off, the plate reverts (`false`), so plate-standing adds zero solver state overhead. *(Stepping off a Pressure Plate evaluates destination tile walkability after the player's foot lifts off, preventing an adjacent Inverted Gate from trapping the player on its own plate.)*
- **One-Square-at-a-Time Cardinal Walking:** When playing, the player **always moves strictly one grid square at a time** along cardinal directions—North (`(0, -1)`), South (`(0, +1)`), East (`(+1, 0)`), or West (`(-1, 0)`). Diagonal movement across corners and teleportation are disallowed. (On touchscreen UI, swiping or tapping an adjacent tile moves 1 square; tapping a farther reachable tile walks square-by-square along the shortest cardinal path.)
- **Single-Slot Inventory:** The player holds **at most one** carryable item (`Crate`, `Connector`, `ColorConverter`, or `Jammer`) at a time, or is empty-handed (`None`).
- **Adjacent Tile Interaction (`PICK_UP` / `PLACE`):**
  - Carryable items can be placed onto **any unoccupied `Floor` or `Pressure Plate` tile** (even if crossed by a laser beam).
  - **Disallowed Placement Tiles:** Items **cannot** be placed onto:
    - `Item Barrier` tiles (prevents smuggling items across multi-tile barriers by dropping them inside the field from one side and grabbing them from the other),
    - `Gate` doorway tiles (prevents undefined states when a Gate closes onto a placed item),
    - `Exit`, `Wall`, `Window`, static fixture housings (`Emitter`, `Receiver`), or any tile already occupied by another item.
  - To pick up an item or place a held item onto an unoccupied `Floor` or `Pressure Plate` tile, the player stands on any **cardinally adjacent (`N/S/E/W`) walkable tile** and interacts with that target tile.
  - **Self-Trap Prevention on Gate Doorways:** If the player stands directly inside an `Open Gate` tile `(x_G, y_G)` and attempts a `PICK_UP` or `PLACE` on an adjacent tile that would cause Gate `G` to become `Closed` or `FAULTED`, that move is rejected (you cannot close a Gate onto yourself).
  - Occupied `Floor` and `Pressure Plate` tiles contain a physical object (`walkable = false`). Unoccupied `Floor` and `Pressure Plate` tiles are walkable (`walkable = true`).

### 1.3 Link Configuration & Retention UX
- **Connectors** and **Color Converters** maintain an unordered set of target node IDs (`Set<NodeId>`), where each valid target is an `Emitter`, `Receiver`, or another placed `Connector` / `ColorConverter` that has **Static Architectural Sightline** (Section 3.3) from the placement tile. There is no artificial cap on simultaneous links.
- **Jammers** maintain at most one selected target ID (`TargetId?`), where valid targets are any `Gate`, `Emitter`, `Connector`, or `ColorConverter`.
- **Keep Links by Default:**
  - Picking up a `Connector`, `ColorConverter`, or `Jammer` **retains its previously selected target(s)** in memory by default.
  - While holding the tool, the UI provides:
    1. **Tap-to-Toggle Target:** Tapping any valid target node/device adds or removes it from the held tool's target list.
    2. **One-Tap "Clear Links" Button:** Immediately clears all retained links on the held tool.
    3. **Live Dotted Drag/Hover Preview:** Sliding or hovering across candidate `Floor` and `Pressure Plate` tiles dynamically projects dotted preview rays from the hovered tile—showing which retained/selected links clear wall corners and windows, where beams will cross, and which Gates will actuate before committing placement.
  - Retained links blocked by a permanent solid `Wall` from the newly chosen placement tile are dropped upon placement. Links aimed across *dynamic* obstacles (`Closed Gate`, `Crate`, placed `Connector`/`Converter`, or `Crossing Beam`) **are allowed and retained**, so pre-aimed beams shoot straight through as soon as the obstacle clears.

---

## 2. Board Elements Catalog

### 2.1 Static Tiles & Direct Shape-Badge Wiring

To avoid spaghetti floor wires on a dark landscape mobile board, **Receivers** and **Pressure Plates** bind directly to Gates using matching geometric **shape badges (`●`, `▲`, `■`, `◆`)**—1 pip on `Standard` / `Inverted` Gates, and 2 color-coded pips on `Dual-Color` Gates (no hidden multi-source `OR` buses).

| Element | Grid Footprint | Properties & Rules |
| :--- | :--- | :--- |
| **Floor** | `1x1` open | Walkable and **accepts placement of any carryable item** when unoccupied; impassable when occupied by a placed item. Transparent to all rays when unoccupied. |
| **Wall** | `1x1` solid square | Permanently blocks walking, item placement, Static Architectural Sightline, lasers, and jammer rays. |
| **Exit** | `1x1` open | Walkable; reaching this tile completes the puzzle. Items cannot be placed here. Transparent to all rays. |
| **Window** | `1x1` barrier | Blocks player movement (empty-handed or carrying) and item placement. Completely transparent to lasers and jammer signals. |
| **Item Barrier** | `1x1` field | **Empty-handed player walks freely through**; **player carrying any item is blocked**, and **items cannot be placed here**. Completely transparent to lasers and jammer signals. |
| **Pressure Plate** | `1x1` floor switch | Walkable and **accepts placement of any carryable item** when unoccupied; impassable when occupied. Displays a shape badge (`● ▲ ■ ◆`). Active (`true`) iff weighted by a placed **Crate**, **any placed tool** (placed tools remain 100% active while holding down the plate), or temporarily while the **player stands on it** (live feedback/preview). |
| **Emitter** | `1x1` housing (`r = 0.18`) | Impassable static laser source (`color`: `Red` or `Blue`, `hop = 0`). Connectors/Converters can link to it; a level may also specify `fixedTargets` (e.g., pre-linked to a Receiver across a room from turn 0). Disabled while jammed. |
| **Receiver** | `1x1` housing (`r = 0.18`) | Impassable color-keyed sensor (`color`: `Red` or `Blue`) displaying a shape badge (`● ▲ ■ ◆`). Active (`true`) iff at least one live beam of its matching color reaches its center without being faulted. Cannot be jammed directly. |
| **Standard Gate** | `1x1` doorway | Displays 1 shape badge pip bound to a single Receiver or Pressure Plate `src`. **Closed** when `src` is `false`; **Open** when `src` is `true` or when **Jammed**. Items cannot be placed in Gate doorways. Closed Gates block walking, lasers, and jammer rays to objects behind them. |
| **Inverted Gate** | `1x1` doorway | Displays 1 inverted/hollow shape badge pip bound to a single Receiver or Pressure Plate `src`. Normally-open: **Open** when `src` is `false` or when **Jammed**; **Closed** when `src` is `true` (and unjammed). Items cannot be placed in Gate doorways. |
| **Dual-Color Gate** | `1x1` doorway | Displays 2 shape badge pips bound to one Red input `src_red` and one Blue input `src_blue` (Receiver or Plate). **Open** iff `(src_red && src_blue)` is `true`, or when **Jammed**; otherwise **Closed**. Items cannot be placed in Gate doorways. |

### 2.2 Carryable Tools

| Tool | Obstacle Profile When Placed | Functional Behavior |
| :--- | :--- | :--- |
| **Crate** | Solid blocker (`r = 0.38`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Weighs down Pressure Plates and physically occludes laser beams and jammer rays. Cannot be jammed; cannot have tools stacked on top of it. |
| **Connector** | Tall crystal pylon (`r = 0.18`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Relays its winning incoming laser color (`Red` or `Blue`) at `h_min + 1` hops along all its configured links. Blocks unrelated third-party lasers passing within `0.18` of its center; does **not** block jammer signals. Disabled while jammed. |
| **Color Converter** | Tall crystal pylon (`r = 0.18`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Resolves winning incoming laser color by fewest hops exactly like a Connector, then emits the **opposite** color (`Red -> Blue`, `Blue -> Red`) at `h_min + 1` hops along its links. Blocks unrelated third-party lasers (`r = 0.18`); does **not** block jammers. Disabled while jammed. |
| **Jammer** | Low-profile tripod (`r = 0.0`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Aims a wireless jamming signal at one configured target (`Gate`, `Emitter`, `Connector`, or `ColorConverter`). Disables that target while an unobstructed straight ray hits any of the target's sample points (Section 3.4). **Does not block laser beams** or other jammers. Cannot itself be targeted by another Jammer. |

---

## 3. Exact 2D Coordinate & Raycast Geometry

### 3.1 Grid Space & Hitboxes
- Cell `(x, y)` spans `[x, x + 1] x [y, y + 1]` with center `(x + 0.5, y + 0.5)`.
- **Full-Square Obstacles (`Wall`, `Closed Gate`, `Faulted Gate`):** Closed axis-aligned square `[x, x + 1] x [y, y + 1]`.
  - **Diagonal Corner Pinch Rule:** If two active Full-Square Obstacles share a corner vertex—e.g., `(x, y)` and `(x + 1, y + 1)`—any ray passing through the exact vertex `(x + 1, y + 1)` touches both squares and is **blocked** (zero-width diagonal gaps never transmit beams or jammer signals).
- **Circular Center Obstacles:** Centered at `(x + 0.5, y + 0.5)`:
  - `Crate`: radius `r_crate = 0.38`
  - `Emitter`, `Receiver`, placed `Connector`, placed `ColorConverter`: radius `r_pylon = 0.18` *(compact core radius blocks beams passing directly through the pylon while allowing shallow `1:4` diagonal rays through adjacent rows on wide `15x9` landscape grids to clear cleanly)*
  - Placed `Jammer`: radius `0.0` (non-occluding)
  - `Player Body`: radius `0.0` (transparent)

### 3.2 Dynamic Link Normalization
- When a `Connector` or `ColorConverter` `A` on tile `T_A` is linked to another placed `Connector` or `ColorConverter` `B` on tile `T_B`, the link `{A, B}` is **undirected/symmetric**: linking `A` to `B` establishes the shared optical link between `A` and `B`. If `B` is picked up and moved to tile `T_B'`, `{A, B}` moves with `B` unless cleared or permanently wall-blocked.

### 3.3 Static Architectural Sightline (Link Validity)
- Node `A` at center `P_A` and Node `B` at center `P_B` (`A != B`) have **Static Architectural Sightline** iff the open segment `P_A -> P_B` (parameter `t in (0, 1)`):
  1. Does not intersect the interior or pinched corner of any `Wall` square, and
  2. Does not intersect the `r_pylon = 0.18` circle of any *third* permanent static housing (`Emitter` or `Receiver` other than `A` and `B`).
- `Windows`, `Item Barriers`, `Gates` (open or closed), and dynamic placed items (`Crates`, `Connectors`, `Converters`, `Jammers`) do **not** break Static Architectural Sightline.

### 3.4 Jammer Multi-Point Sample Raycast
A placed `Jammer` at center `J = (x_J + 0.5, y_J + 0.5)` successfully jams its configured target `T` iff **at least one** straight sample segment `J -> S_i` is unobstructed by **Jammer Blockers**, reusing the exact same segment-vs-square/circle intersection function used for lasers:
- **Jammer Blockers:** `Wall` squares, `Closed/Faulted Gate` squares (*other than `T` itself*), placed `Crates` (`r = 0.38`), and unrelated permanent housings (`Emitter` or `Receiver` other than `T`, `r = 0.18`).
- **Non-Blockers for Jammers:** `Window`, `ItemBarrier`, `Open Gate`, `Player Body`, active `Laser Beams`, and placed `Connectors` / `ColorConverters` / `Jammers`.
- **Deterministic Target Sample Points `{S_i}`:**
  - **If `T` is a Gate at `(x_G, y_G)` (5 sample points across the doorway bar):**
    - `Horizontal` doorway Gate: `(x_G + u, y_G + 0.50)` for `u in {0.50, 0.30, 0.70, 0.10, 0.90}`.
    - `Vertical` doorway Gate: `(x_G + 0.50, y_G + u)` for `u in {0.50, 0.30, 0.70, 0.10, 0.90}`.
  - **If `T` is an Emitter, Connector, or ColorConverter at `C = (x_T + 0.5, y_T + 0.5)` (3 sample points):**
    - Let `n_perp` be the unit vector perpendicular to `(C - J)`. Sample `{C, C + 0.16 * n_perp, C - 0.16 * n_perp}`.
- **Hit & Visual Rendering Rule:** Test samples in center-first order above. The **first** unobstructed sample `S_hit` immediately confirms `isJammed[T] = true`, and the UI draws the Jammer's wireless indicator ray cleanly from `J` to `S_hit`.

---

## 4. Stateless Laser Network & Fixed-Point Evaluation Pipeline

Board evaluation is a pure function `Evaluate(boardLayout) -> BoardEquilibrium` with **zero dependence on previous turns**.

### 4.1 Canonical Boot State (`M_0`)
Every evaluation starts cleanly from `M_0`:
1. **Pressure Plates (Static for the evaluation):** Each `PressurePlate` `P` sets `plateActive[P] = (P.hasPlacedItem || playerPos == P.pos)`. *(In the Macro-Action BFS solver, `playerPos` is omitted—always `plateActive[P] = P.hasPlacedItem`—since standing on a plate cannot persist once the player steps off toward any other tile or Exit.)*
2. **Initial `M_0.nodeOut`:** Every placed `Connector` and `ColorConverter` starts `Off` (`Emitters` are evaluated live in Step B/C).
3. **Initial `M_0.gateOpen`:** Each `Gate` initializes from Pressure Plate inputs alone (`Standard`/`Dual-Color` Gates start `false` unless already satisfied by active Pressure Plates; `Inverted` Gates start `true` unless closed by an active Pressure Plate).

### 4.2 Single Micro-Tick Transition `M_{k+1} = Step(M_k)`

#### Step A — Jammer Resolution
- Using `M_k.gateOpen` to determine which Gates are currently Closed (`!isOpen`), evaluate every placed `Jammer` via the Multi-Point Sample Raycast (Section 3.4).
- If Jammer `J_1` targets Gate `G_1`, `G_1` never blocks `J_1`. If Jammer `J_2` aims *through* `G_1` at target `T_2`, `G_1` blocks `J_2` in tick `k` iff `M_k.gateOpen[G_1] == false` (once `G_1` opens in `M_{k+1}`, `J_2` passes through `G_1` on tick `k + 1`).
- Output: `isJammed[entity]`.

#### Step B — Candidate Laser Ray Emission & Physical Clipping
- Every unjammed `Emitter` has active output `Active(emitter.color, hop = 0)`. Any jammed `Emitter`, `Connector`, or `ColorConverter` has effective output `Off` for this tick.
- Other unjammed placed `Connectors` / `ColorConverters` emit using their `M_k.nodeOut` state (`Off` or `Active(color, hop)`).
- For every active optical link `{A, B}` with Static Architectural Sightline:
  1. **One side active (`A` active, `B` off — or `B` is a `Receiver`):** Emit one candidate directed ray `A -> B` with `(A.color, A.hop)`.
  2. **Both `A` and `B` active with the SAME color:**
     - If `A.hop < B.hop`: emit `A -> B` with `(A.color, A.hop)`.
     - If `B.hop < A.hop`: emit `B -> A` with `(B.color, B.hop)`.
     - If `A.hop == B.hop`: emit paired same-link rays `A -> B` and `B -> A` at `A.hop` (paired same-color rays on the same link `{A, B}` do not collide with each other, forming a solid beam across `A..B` that blocks transverse crossing beams).
  3. **Both `A` and `B` active with OPPOSITE colors (`A` Red, `B` Blue):**
     - **Asymmetric Pressure (`A.hop < B.hop`):** `A`'s stronger beam overpowers the link and emits `A -> B` across the full segment (delivering `A`'s color at `A.hop` to `B` if unobstructed). Symmetrically if `B.hop < A.hop`, emit `B -> A`.
     - **Equal Pressure (`A.hop == B.hop`):** Emit two head-on half-rays `A -> Mid(A, B)` and `B -> Mid(A, B)` that terminate at the exact geometric midpoint `0.5 * (P_A + P_B)`. Neither reaches the opposite node.
- **Physical Obstacle Clipping:** Clip each candidate ray `P_start -> P_end` to the earliest hit `t_phys in (0, 1]` against **Laser Physical Blockers**:
  - `Wall` squares and currently Closed Gate squares (`!M_k.gateOpen[G]`)
  - Placed `Crates` (`r = 0.38`)
  - Unrelated `Emitter`, `Receiver`, placed `Connector`, and placed `ColorConverter` pylons (`r = 0.18`, excluding the ray's own start/end nodes)

#### Step C — Universal Beam-vs-Beam Crossing Resolution
- **Rule:** **Any** two non-collinear candidate laser rays that intersect in open space (excluding shared source/target endpoint nodes) mutually stop each other at their exact intersection point—**whether opposite colors (`Red x Blue`) or same color (`Red x Red`, `Blue x Blue`)**.
- **Upstream Persistence & Wavefront Cascade:**
  - Each cut ray continues to exist physically from its origin up to its cut point `d_cut`, and ceases beyond `d_cut`.
  - Pairwise ray intersections `(i, j)` at Euclidean distances `(d_i, d_j)` from their origins are resolved in increasing wavefront order of `T_{ij} = max(d_i, d_j)` (tie-break `min(d_i, d_j)`):
    - When event `(i, j)` is processed, if `currentLen[i] >= d_i - 1e-9` and `currentLen[j] >= d_j - 1e-9` (neither ray was already cut upstream), both truncate: `currentLen[i] = min(currentLen[i], d_i)` and `currentLen[j] = min(currentLen[j], d_j)`.
    - *(Equidistant multi-way ties at identical `T` truncate all participating rays symmetrically before advancing to strictly larger `T`.)*
  - A directed ray `A -> B` **delivers** its `(color, hop)` signal to endpoint `B` iff `currentLen[A -> B] >= ||P_B - P_A|| - 1e-7`.

#### Step D — Next Hop-Count & Color Evaluation (`M_{k+1}.nodeOut`)
- **Emitters:** `Active(emitter.color, 0)` if unjammed, else `Off`.
- **Placed Connectors & Color Converters:**
  - If jammed: `Off`.
  - Otherwise, examine all signals `(color, hop_source)` **delivered** to node `N` in Step C:
    - Let `h_red = min { hop_source | delivered Red signals }` (`infinity` if none).
    - Let `h_blue = min { hop_source | delivered Blue signals }` (`infinity` if none).
    - Any hop count `>= numLaserNodes` is treated as `infinity` (guarantees unrooted loops never sustain themselves).
    - If `h_red == infinity` and `h_blue == infinity`: `Off`.
    - If `h_red < h_blue`: winning input is `(Red, h_red)`.
    - If `h_blue < h_red`: winning input is `(Blue, h_blue)`.
    - If `h_red == h_blue` (finite equal hop tie!): **Neutralized (White Crystal)** -> `Off` (outputs no beam).
    - Output for `Connector`: `Active(winningColor, h_win + 1)`.
    - Output for `ColorConverter`: `Active(invert(winningColor), h_win + 1)`.
- **Receivers:** `receiverActive[R] = true` iff at least one signal of `R.color` was delivered to `R` in Step C.

#### Step E — Direct Gate Evaluation (`M_{k+1}.gateOpen`)
- For each `Gate` `G`:
  - If `isJammed[G] == true`: `M_{k+1}.gateOpen[G] = true` (**Jammer always forces any Gate Open**).
  - Else evaluate its direct shape-badge input(s) (each `src` is a single `Receiver` or `PressurePlate`):
    - `Standard Gate(src)`: `isOpen = isActive(src)`
    - `Inverted Gate(src)`: `isOpen = !isActive(src)`
    - `Dual-Color Gate(src_red, src_blue)`: `isOpen = isActive(src_red) && isActive(src_blue)`

### 4.3 Fixed-Point Convergence & Faulted Oscillation Guard
Iterate `M_{k+1} = Step(M_k)` until `M_m == M_n` for some earlier snapshot `n < m` (typically `1` to `5` ticks; capped at `K_max = 64`):
1. **Exact Fixed Point (`n == m - 1`, i.e., `M_{k+1} == M_k`):**
   - Clean equilibrium (`faultedGates = empty`, `faultedReceivers = empty`, `faultedNodes = empty`).
2. **Periodic Cycle (`n < m - 1`, e.g., an Inverted Gate cutting its own Receiver beam, or symmetric equal-hop cross-cutting relays):**
   - Collect the repeating cycle `C = {M_n, M_{n+1}, ..., M_{m-1}}`.
   - Any `Receiver` or `Connector`/`Converter` whose output varies across `C` is marked **`FAULTED`** (visually flickering; locked `Off` / `false`).
   - Any `Gate` whose `isOpen` varies across `C` is marked **`FAULTED`** (visually crackling/flickering barrier; locked **Closed / Impassable** for walking, lasers, and jammer rays behind it).
   - Run one clean convergence pass from `M_0` with all `FAULTED` elements locked off/closed so downstream non-oscillating branches settle cleanly against the fault boundary.

---

## 5. Complete Mechanic Interaction Matrix

### 5.1 Spatial, Traversal & Ray Matrix

| Board Element / State | Walk (Empty-Handed) | Walk (Carrying Item) | Place Item Here? | Static Link Aim Across? | Red / Blue Laser Ray | Jammer Signal Across? | Targetable by Jammer? (Effect) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Floor (Empty)** | Yes | Yes | **Yes** | Yes | Passes | Passes | No |
| **Wall** | Blocked | Blocked | No | **Blocked** | **Blocked** | **Blocked** | No |
| **Exit** | Yes (Wins) | Yes (Wins) | No | Yes | Passes | Passes | No |
| **Window** | **Blocked** | **Blocked** | No | Yes | Passes | Passes | No |
| **Item Barrier** | **Yes** | **Blocked** | **No** | Yes | Passes | Passes | No |
| **Pressure Plate (Empty)** | Yes *(Presses while standing)* | Yes *(Presses while standing)* | **Yes** | Yes | Passes | Passes | No |
| **Standard Gate (Closed)** | Blocked | Blocked | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** |
| **Standard Gate (Open)** | Yes | Yes | **No** | Yes | Passes | Passes | **Yes -> Holds Open** |
| **Inverted Gate (Open)** | Yes | Yes | **No** | Yes | Passes | Passes | **Yes -> Locks Open** |
| **Inverted Gate (Closed)** | Blocked | Blocked | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** |
| **Dual-Color Gate (Closed)** | Blocked | Blocked | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** |
| **Dual-Color Gate (Open)** | Yes | Yes | **No** | Yes | Passes | Passes | **Yes -> Holds Open** |
| **Faulted Gate (Flickering)** | **Blocked** | **Blocked** | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** |
| **Emitter (Active / Jammed)** | Blocked | Blocked | No | Blocked *(if 3rd party)* | **Blocked** (`r=0.18`)* | **Blocked** (`r=0.18`)* | **Yes -> Disables Output** |
| **Receiver (Red / Blue)** | Blocked | Blocked | No | Blocked *(if 3rd party)* | **Blocked** (`r=0.18`)* | **Blocked** (`r=0.18`) | No |
| **Placed Crate** | Blocked | Blocked | No | Yes | **Blocked** (`r=0.38`) | **Blocked** (`r=0.38`) | No |
| **Placed Connector** | Blocked | Blocked | No | Yes | **Blocked** (`r=0.18`)* | Passes | **Yes -> Disables Output** |
| **Placed Color Converter** | Blocked | Blocked | No | Yes | **Blocked** (`r=0.18`)* | Passes | **Yes -> Disables Output** |
| **Placed Jammer** | Blocked | Blocked | No | Yes | **Passes** (`r=0.0`) | Passes | No |
| **Active Laser Beam** | Yes *(Transparent)* | Yes *(Transparent)* | *(Floor/Plate OK)* | Yes | **Stops Both at Cross!** | Passes | No |
| **Player Body** | — | — | — | Yes | **Passes** *(Transparent)* | **Passes** | No |

*\*Note: A laser node (`Emitter`, `Receiver`, `Connector`, `ColorConverter`) never blocks rays for which it is the source or target endpoint—it only blocks unrelated third-party rays passing within `r = 0.18` of its center. Similarly, a Jammer targeting an `Emitter` never treats that `Emitter` as blocking its own jam ray.*

### 5.2 Compound Edge Cases & Worked Resolutions

1. **Same-Color Crossing (`Red x Red` or `Blue x Blue`):** Both beams mutually stop at their exact intersection point `X`. Each beam remains live from its origin up to `X`.
2. **Opposite-Color Crossing (`Red x Blue`):** Identical spatial collision—both stop at `X`, remaining live upstream of `X`.
3. **3-Beam Blocking Cascade:** Suppose `Ray 1` crosses `Ray 2` at distance `1.2` along `Ray 2` (`d_1 = 2.0`), and `Ray 2` would cross `Ray 3` at distance `5.5` along `Ray 2`. Wavefront event `T_{12} = 2.0` truncates `Ray 2` to length `1.2`, so `Ray 2` never reaches `5.5`, allowing `Ray 3` to pass cleanly to its receiver.
4. **Head-On Opposite-Color Direct Link (`A <-> B`):**
   - Equal hops (`A = Red@1`, `B = Blue@1`): Red and Blue meet and cancel at the **exact midpoint** of segment `AB`.
   - Unequal hops (`A = Red@1`, `B = Blue@2`): `A`'s stronger beam (`1 < 2`) pushes all the way across `AB` into `B`.
5. **Multi-Color Connector Tie (`h_red == h_blue`):** If `Connector C` simultaneously receives delivered Red at `hop 1` and delivered Blue at `hop 1`, `C` becomes **Neutralized** (glowing white crystal) and emits **zero** beams. Lengthening Blue by one extra Connector (`h_blue = 2`) lets Red (`1 < 2`) win so `C` emits Red (`hop 2`).
6. **Color Converter Self-Feedback Stability:** Suppose `Emitter_Red (0) -> Connector A -> ColorConverter B`, with `{A, B}` linked:
   - `A` resolves to `Red@1`; `B` receives `Red@1` and outputs `Blue@2`.
   - Back on `{A, B}`, `A` (`hop 1`) beats `B` (`hop 2`), settling cleanly to `(A = Red@1, B = Blue@2)` with zero oscillation.
7. **Cross-Cutting Relay Priority (Stateless):**
   - If a 1-hop relay's output (`E_R -> C1 -> R1`) crosses a 2-hop relay's input (`E_B -> C_mid -> C2`), `C1` ignites on Tick 1 and cuts `C_mid -> C2` on Tick 2 before `C2` ever receives power—settling deterministically with `C1` winning regardless of placement order!
   - If two equal-hop relays symmetrically cut each other's inputs (`C1@1` cuts `E_B -> C2` AND `C2@1` cuts `E_R -> C1`), both enter a deterministic 2-tick cycle `{Off, On}` and lock **`FAULTED` (flickering / Off)**.
8. **Self-Cutting Inverted Gate Oscillator:** If a beam passes through `Inverted Gate G` into `G`'s own `Receiver R`, ticks alternate `(Open/On -> Closed/Off)`, triggering the Fault Guard: `R` and `G` flicker **`FAULTED`** (`R = false`, `G = Closed/Impassable`). **Jamming `G`** overrides the fault and forces `G` stably **Open**.
9. **Disconnected Loop Extinction:** Because every evaluation starts cleanly from `M_0` (`Connectors = Off`, only unjammed `Emitters = hop 0`), unrooted connector loops (`C1 <-> C2` with their Emitter jammed or blocked) immediately evaluate `Off` on Tick 1—zero phantom decay.
10. **Tool Placed on Pressure Plate:**
    - A `Jammer` placed on `PressurePlate P` sets `plateActive[P] = true`, jams its visible target `T`, and lets third-party lasers pass right over `P`.
    - A `Connector` or `ColorConverter` placed on `PressurePlate P` sets `plateActive[P] = true`, relays/inverts lasers, and blocks unrelated third-party lasers passing within `0.18` of `P`'s center.
11. **Gate Self-Trap Prevention:** Standing inside an `Open Gate` doorway `(x_G, y_G)` and executing a `PICK_UP` or `PLACE` on an adjacent tile that closes `G` is rejected as an illegal self-trapping move.

---

## 6. Stateless Macro-Action BFS Solver & Equivalence Pruning

Because the player is transparent and every board layout has one unique stateless equilibrium, Phase 2's solver is a clean, ultra-fast **uniform-cost FIFO Queue BFS** over connected walkable zones.

### 6.1 Connected Walkable Zones
Given the settled equilibrium of the current `placedItems` and `heldToolKind`:
- A cell `c` is **walkable** iff `c` is unoccupied `Floor`, `Exit`, unoccupied `PressurePlate`, `Open Gate`, or (`ItemBarrier` when `heldToolKind == None`).
- Partition all walkable cells into 4-way connected components (`1–3` zones per room). Moving anywhere inside a connected zone `Z` is completely free and never changes board state.

### 6.2 Canonical BFS State Key
Each node in the BFS `visited` set is keyed purely by:
1. `playerZoneId` (lexicographically smallest cell `(x_min, y_min)` in the player's connected walkable zone `Z`)
2. `heldToolKind` (`None | Crate | Connector | ColorConverter | Jammer`) — *held links are omitted from the solver key because `PLACE` branches over all semantically distinct target configs*
3. `placedItems` (sorted compact tuple list over the `2..6` placed items on the board: `(cellIndex, ItemKind, targetOrLinkMask)`)

*(Zero circuit-history bitmasks or beam-sliced zones are needed!)*

### 6.3 Uniform-Cost Macro-Action Transitions & Placement Equivalence Pruning
From a state `S` with player in walkable zone `Z`:
1. **`REACH_EXIT`:** Immediate win if `Exit in Z`.
2. **`PICK_UP(tile, standSide)` (`cost = 1`):** Available when `heldToolKind == None` and occupied `tile` (`Floor` or `PressurePlate`) has at least one cardinally adjacent cell `c in Adj(tile) ∩ Z` (`<= 4` candidate stand sides). For each such `c`:
   - Evaluate the stateless post-pickup board equilibrium; reject `c` if `c` is a `Gate` doorway that closed upon pickup (Section 1.2).
   - Map `c` to its post-pickup walkable zone `Z'_post(c)` and emit one transition per distinct resulting canonical state. *(Testing each cardinal side `c` handles puzzles where lifting a weight off a Pressure Plate shuts a Gate and splits the room depending on which side you stood on.)*
3. **`PLACE(tile, standSide, semanticConfig)` (`cost = 1`):** Available when `heldToolKind != None` and unoccupied `tile` (`Floor` or `PressurePlate`) has at least one cardinally adjacent cell `c in Adj(tile) ∩ Z` (`c != tile`).
   - **Placement Equivalence Pruning (Keeping Free-Floor BFS Fast):** Within each reachable zone `Z`, prune functionally identical floor placements (always preserving tiles that act as 1-tile corridor choke points if needed):
     - **Inactive "Parked" Drop (`Jammer(null)`, unlinked `Connector`/`Converter`, or inactive `Crate`):** Collapse all non-plate, non-beam-intersecting, non-choke `Floor` tiles adjacent to `Z` into **1 canonical parking tile** per zone.
     - **`Jammer(target)`:** Collapse all non-plate, non-choke `Floor` tiles adjacent to `Z` that successfully jam `target` into **1 canonical floor tile per target** (since Jammers have `r = 0.0` and never block lasers).
     - **`Crate`:** Branch only on `PressurePlate` tiles, tiles intersecting active or configured optical/jammer rays, plus **1 canonical parking tile**.
     - **`Connector` / `ColorConverter`:** Group candidate tiles by `(isPressurePlate, architecturalSightlineMask, settledBoardEquilibrium)` and prune target link subsets that yield identical active beam/gate outcomes.
   - *(Phase 2's test suite verifies equivalence-pruned BFS against unpruned exhaustive BFS on a validation corpus to confirm 100% optimality invariance.)*
