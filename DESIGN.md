# Red Blue Jam — Game Design & Formal Mechanics Specification (`DESIGN.md`)

This document is the authoritative Phase 1 rules specification for **Red Blue Jam**. Every rule, geometric hitbox, evaluation step, and interaction defined here serves as the exact contract for the pure Dart rules engine (`packages/rbj_core`), the Two-Pass Necessity Verifier (`packages/rbj_gen`), and the Flutter client (`apps/rbj_mobile`).

---

## 1. Core Gameplay Loop & Player Actions

### 1.1 Turn-Based Structure & Landscape Grid Standards
- **Red Blue Jam** is played on a bounded 2D rectangular grid of width `W` (columns) and height `H` (rows) on a single flat plane (no vertical elevation or stacking tools on Crates).
- **Landscape Single-Screen Standard (`W > H`):**
  - Target platform is iOS and Android smartphones in **landscape** orientation (`~19.5:9` to `20:9` display aspect ratio).
  - UI controls (`Held Tool`, `Clear Links`, `Undo`, `Reset`, `Menu`) sit in a slim **vertical side rail** so the board uses almost 100% of screen height on a **single fixed screen (zero camera panning or zooming)**.
  - Standard room dimensions always satisfy `W > H` (`~1.6:1` to `1.75:1` board aspect ratio, including outer perimeter walls), keeping tiles large (`~36–52 dp`) and fat-finger friendly while promoting natural left-to-right chamber flow:
    - **Compact / Intro Tier:** `11 x 7` or `12 x 7`
    - **Standard Campaign Tier:** `13 x 8` or `15 x 9`
    - **Large Synthesis Ceiling:** `16 x 9` or `17 x 10` *(hard maximum so touch targets never become cramped)*
- Gameplay is strictly turn-based and deterministic: there are no real-time clocks, projectile travel speeds, moving patrol enemies, or time-recording clones.
- **Win Condition:** The level is solved immediately when the player stands on the **Exit** tile after board evaluation settles.

### 1.2 Player Inventory & Movement
- **4-Way Cardinal Walking:** The player moves one tile at a time North (`(0, -1)`), South (`(0, +1)`), East (`(+1, 0)`), or West (`(-1, 0)`). Diagonal movement across corners is disallowed. (On touchscreen UI, tapping any reachable tile walks the shortest valid cardinal A* path step-by-step.)
- **Single-Slot Inventory:** The player holds **at most one** carryable item (`Crate`, `Connector`, `ColorConverter`, or `Jammer`) at a time, or is empty-handed (`None`).
- **Adjacent Tile Interaction (`PICK_UP` / `PLACE`):**
  - Carryable items can be placed onto **any unoccupied `Floor` or `Pressure Plate` tile**—even if that target tile is currently crossed by an active laser beam or watched by a `Stationary Turret` (provided the tile the player stands on is safe).
  - **Disallowed Placement Tiles:** Items **cannot** be placed onto:
    - `Item Barrier` tiles (prevents smuggling items across multi-tile barriers by setting them inside the field from one side and picking them up from the other),
    - `Gate` doorway tiles (prevents undefined states when a gate loses power and closes onto a placed item),
    - `Exit`, `Wall`, `Window`, or static fixture housings (`Emitter`, `Receiver`, `Turret`), or any tile already occupied by another item.
  - To pick up an item or place a held item onto an unoccupied `Floor` or `Pressure Plate` tile, the player stands on any **cardinally adjacent (`N/S/E/W`) walkable tile** and interacts with that target tile.
  - Because **occupied** `Floor` and `Pressure Plate` tiles contain a physical object, occupied tiles are **not walkable** (`walkable = false`). **Unoccupied** `Floor` and `Pressure Plate` tiles **are walkable** (`walkable = true`), allowing the player to stand directly on empty Pressure Plates to weigh them down with their body.

### 1.3 Link Configuration & Retention UX
- **Connectors** and **Color Converters** maintain an unordered set of target node IDs (`Set<NodeId>`), where each valid target is an `Emitter`, `Receiver`, or another placed `Connector` / `ColorConverter` that has **Static Architectural Sightline** (Section 3.3) from the placement tile. There is no artificial cap on the number of simultaneous links.
- **Jammers** maintain at most one selected target ID (`TargetId?`), where valid targets are any `Gate`, `Turret`, `Emitter`, `Connector`, or `ColorConverter`.
- **Keep Links by Default:**
  - Picking up a `Connector`, `ColorConverter`, or `Jammer` **retains its previously selected target(s)** in memory by default.
  - While holding the tool, the UI provides:
    1. **Tap-to-Toggle Target:** Tapping any valid target node/device adds or removes it from the held tool's target list.
    2. **One-Tap "Clear Links" Button:** Immediately clears all retained links on the held tool.
    3. **Live Dotted Drag/Hover Preview:** Sliding or hovering across candidate `Floor` and `Pressure Plate` tiles dynamically projects dotted preview rays from the hovered tile—showing which retained/selected links clear wall corners and windows, where beams will cross, and which Gates will actuate before committing placement.
  - If a retained link lacks Static Architectural Sightline (blocked by a permanent solid `Wall`) from the newly chosen placement tile, that specific invalid link is automatically dropped upon placement (or remains inactive). Links aimed across *dynamic* obstacles (`Closed Gate`, `Crate`, `Player Body`, or `Crossing Beam`) **are allowed and retained**, so pre-aimed beams automatically shoot through as soon as the obstacle clears.

---

## 2. Board Elements Catalog

### 2.1 Static Tiles & Wired Fixtures

| Element | Grid Footprint | Properties & Rules |
| :--- | :--- | :--- |
| **Floor** | `1x1` open | Walkable and **accepts placement of any carryable item** when unoccupied; impassable when occupied by a placed item. Transparent to all rays when unoccupied. |
| **Wall** | `1x1` solid square | Permanently blocks walking, item placement, Static Architectural Sightline, lasers, jammers, and turret rays. |
| **Exit** | `1x1` open | Walkable; reaching this tile completes the puzzle. Items cannot be placed here. Transparent to all rays. |
| **Window** | `1x1` barrier | Blocks player movement (empty-handed or carrying) and item placement. Completely transparent to lasers, jammer signals, and turret sightlines. |
| **Item Barrier** | `1x1` field | **Empty-handed player walks freely through**; **player carrying any item is blocked**, and **items cannot be placed here**. Completely transparent to lasers, jammer signals, and turret sightlines. |
| **Pressure Plate** | `1x1` floor switch | Walkable and **accepts placement of any carryable item** when unoccupied; impassable when occupied. Bound to an output `channelId`. Emits `true` whenever weighted by **(a) the player's body**, **(b) a placed Crate**, or **(c) any placed tool** (tools remain 100% active while weighing down a plate). |
| **Emitter** | `1x1` housing (`r = 0.28`) | Impassable static laser source (`color`: `Red` or `Blue`, `hop = 0`). Connectors/Converters can link to it; a level may also specify `fixedTargets` (e.g., pre-linked to a Receiver across a room from turn 0). Disabled while jammed. |
| **Receiver** | `1x1` housing (`r = 0.28`) | Impassable color-keyed sensor (`color`: `Red` or `Blue`) bound to an output `channelId`. Emits `true` iff at least one live beam of its matching color reaches its center without being faulted. Cannot be jammed directly. |
| **Standard Gate** | `1x1` doorway | Bound to a boolean input logic expression (default single channel `c`). **Closed** when input is `false`; **Open** when input is `true` or when **Jammed**. Items cannot be placed in Gate doorways. Closed Gates block walking, lasers, turret rays, and jammer rays to objects behind them. |
| **Inverted Gate** | `1x1` doorway | Normally-open gate: **Open** when input channel is `false` or when **Jammed**; **Closed** when input channel is `true` (and unjammed). Items cannot be placed in Gate doorways. |
| **Dual-Color Gate** | `1x1` doorway | Bound to one Red input channel `c_red` and one Blue input channel `c_blue`. **Open** iff `(c_red && c_blue)` is `true`, or when **Jammed**; otherwise **Closed**. Items cannot be placed in Gate doorways. |
| **Stationary Turret** | `1x1` housing (`r = 0.28`) | Impassable fixture facing a cardinal direction (`N`, `S`, `E`, or `W`). When unjammed, projects a guarded **Watch Line** along its facing cardinal cells until hitting the first `Wall`, `Closed/Faulted Gate`, or `Crate` (passes through `Window` and `ItemBarrier`). The player is forbidden from stepping onto any currently watched cell (but may place a Crate/tool onto an adjacent watched `Floor`/`Pressure Plate` cell from a safe adjacent tile). |

### 2.2 Carryable Tools

| Tool | Obstacle Profile When Placed | Functional Behavior |
| :--- | :--- | :--- |
| **Crate** | Solid blocker (`r = 0.38`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Weighs down Pressure Plates. Blocks lasers, jammer rays, and orthogonal turret watch lines. Cannot be jammed; cannot have tools stacked on top of it. |
| **Connector** | Tall crystal pylon (`r = 0.28`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Relays its winning incoming laser color (`Red` or `Blue`) at `h_min + 1` hops along all its configured links. Blocks unrelated third-party lasers passing within `0.28` of its center; does **not** block jammer signals or turret watch lines. Disabled while jammed. |
| **Color Converter** | Tall crystal pylon (`r = 0.28`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Resolves winning incoming laser color by fewest hops exactly like a Connector, then emits the **opposite** color (`Red -> Blue`, `Blue -> Red`) at `h_min + 1` hops along its links. Blocks unrelated third-party lasers (`r = 0.28`); does **not** block jammers or turrets. Disabled while jammed. |
| **Jammer** | Low-profile tripod (`r = 0.0`) | Placed on any unoccupied `Floor` or `Pressure Plate`. Aims a wireless jamming signal at one configured target (`Gate`, `Turret`, `Emitter`, `Connector`, or `ColorConverter`). Disables that target while at least one unobstructed straight ray reaches any visible point of the target (Section 3.4). **Does not block laser beams**, other jammers, or turret watch lines. Cannot itself be targeted by another Jammer. |

*(Design Note on Turret Occlusion: Only **Walls**, **Closed/Faulted Gates**, and **Crates** occlude a Turret's watch line. Thin crystal Connectors/Converters and low-profile Jammers do not shield the player from Turret fire, ensuring Crates retain a clear, unique physical-shield role in World 3+.)*

---

## 3. Exact 2D Coordinate & Raycast Geometry

### 3.1 Grid Space & Hitboxes
- Cell `(x, y)` spans `[x, x + 1] x [y, y + 1]` with center `(x + 0.5, y + 0.5)`.
- **Full-Square Obstacles (`Wall`, `Closed Gate`, `Faulted Gate`):** Closed axis-aligned square `[x, x + 1] x [y, y + 1]`.
  - **Diagonal Corner Pinch Rule:** If two active Full-Square Obstacles share a corner vertex—e.g., `(x, y)` and `(x + 1, y + 1)`—any ray passing through the exact vertex `(x + 1, y + 1)` touches both squares and is **blocked** (zero-width diagonal gaps never transmit beams or jammer signals).
- **Circular Center Obstacles:** Centered at `(x + 0.5, y + 0.5)`:
  - `Crate`: radius `r_crate = 0.38`
  - `Emitter`, `Receiver`, `Turret` housing, placed `Connector`, placed `ColorConverter`: radius `r_pylon = 0.28`
  - `Player Body`: radius `r_player = 0.30`
  - Placed `Jammer`: radius `0.0` (non-occluding)

### 3.2 Dynamic Link Normalization
- When a `Connector` or `ColorConverter` `A` is placed on tile `T_A` and linked to another placed `Connector` or `ColorConverter` `B` on tile `T_B`, the link `{A, B}` is **undirected/symmetric**: linking `A` to `B` establishes the shared optical link between `A` and `B`. If `B` is picked up and moved to another tile `T_B'`, the link `{A, B}` moves with `B` unless cleared or permanently wall-blocked.

### 3.3 Static Architectural Sightline (Link Validity)
- Node `A` at center `P_A` and Node `B` at center `P_B` (`A != B`) have **Static Architectural Sightline** iff the open segment `P_A -> P_B` (parameter `t in (0, 1)`):
  1. Does not intersect the interior or pinched corner of any `Wall` square, and
  2. Does not intersect the `r_pylon = 0.28` circle of any *third* permanent static housing (`Emitter`, `Receiver`, or `Turret` other than `A` and `B`).
- `Windows`, `Item Barriers`, `Gates` (open or closed), and dynamic items (`Crates`, placed tools, `Player Body`) do **not** break Static Architectural Sightline.

### 3.4 Jammer "Any-Visible-Point" Analytical Raycast
A placed `Jammer` at center `J = (x_J + 0.5, y_J + 0.5)` successfully jams its configured target `T` iff there exists at least one straight ray from `J` to `T`'s target geometry unobstructed by **Jammer Blockers**:
- **Jammer Blockers:** `Wall` squares, `Closed/Faulted Gate` squares (*other than `T` itself*), placed `Crates` (`r = 0.38`), and unrelated permanent housings (`Emitter`, `Receiver`, `Turret` other than `T`, `r = 0.28`).
- **Non-Blockers for Jammers:** `Window`, `ItemBarrier`, `Open Gate`, `Player Body`, active `Laser Beams`, and placed `Connectors` / `ColorConverters` / `Jammers`.
- **Target Geometry & Exact 1D Shadow-Interval Test:**
  - **If `T` is a Gate at `(x_G, y_G)`:**
    - `Horizontal` doorway Gate: segment from `(x_G + 0.05, y_G + 0.50)` to `(x_G + 0.95, y_G + 0.50)`.
    - `Vertical` doorway Gate: segment from `(x_G + 0.50, y_G + 0.05)` to `(x_G + 0.50, y_G + 0.95)`.
    - *(The `0.05` inset keeps the endpoints strictly clear of adjacent doorframe `Wall` squares.)*
  - **If `T` is a Turret, Emitter, Connector, or ColorConverter at `(x_T, y_T)`:**
    - Target chord perpendicular to `(T_center - J)` of half-width `r = 0.24` through `(x_T + 0.5, y_T + 0.5)`.
  - Parameterize the target span as `G(u) = (1 - u)*G_0 + u*G_1` for `u in [0, 1]`. Every Jammer Blocker between `J` and the line segment `G_0..G_1` projects an occluded interval `[u_lo, u_hi]` onto `[0, 1]`. Subtracting the union of all blocker intervals from `[0, 1]` yields a finite list of visible sub-intervals.
  - **Criterion:** `T` is **Jammed** iff at least one visible sub-interval `[u_a, u_b]` has width `u_b - u_a > 1e-6`. (For rendering, the Jammer's indicator line connects `J` to `G((u_a + u_b) / 2)` of the widest visible sub-interval.)

---

## 4. Laser Network & Stateful Micro-Tick Evaluation Pipeline

Because crossing beams can cut each other (forming **bistable laser latches**) and beams passing through Gates can control those same Gates, board evaluation uses a deterministic **Stateful Micro-Tick Pipeline** starting from the previous turn's settled state `State_{prev}` (or an all-dark initial state at level load, settled via an initial evaluation pass).

### 4.1 Per-Micro-Tick State Tuple
Each micro-tick `k = 0, 1, 2, ...` operates on a discrete state snapshot `M_k`:
- `nodeOut`: For each laser-emitting node (`Emitter`, placed `Connector`, placed `ColorConverter`), either `Off` or `Active(color, hopCount)`.
- `gateOpen`: For each `Gate`, boolean `isOpen` (`true` = Open, `false` = Closed).

At the start of a move evaluation (`k = 0`), `M_0` is initialized from the previous settled board state (`placed/newly moved tools start Off; untouched active nodes and gates retain their previous settled state`).

### 4.2 Single Micro-Tick Transition `M_{k+1} = Step(M_k)`

Given current board positions (including `playerPos` and placed items) and `M_k`:

#### Step A — Pressure Plates
- Each `PressurePlate` `P` evaluates `plateActive[P] = (P.hasPlacedItem || playerPos == P.pos)`.

#### Step B — Jammer Resolution
- Using `M_k.gateOpen` to determine which Gates are currently Closed (`!isOpen`), run the Analytical Jammer Raycast (Section 3.4) for every placed `Jammer`.
- Note: If Jammer `J_1` targets Gate `G_1`, `G_1` never blocks `J_1` from hitting `G_1`. If Jammer `J_2` aims *through* `G_1` at target `T_2`, `G_1` blocks `J_2` in tick `k` iff `M_k.gateOpen[G_1] == false` (once `G_1` opens in `M_{k+1}`, `J_2` sees through `G_1` on tick `k + 1`).
- Output: `isJammed[entity]` boolean set.

#### Step C — Candidate Laser Ray Emission & Physical Clipping
- Every unjammed `Emitter` has active output `Active(emitter.color, hop = 0)`. Any jammed `Emitter`, `Connector`, or `ColorConverter` has effective output `Off` for this tick.
- Other unjammed placed `Connectors` / `ColorConverters` emit using their `M_k.nodeOut` state (`Off` or `Active(color, hop)`).
- For every active optical link `{A, B}` with Static Architectural Sightline:
  1. **One side active (`A` active, `B` off — or `B` is a `Receiver`):** Emit one candidate directed ray `A -> B` with `(A.color, A.hop)`.
  2. **Both `A` and `B` active with the SAME color:**
     - If `A.hop < B.hop`: emit `A -> B` with `(A.color, A.hop)`.
     - If `B.hop < A.hop`: emit `B -> A` with `(B.color, B.hop)`.
     - If `A.hop == B.hop`: emit paired same-link rays `A -> B` and `B -> A` at `A.hop` (paired same-color rays on the same link `{A, B}` do not collide with each other; this both preserves seamless backup rerouting at `hop + 1` if one node loses its direct feed and still decays `+1` hop per tick to `Off` if both lose their Emitter root).
  3. **Both `A` and `B` active with OPPOSITE colors (`A` Red, `B` Blue):**
     - **Asymmetric Pressure (`A.hop < B.hop`):** `A`'s stronger beam overpowers the link and emits `A -> B` across the full segment (so if unblocked, `A`'s color arrives at `B` with `A.hop`). Symmetrically if `B.hop < A.hop`, emit `B -> A`.
     - **Equal Pressure (`A.hop == B.hop`):** Emit two head-on half-rays `A -> Mid(A, B)` and `B -> Mid(A, B)` that terminate at the exact geometric midpoint `0.5 * (P_A + P_B)`. Neither reaches the opposite node.
- **Physical Obstacle Clipping:** Clip each candidate ray `P_start -> P_end` to the earliest parametric hit `t_phys in (0, 1]` against **Laser Physical Blockers**:
  - `Wall` squares and currently Closed Gate squares (`!M_k.gateOpen[G]`)
  - Placed `Crates` (`r = 0.38`)
  - Unrelated `Emitter`, `Receiver`, `Turret`, placed `Connector`, and placed `ColorConverter` pylons (`r = 0.28`, excluding the ray's own start/end nodes)
  - `Player Body` (`r = 0.30`)

#### Step D — Universal Beam-vs-Beam Crossing Resolution
- **Rule:** **Any** two non-collinear candidate laser rays that intersect in open space (excluding shared source/target endpoint nodes!) block and stop each other at their exact intersection point—**regardless of whether they are opposite colors (`Red x Blue`) or the same color (`Red x Red`, `Blue x Blue`)**.
- **Upstream Persistence & Cascade Resolution:**
  - Each cut ray continues to exist physically from its origin up to its cut point `t_cut`, and does **not** exist beyond `t_cut`.
  - Within tick `k`, pairwise ray intersections `(i, j)` at ray distances `(d_i, d_j)` from their origins are resolved in increasing wavefront order of `T_{ij} = max(d_i, d_j)` (with secondary tie-break `min(d_i, d_j)`):
    - When event `(i, j)` is popped, if `currentLen[i] >= d_i - 1e-9` and `currentLen[j] >= d_j - 1e-9` (meaning neither ray was already severed upstream!), both truncate: `currentLen[i] = min(currentLen[i], d_i)` and `currentLen[j] = min(currentLen[j], d_j)`.
    - *(Equidistant multi-way ties at identical `T` truncate all participating rays symmetrically before advancing to strictly larger `T`.)*
  - A directed ray `A -> B` successfully **delivers** its `(color, hop)` signal to endpoint `B` iff `currentLen[A -> B] >= ||P_B - P_A|| - 1e-7` (i.e. it was neither clipped by a physical obstacle nor cut by another beam, nor halted at a midpoint tie).

#### Step E — Next Hop-Count & Color Evaluation (`M_{k+1}.nodeOut`)
- **Emitters:** `Active(emitter.color, 0)` if unjammed, else `Off`.
- **Placed Connectors & Color Converters:**
  - If jammed: `Off`.
  - Otherwise, examine all signals `(color, hop_source)` **delivered** to node `N` in Step D:
    - Let `h_red = min { hop_source | delivered Red signals }` (`infinity` if none).
    - Let `h_blue = min { hop_source | delivered Blue signals }` (`infinity` if none).
    - If `h_red == infinity` and `h_blue == infinity`: `Off` (unpowered; note that disconnected loops decay by `+1` hop per tick until exceeding `maxPossibleHops = numLaserNodes`, immediately dropping to `Off`!).
    - *(Bound Guard: Any hop count `> numLaserNodes` is treated as `infinity` / `Off`, guaranteeing unrooted feedback loops extinguish cleanly in at most `numLaserNodes` ticks.)*
    - If `h_red < h_blue`: winning input is `(Red, h_red)`.
    - If `h_blue < h_red`: winning input is `(Blue, h_blue)`.
    - If `h_red == h_blue` (finite equal hop tie!): **Neutralized (White Crystal)** -> `Off` (outputs no beam).
    - Output for `Connector`: `Active(winningColor, h_win + 1)`.
    - Output for `ColorConverter`: `Active(invert(winningColor), h_win + 1)`.
- **Receivers:** `receiverActive[R] = true` iff at least one signal of `R.color` was delivered to `R` in Step D.

#### Step F — Channel & Gate Evaluation (`M_{k+1}.gateOpen`)
- Each logic channel `c` is `true` iff **any** `PressurePlate` or `Receiver` bound to `c` is active (`OR`-bus per channel ID).
- For each `Gate` `G`:
  - If `isJammed[G] == true`: `M_{k+1}.gateOpen[G] = true` (**Jammer always forces any Gate Open**).
  - Else:
    - `Standard Gate(c)`: `isOpen = channelActive[c]`
    - `Inverted Gate(c)`: `isOpen = !channelActive[c]`
    - `Dual-Color Gate(c_red, c_blue)`: `isOpen = channelActive[c_red] && channelActive[c_blue]`

### 4.3 Fixed-Point Convergence & Faulted Oscillation Rule
Iterate `M_{k+1} = Step(M_k)` until `M_m == M_n` for some earlier snapshot `n < m` (guaranteed finite; typically `1` to `6` micro-ticks, capped at `K_max = 64`):
1. **Exact Fixed Point (`n == m - 1`, i.e., `M_{k+1} == M_k`):**
   - The board has settled cleanly into a stable equilibrium (`faultedGates = empty`, `faultedReceivers = empty`).
2. **Periodic Cycle (`n < m - 1`, e.g., an Inverted Gate cutting its own Receiver beam):**
   - Collect all states in the repeating cycle `C = {M_n, M_{n+1}, ..., M_{m-1}}`.
   - Any `Receiver` whose active state varies across `C` is marked **`FAULTED`** (visually flickering; outputs `false`).
   - Any `Gate` whose `isOpen` state varies across `C` is marked **`FAULTED`** (visually crackling/flickering barrier; treated as **Closed / Impassable** for player movement, lasers, turret lines, and jammer rays behind it).
   - Re-run fixed-point convergence once with `FAULTED` Gates locked closed and `FAULTED` Receivers locked `false` so downstream non-oscillating branches settle cleanly against the fault boundary.

### 4.4 Step G — Turret Watch Projection (Post-Convergence)
- For each unjammed `Stationary Turret` at `(x_T, y_T)` with cardinal direction `(dx, dy)`:
  - Step `s = 1, 2, ...` to cell `(x_T + s*dx, y_T + s*dy)`:
    - Stop immediately upon hitting board edge, `Wall`, `Closed/Faulted Gate`, `Crate`, or another static housing (`Emitter`/`Receiver`/`Turret`).
    - Mark cell as `turretWatched = true` (passes straight through `Floor`, `Window`, `ItemBarrier`, `Open Gate`, `PressurePlate`, and placed `Connector`/`Converter`/`Jammer`).
- **Turret Movement Constraint:** The player cannot enter any cell with `turretWatched == true`. *(What if a player move on an adjacent tile unblocks a Turret whose watch line now covers the player's current tile? Such a move is **disallowed / self-check**, with a clear red turret-sightline warning preview before committing!)*

---

## 5. Complete Mechanic Interaction Matrix

### 5.1 Spatial, Traversal & Ray Matrix

| Board Element / State | Walk (Empty-Handed) | Walk (Carrying Item) | Place Item Here? | Static Link Aim Across? | Red / Blue Laser Ray | Jammer Signal Across? | Targetable by Jammer? (Effect) | Turret Watch Ray |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Floor (Empty)** | Yes | Yes | **Yes** | Yes | Passes | Passes | No | Passes (Marks Watched) |
| **Wall** | Blocked | Blocked | No | **Blocked** | **Blocked** | **Blocked** | No | **Blocked** |
| **Exit** | Yes (Wins) | Yes (Wins) | No | Yes | Passes | Passes | No | Passes (Marks Watched) |
| **Window** | **Blocked** | **Blocked** | No | Yes | Passes | Passes | No | Passes (Marks Watched) |
| **Item Barrier** | **Yes** | **Blocked** | **No** | Yes | Passes | Passes | No | Passes (Marks Watched) |
| **Pressure Plate (Empty)** | Yes *(Activates)* | Yes *(Activates)* | **Yes** | Yes | Passes | Passes | No | Passes (Marks Watched) |
| **Standard Gate (Closed)** | Blocked | Blocked | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** | **Blocked** |
| **Standard Gate (Open)** | Yes | Yes | **No** | Yes | Passes | Passes | **Yes -> Holds Open** | Passes (Marks Watched) |
| **Inverted Gate (Open)** | Yes | Yes | **No** | Yes | Passes | Passes | **Yes -> Locks Open** | Passes (Marks Watched) |
| **Inverted Gate (Closed)** | Blocked | Blocked | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** | **Blocked** |
| **Dual-Color Gate (Closed)** | Blocked | Blocked | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** | **Blocked** |
| **Dual-Color Gate (Open)** | Yes | Yes | **No** | Yes | Passes | Passes | **Yes -> Holds Open** | Passes (Marks Watched) |
| **Faulted Gate (Flickering)** | **Blocked** | **Blocked** | No | Yes | **Blocked** | **Blocked** *(behind)* | **Yes -> Forces Open** | **Blocked** |
| **Emitter (Active / Jammed)** | Blocked | Blocked | No | Blocked *(if 3rd party)* | **Blocked** (`r=0.28`) | **Blocked** (`r=0.28`) | **Yes -> Disables Output** | **Blocked** |
| **Receiver (Red / Blue)** | Blocked | Blocked | No | Blocked *(if 3rd party)* | **Blocked** (`r=0.28`)* | **Blocked** (`r=0.28`) | No | **Blocked** |
| **Turret (Active / Jammed)** | Blocked | Blocked | No | Blocked *(if 3rd party)* | **Blocked** (`r=0.28`) | **Blocked** (`r=0.28`) | **Yes -> Disables Watch** | **Blocked** |
| **Active Turret Watch Tile** | **Forbidden** | **Forbidden** | **Yes** *(if Floor/Plate, from safe adj.)* | Yes | Passes | Passes | No | — |
| **Placed Crate** | Blocked | Blocked | No | Yes | **Blocked** (`r=0.38`) | **Blocked** (`r=0.38`) | No | **Blocked** *(Shields!)* |
| **Placed Connector** | Blocked | Blocked | No | Yes | **Blocked** (`r=0.28`)* | Passes | **Yes -> Disables Output** | Passes *(No Shield)* |
| **Placed Color Converter** | Blocked | Blocked | No | Yes | **Blocked** (`r=0.28`)* | Passes | **Yes -> Disables Output** | Passes *(No Shield)* |
| **Placed Jammer** | Blocked | Blocked | No | Yes | **Passes** (`r=0.0`) | Passes | No | Passes *(No Shield)* |
| **Active Laser Beam** | Yes *(Blocks Beam!)* | Yes *(Blocks Beam!)* | — | Yes | **Stops Both at Cross!** | Passes | No | Passes |
| **Player Body** | — | — | — | Yes | **Blocked** (`r=0.30`) | **Passes** | No | *(Cannot stand in watch)* |

*\*Note: A laser node (`Emitter`, `Receiver`, `Connector`, `ColorConverter`) never blocks rays for which it is the source or target endpoint—it only blocks unrelated third-party rays passing within `r = 0.28` of its tile center.*

### 5.2 Compound Edge Cases & Worked Resolutions

1. **Same-Color Crossing (`Red x Red` or `Blue x Blue`):** Both beams mutually stop at their exact intersection point `X`. Each beam remains live from its origin up to `X`.
2. **Opposite-Color Crossing (`Red x Blue`):** Identical spatial collision—both stop at `X`, remaining live upstream of `X`.
3. **3-Beam Blocking Cascade:** Suppose `Ray 1` crosses `Ray 2` at distance `1.2` along `Ray 2` (`d_1 = 2.0`), and `Ray 2` would cross `Ray 3` at distance `5.5` along `Ray 2`. Wavefront event `T_{12} = 2.0` truncates `Ray 2` to length `1.2`, so `Ray 2` never reaches `5.5`, allowing `Ray 3` to pass cleanly to its receiver.
4. **Head-On Opposite-Color Direct Link (`A <-> B`):**
   - If `A` (`Red, hop 1`) and `B` (`Blue, hop 1`) link directly to each other with equal hop counts, Red and Blue meet and cancel at the **exact midpoint** of segment `AB`.
   - If `A` (`Red, hop 1`) and `B` (`Blue, hop 2`) link directly to each other, `A`'s lower hop count (`1 < 2`) pushes Red all the way across `AB` into `B`.
5. **Multi-Color Connector Tie (`h_red == h_blue`):** If `Connector C` simultaneously receives delivered Red at `hop 1` and delivered Blue at `hop 1`, `C` becomes **Neutralized** (glowing white/neutral crystal) and emits **zero** beams. If one input path is lengthened via an extra Connector (`h_blue = 2`), Red (`1 < 2`) wins and `C` emits Red (`hop 2`).
6. **Color Converter Self-Feedback Stability:** Suppose `Emitter_Red (hop 0) -> Connector A -> ColorConverter B`, where `A` and `B` are linked (`{A, B}`).
   - `A` receives `Red (hop 0)` from `Emitter_Red` -> `A` outputs `Red (hop 1)`.
   - `B` receives `Red (hop 1)` from `A` -> `B` inverts and outputs `Blue (hop 2)`.
   - Back on link `{A, B}`, `A` (`hop 1`) beats `B` (`hop 2`), so `B`'s Blue never even reaches `A` (and even if compared, `Emitter_Red` at `hop 0` beats `hop 2`). Result: rock-solid equilibrium (`A = Red@1`, `B = Blue@2`), zero oscillation.
7. **Disconnected Loop Extinction:** Suppose `Emitter -> C1 <-> C2`, then the player jams `Emitter`. Over ticks `1..3`, `C1` and `C2`'s hop counts increment (`1 -> 2 -> 3 > numLaserNodes`) and immediately drop to `Off`. Unpowered loops never sustain themselves.
8. **Tool Placed on Pressure Plate:**
   - A `Jammer` placed on `PressurePlate P` sets `plateActive[P] = true`, jams its visible target `T`, and lets third-party lasers shoot unobstructed right across `P`.
   - A `Connector` or `ColorConverter` placed on `PressurePlate P` sets `plateActive[P] = true`, relays/converts lasers, and blocks unrelated third-party lasers passing within `0.28` of `P`'s center.
9. **Player Standing on Gate Tile When Gate Closes ("Self-Crush / Self-Trap Prevention"):**
   - Can a player stand *inside* an open `Gate` tile `(x_G, y_G)` in a way that closes `G` onto themselves (e.g., stepping onto `(x_G, y_G)` body-blocks a beam passing through `G`, causing Standard Gate `G` to lose power and try to close while the player stands inside the doorway)?
   - **Exact Rule:** A `Gate` tile cannot close while the player occupies `(x_G, y_G)`—**any single step onto `(x_G, y_G)` that would evaluate `gateOpen[G] == false` (or `FAULTED`) while `playerPos == (x_G, y_G)` is an illegal/blocked step** (the gate slams in your face before you can enter, just as stepping into a Turret watch tile is blocked!). Conversely, if stepping onto `(x_G, y_G)` *keeps or makes* `gateOpen[G] == true` (e.g., stepping into an **Inverted Gate** doorway where your body blocks the laser that was trying to close it!), the step is **valid** and you can step cleanly through to the other side!
10. **Bistable Cross-Cutting Latch + Body-Block Walkthrough:**
    ```text
    # # # # # # # # #
    # E_R . . . R_1 #    Circuit 1: E_R -> C_1 -> R_1 (horizontal/diagonal)
    #  |  \   /     #    Circuit 2: E_B -> C_2 -> R_2 (opens Exit Gate G_exit)
    #  v    X       #
    # C_1 . . \ . . #    Geometry:
    #     .     R_2 #      - C_1 -> R_1 cuts E_B -> C_2
    # E_B -> C_2    #      - C_2 -> R_2 cuts E_R -> C_1
    # . . . G_exit E#
    # # # # # # # # #
    ```
    - **Phase A:** Player places `C_1` (`E_R -> C_1 -> R_1` turns ON, cutting `E_B -> C_2`), then places `C_2` (`C_2` stays OFF because its input from `E_B` is cut).
    - **Phase B (`BODY_BLOCK`):** Player walks onto the tile between `E_R` and `C_1`. Player's body (`r = 0.30`) blocks `E_R -> C_1` -> `C_1` turns OFF -> `E_B -> C_2` clears -> `C_2` turns ON -> `C_2 -> R_2` fires (opening `G_exit` **and** cutting `E_R -> C_1`!).
    - **Phase C (`REACH_EXIT`):** Player steps off the `E_R -> C_1` line and walks through `G_exit` to `Exit`. Because `C_2 -> R_2` is already active in `M_0`, `E_R -> C_1` stays cut!

---

## 6. Beam-Aware Macro-Action Solver Architecture

To make Phase 2's BFS solver **100% sound** (identical solvability to tile-by-tile search, including body-blocks, plate-stands, and unavoidable hallway laser tripwires) while remaining orders of magnitude faster than micro-step search:

### 6.1 Walkable Perturbation Zones
Given a settled board configuration (before moving the player within the current item-placement layout):
1. Reference the **baseline no-player-interference laser state** (or partition walkable cells by their local perturbation signature):
   - A cell `c` is **walkable** iff `c` is unoccupied `Floor`, `Exit`, unoccupied `PressurePlate`, `Open Gate`, or (`ItemBarrier` when `heldTool == None`), **and** `!turretWatched[c]`.
   - Define each walkable cell's **Perturbation Signature**:
     - `sig(c) = (isPressurePlate(c) ? c : null, candidateLaserLinksIntersectedByPlayerCircle(c))`
     - *(Using the set of currently active or potentially live candidate optical segments passing within `r_player = 0.30` of `c`'s center guarantees that neither stepping **into** an active beam nor stepping **out of** a currently body-blocked beam ever hides inside a single zone!)*
2. Partition all walkable cells into connected 4-way components sharing identical `sig(c)`:
   - **Safe Zones (`sig == (null, empty)`):** Free movement anywhere inside a Safe Zone cannot change any Pressure Plate, Laser Beam, Gate, or Turret. Usually 1–3 large zones cover ~85–95% of the room!
   - **Perturbation Zones (`sig != (null, empty)`):** Individual Pressure Plates or small 1–3 tile beam-crossing strips.

### 6.2 Canonical BFS State Key
Each node in the Macro-Action BFS `visited` set is keyed by:
1. `playerZoneId` (represented canonically by the lexicographically smallest cell `(x_min, y_min)` in the player's current Perturbation Zone)
2. `heldToolKind` (`None | Crate | Connector | ColorConverter | Jammer`) — *held links are omitted from the solver key because `PLACE` branches over all semantically distinct target configs*
3. `placedItems` (sorted compact tuple array over the `2..6` placed items on the board: `(cellIndex, ItemKind, targetOrLinkMask)`—avoiding per-floor-tile sparse overhead)
4. `settledCircuitSignature` (`nodeOut` colors/hops + `gateOpen` bitmask + `faulted` bitmask, distinguishing bistable latch states!)

### 6.3 Macro-Action Transitions & Free-Floor Equivalence Pruning
From a settled state `S` with the player in zone `Z`:
1. **`REACH_EXIT`:** Immediate win if `Exit in Z` (and stepping onto `Exit` settles cleanly with `!turretWatched[Exit]`).
2. **`ENTER_ZONE(Z_adj)`:** Move across a 4-way boundary between `Z` and an adjacent zone `Z_adj` (e.g. `SafeZone -> BeamZone` for `BODY_BLOCK`, `SafeZone -> PlateZone` for `STAND_ON_PLATE`, or `BeamZone -> SafeZone` after flipping a latch). Re-evaluates board equilibrium at `Z_adj`; rejected if `Z_adj` becomes self-trapped (closed gate on player or turret-watched on player).
3. **`PICK_UP(tile, standSide)`:** Available when `heldToolKind == None` and `tile` (occupied `Floor` or `PressurePlate`) has at least one cardinally adjacent cell `c in Adj(tile) ∩ Z` (`<= 4` candidate stand cells). For each such `c`, evaluate post-pickup equilibrium with `playerPos = c` (rejecting `c` if picking up the item exposes `c` to an active Turret watch line), map `c` to its post-pickup zone `Z'_post(c)`, and emit one transition per distinct resulting canonical state. *(Testing each cardinal side `c` preserves puzzles where picking up a weight from a Pressure Plate closes a Gate and separates the room depending on which side of the plate you stood on!)*
4. **`PLACE(tile, standSide, semanticConfig)`:** Available when `heldToolKind != None` and `tile` (unoccupied `Floor` or `PressurePlate`) has at least one cardinally adjacent cell `c in Adj(tile) ∩ Z` (`c != tile`).
   - **Placement Equivalence Pruning (Keeping Free-Floor BFS Fast):** Because most empty floor tiles in a chamber behave identically for a given tool drop, the solver prunes dominated/duplicate floor candidates within each zone `Z` (restricted to non-cut-vertex tiles so corridor connectivity is never altered):
     - **Inactive "Parked" Drop (`Jammer(null)`, unlinked `Connector`/`Converter`, or inactive `Crate`):** Collapse all non-plate, non-ray-intersecting, non-choke `Floor` tiles reachable from `Z` into **1 canonical parking tile** per zone.
     - **`Jammer(target)`:** Collapse all non-plate, non-choke `Floor` tiles adjacent to `Z` that successfully jam `target` into **1 canonical floor tile per target** (since Jammers have `r = 0.0` and never block beams!).
     - **`Crate`:** Branch only on `PressurePlate` tiles, `Turret` watch tiles (preferring closest reachable occlusion cell per turret ray), tiles intersecting active/configured laser or jammer segments, plus **1 canonical parking tile**.
     - **`Connector` / `ColorConverter`:** Group candidate tiles by their `(isPressurePlate, architecturalSightlineMask, settledCircuitSignature)` tuple—and prune target link subsets that produce identical settled equilibria. *(In Phase 2 tests, equivalence-pruned BFS will be cross-checked against unpruned BFS on small validation boards to verify 100% optimality invariance.)*

### 6.4 Macro-Step Counting Convention (For Level Specs & HUD)
To ensure `min_macro_steps` / `max_macro_steps` in Phase 3 match human intuition (counting **meaningful puzzle actions** rather than counting a passive hallway walk as multiple steps unless it actively changes board state):
- Every `PICK_UP` costs **`1` macro step**.
- Every `PLACE` costs **`1` macro step**.
- An `ENTER_ZONE` transition costs **`1` macro step** **iff** entering `Z_adj` actively changes the settled circuit signature (`nodeOut` or `gateOpen` changes—e.g. a genuine `BODY_BLOCK` or `STAND_ON_PLATE` actuation), and **`0` macro steps** (pure traversal edge in 0-1 BFS!) if board circuit state is unchanged.
- Reaching `Exit` (`REACH_EXIT`) completes the trace (`+1` terminal goal step).

*(Using **0-1 Deque BFS** gives exact minimum meaningful puzzle actions `L*` in linear `O(V + E)` graph time!)*
