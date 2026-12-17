# Red Blue Jam — Master Project Plan

**Red Blue Jam** is a minimalist 2D bird's-eye, grid-snapped, turn-based logic puzzle game for mobile (**iOS** and **Android**). Players route red and blue laser beams, deploy signal jammers, and navigate sightline, item-barrier, and weight constraints across compact landscape rooms rendered in a dark-background, hand-drawn "wobbly" pixel aesthetic (3-frame boiling sprites paired with crisp geometric beams).

---

## 1. Core Strategy & Architectural Pillars

### Puzzles-First Philosophy
A logic puzzle game succeeds or fails on the quality of its "aha!" moments and the absence of unintended shortcuts ("cheese"). Before investing in mobile UI transitions, sprite polish, or store packaging, we will:
1. Lock down a mathematically unambiguous, stateless ruleset (`DESIGN.md`).
2. Implement a pure **Dart** rules engine and macro-action BFS solver.
3. Build a declarative level generator with a **Two-Pass Necessity Verifier** and **Automated Clutter Pruner**.
4. Validate real human fun through a lightweight playtester and a curated ~15-level vertical slice.

### Solver-Friendly Ruleset by Design
- **Strictly Turn-Based & 100% Stateless Equilibrium:** Every placement configuration resolves deterministically from a clean boot state to **one unique board equilibrium**, completely independent of move history. Version 1 excludes real-time timers, patrolling hazards, turrets, and time-recording clones—so looking at the board always tells you 100% of the puzzle state.
- **Grid-Snapped Free Floor Placement:** Carryable tools and crates can be placed onto **any unoccupied `Floor` or `Pressure Plate` tile** (disallowing `Item Barriers`, `Gate` doorways, `Exit`, `Walls`, `Windows`, and static fixtures). Free placement avoids spoiling solution coordinates with floor markers while integer grid snapping guarantees every arbitrary-angle ray deterministically clears or hits obstacles—paired with **Placement Equivalence Pruning** in the solver so equivalent floor tiles don't explode search.
- **Optical-Transparent Player & Zone-Compressed State Space:** The player's body does not block laser beams or jammer rays (Crates handle physical occlusion cleanly). Stepping onto an empty **Pressure Plate** temporarily depresses it while the player stands on it (giving instant zero-text visual feedback and live circuit preview—with zero extra solver states since the board is stateless and reverts when stepping off). Walking around open rooms never trips lasers mid-walk, and the solver compresses walking into pure connected **Reachability Zones**, searching exclusively over uniform-cost macro actions (`PICK_UP`, `PLACE`, `REACH_EXIT`).

### Target Tech Stack & Offline Tooling Assessment
- **Single Source of Truth — Pure Dart + Flutter:**
  - The core rules engine, raycaster/beam evaluator, macro-action BFS solver, necessity verifier, and CLI level generator will be written in **pure Dart** with zero Flutter/UI dependencies.
  - The **Flutter** mobile app (and local visual inspector) imports the exact same Dart rules package directly, guaranteeing **zero rule drift** between level verification and runtime gameplay.
- **Performance & Alternative Search Tooling Assessment:**
  - Compiled natively via `dart compile exe` and parallelized across CPU cores with `dart:isolate`, pure Dart easily evaluates hundreds of thousands of stateless, equivalence-pruned macro states per second—fast enough for BFS verification and evolutionary mutation across compact landscape grids (`11x7` to `17x10`).
  - **Flagged Escape Hatch for Heavy Synthesis (World 4+):** Highly constrained multi-mechanic specs (e.g., simultaneous Dual-Color Gates + Color Converters + high reuse counts under free floor placement) can require larger search budgets. If search throughput becomes a bottleneck during Phase 3, we can optionally use an offline constraint solver—such as **Answer Set Programming (`clingo`)** or a **Rust** parallel seed/solver helper—while keeping **the Dart Rules Engine & Two-Pass Necessity Verifier as the 100% authoritative gatekeeper** for solvability, step counts, and clutter pruning.

---

## 2. Core Mechanics & Campaign Pacing

### Static Tiles & Wired Fixtures
| Element | Confirmed Behavior |
| :--- | :--- |
| **Wall / Floor** | Walls block player movement, laser beams, and jammer sightlines. Unoccupied **Floor** tiles allow unrestricted walking, line-of-sight, and **placement of any carryable tool or crate**. |
| **Exit** | Level goal tile; reaching it completes the puzzle (items cannot be placed onto the Exit tile). |
| **Emitter** | Static laser source outputting a **Red** or **Blue** beam (`hop = 0`). Can be linked by Connectors/Converters and/or pre-wired to a fixed Receiver target. Disabled while jammed. |
| **Receiver** | Color-keyed (**Red** or **Blue**) laser sensor paired directly to its controlled Gate(s) via matching visual shape badges (`●`, `▲`, `■`, `◆`). |
| **Window** | Blocks player movement and carried tools; transmits laser beams and jammer sightlines. |
| **Item Barrier** | Empty-handed player walks freely through; blocks the player while carrying any tool or crate (items cannot be placed onto Item Barrier tiles). Laser beams and jammer sightlines pass through. |
| **Standard Gate** | Closed by default; displays 1 shape badge pip. Opens while its paired Receiver or Pressure Plate is active, or while jammed. Closed Gates block movement, lasers, and jammer signals to objects behind them (items cannot be placed in Gate doorways). |
| **Inverted Gate** | Normally-open by default; **closes** when its paired Receiver or Pressure Plate becomes active (unless jammed Open). |
| **Dual-Color Gate** | Displays 2 shape badge pips (one Red input, one Blue input). Opens iff **both** paired inputs are active simultaneously, or while jammed Open. |
| **Pressure Plate** | Floor switch activated when weighted down by a placed **Crate**, **any placed carryable tool** (placed tools remain fully active—relaying beams or jamming targets—while holding down the plate), or temporarily while the **player stands on it** (live feedback/preview). Paired to its Gate via matching shape badge. |

### Carryable Tools
| Tool | Confirmed Behavior |
| :--- | :--- |
| **Connector** | Placed on any unoccupied **Floor** or **Pressure Plate** tile with configured arbitrary-angle line-of-sight links (retains links by default when picked up, with a one-tap **Clear Links** button while held). Requires an unbroken chain back to an active Emitter (no unpowered loops). **Any two intersecting beams—opposite-color (`Red x Blue`) or same-color (`Red x Red`, `Blue x Blue`)—stop each other at their intersection point** while remaining live upstream. If fed both Red and Blue simultaneously, **fewer hops from an Emitter wins**; equal hop counts neutralize the Connector. Placed Connectors physically block unrelated lasers passing through their core (`r = 0.18`); no stacking tools on Crates. |
| **Jammer** | Placed on any unoccupied **Floor** or **Pressure Plate** tile targeting a single visible **Gate**, **Emitter**, **Connector**, or **Color Converter**, disabling it whenever a straight unobstructed ray from the Jammer reaches any of the target's sample points (5-point span along a Gate bar, 3-point chord on devices). Low-profile: Jammers do **not** block laser beams passing over their tile. |
| **Crate** | Placed on any unoccupied **Floor** or **Pressure Plate** tile; weighs down Pressure Plates and physically occludes laser beams and jammer rays (`r = 0.38`). Cannot have tools stacked on top of it (flat 2D plane). |
| **Color Converter** | Placed on any unoccupied **Floor** or **Pressure Plate** tile; resolves winning incoming signal by hop count just like a Connector, then emits the inverted color (**Red -> Blue** or **Blue -> Red**) at `+1` hop. Like Connectors, blocks unrelated lasers passing through its core (`r = 0.18`). |

### Four-World Campaign Structure
1. **World 1 — *Red & Blue*:** Emitters, Receivers, Standard Gates, Connectors, Windows, free-floor sightline discovery, and Red/Blue + same-color beam-crossing interference.
2. **World 2 — *The Jam*:** Jammers, jamming Gates open, jamming Emitters and Connectors to sever interfering beams, and multi-stage jammer repositioning.
3. **World 3 — *Barriers & Weight*:** Item Barriers (empty-handed traversal puzzles), Pressure Plates, Crates (weight + beam/jammer occlusion), and tool-as-weight tradeoffs.
4. **World 4 — *Inversion*:** Color Converters (`Red <-> Blue`), Inverted (Normally-Open) Gates, Dual-Color Gates, hop-count priority clashes, and full-mechanics synthesis rooms.

*(Potential Future v2 / Bonus World 5: Stateful bistable latches with "stop-to-block" player body interruption, kept cleanly out of v1 so the core campaign remains 100% stateless and immediately readable.)*

---

## 3. Proposed Repository Layout

A **Dart Pub Workspace** cleanly isolates the UI-free core and CLI generator from Flutter UI packages:

```text
RedBlueJam/
├── PLAN.md                        # This master roadmap
├── DESIGN.md                      # Phase 1: Formal mechanics spec & Interaction Matrix
├── pubspec.yaml                   # Dart workspace root configuration
├── packages/
│   ├── rbj_core/                  # Phase 2: Pure Dart (ZERO Flutter imports)
│   │   ├── lib/
│   │   │   ├── model/             # Grid, tiles, tools, badges/wiring, immutable board state
│   │   │   ├── engine/            # Raycasting, 5-pt jammer pass, stateless beam & gate eval
│   │   │   ├── solver/            # Connected reachability zones, equivalence-pruned BFS
│   │   │   └── codec/             # Canonical JSON level & replay serialization
│   │   └── test/                  # Exhaustive Mechanic Interaction Matrix & solver unit tests
│   └── rbj_gen/                   # Phase 3: Pure Dart CLI generator & verifier
│       ├── bin/                   # CLI entrypoints: generate, verify, prune, stats
│       ├── lib/
│       │   ├── spec/              # Declarative level-spec schema & constraint predicates
│       │   ├── verifier/          # Two-Pass Necessity Verifier & anti-cheese suite
│       │   ├── mutator/           # Room templates, evolutionary layout mutators, fitness scoring
│       │   └── pruner/            # Automated clutter pruner (walls, windows, dead floor pockets)
│       └── test/                  # Verifier soundness & pruner invariance tests
├── levels/
│   ├── specs/                     # Declarative JSON generation recipes per world/archetype
│   ├── candidates/                # Auto-generated & verified candidate pools (gitignored/staged)
│   └── campaign/                  # Curated levels (vertical_slice/, world_1/ .. world_4/)
└── apps/
    ├── rbj_inspector/             # Phase 4: Fast desktop/web playtester & live level debugger
    └── rbj_mobile/                # Phase 5: Shipping iOS & Android Flutter application
```

*(Note: `rbj_inspector` can either be a lightweight standalone Flutter desktop/web target or a dev-only shell around shared canvas widgets later reused by `rbj_mobile`.)*

---

## 4. Phased Execution Plan

### Phase 1 — Game Design & Mechanics Spec (`DESIGN.md`)
Collaboratively resolve every rule ambiguity before writing a single line of engine code.

- **Scope & Key Activities:**
  - Define exact player actions, free floor placement restrictions, carrying rules, and link-retention UX.
  - Specify line-of-sight geometry (center-to-center arbitrary-angle segments, hitbox radii, corner-pinch blocking, and 5-point Jammer Gate sampling).
  - Formalize the deterministic **Stateless Evaluation Pipeline** (Pressure Plates -> Jammers -> Hop-Count Laser Propagation & Universal Beam-Crossing Interference -> Gates -> Faulted Cycle Guard).
  - Build a complete **Mechanic Interaction Matrix** covering every `(Tile/Entity) x (Player / Carried Item / Red-Blue Laser / Jammer Ray)` pairing and compound edge cases.
- **Deliverables:**
  - `DESIGN.md` committed to the repository root, containing formal rules, evaluation pseudocode, worked examples, and the full Interaction Matrix.
- **Definition of Done (Exit Criteria):**
  - Every cell in the Mechanic Interaction Matrix has a single deterministic outcome.
  - Evaluation rules map every placement configuration to one unique, history-free equilibrium independent of entity iteration order.
  - All items in Section 5 ("Locked-In Design Decisions") are signed off.

---

### Phase 2 — Pure Rules Engine & Macro-Action BFS Solver
Translate `DESIGN.md` into a fast, UI-free, rock-solid Dart library (`packages/rbj_core`).

- **Scope & Key Activities:**
  - **Deterministic Stateless Board Engine:** Implement compact, immutable board states, canonical state hashing, segment-vs-box/circle raycasting, 5-point Jammer resolution, hop-count laser propagation, universal beam-crossing truncation, and self-oscillation fault detection.
  - **Dual Flood-Fill Reachability:** Compute connected walkable player zones cleanly accounting for carried state (empty-handed traversal crosses **Item Barriers**; item-carrying traversal treats Item Barriers as walls; occupied tiles and closed/faulted gates block both).
  - **Macro-Action BFS Solver & Placement Equivalence Pruning:**
    - Generate uniform-cost high-level transitions from the current zone: `PICK_UP(tile, standSide)`, `PLACE(tile, standSide, semanticConfig)`, and `REACH_EXIT`.
    - Apply **Placement Equivalence Pruning** so free floor placement stays fast: collapse functionally identical floor tiles in the same zone (1 canonical "parked" floor tile for inactive drops, 1 canonical floor tile per visible Jammer target, effect-distinct tiles for Crates, and sightline-signature grouping for Connectors/Converters) alongside deduplicating symmetrically equivalent link configurations.
    - Provide A* micro-path reconstruction between macro states for replay validation and later UI tap-to-walk movement.
  - **Exhaustive Test Suite:** Write unit tests directly mirroring every row/column and edge case of `DESIGN.md`'s Interaction Matrix, plus hand-built reference puzzles across all 4 Worlds.
- **Deliverables:**
  - `packages/rbj_core` with JSON level serialization, stateless evaluation engine, equivalence-pruned macro-action BFS solver, and 100% Interaction Matrix test suite.
- **Definition of Done (Exit Criteria):**
  - `dart test` passes with 100% coverage of all documented interactions, cycle/loop extinction cases, hop-count clashes, and beam-crossing cascades.
  - Shuffling internal entity ordering never alters evaluated board equilibrium or optimal macro-step count, and equivalence-pruned BFS matches unpruned exhaustive BFS optimal step counts `L*` across a validation test corpus.
  - Benchmark suite solves representative 12–20 macro-step multi-tool puzzles rapidly on a standard desktop CPU.

---

### Phase 3 — Declarative Level Generator, Two-Pass Necessity Verifier & Pruner
Build automated tooling (`packages/rbj_gen`) that synthesizes, stress-tests, and distills cheese-free levels.

- **Scope & Key Activities:**
  - **Declarative JSON Level-Spec Format:** Support expressive per-level generation targets:
    - Structural bounds: landscape grid size (`W > H`, targeting `11x7`–`12x7` intro, `13x8`–`15x9` standard, and `16x9`–`17x10` hard ceiling so every room fits on a single static phone screen without panning), allowed tile/tool palette, `min_macro_steps`, `max_macro_steps`.
    - Anti-cheese & insight requirements:
      - `all_entities_mandatory: true`
      - `must_reuse: { target, min_times: N }` (forces repositioning a key tool across puzzle phases)
      - `must_disconnect: { source, target }` (forces intentionally breaking an earlier beam/jam)
      - `must_switch_color` (forces routing or converting both Red and Blue through a shared element/corridor)
      - Extensible maneuver predicates (e.g., `must_cross_beam_block`, `must_traverse_barrier_empty`, `must_occlude_beam_with_crate`, `must_win_hop_priority`).
  - **Two-Pass Necessity Verifier:**
    - **Pass 1 (Baseline Optimality):** Run unrestricted Macro-Action BFS to confirm solvability within `[min_macro_steps, max_macro_steps]` and record the optimal trace `L*`.
    - **Pass 2 (Counterfactual Necessity Suite):** Re-run BFS separately for each required maneuver and mandatory entity with that maneuver/entity **forbidden** (or, for obstacles like Gates, Windows, and Item Barriers, bypassed/removed):
      - A required **maneuver or carryable tool/plate** passes **only if Pass 2 is strictly unsolvable across all possible floor tiles**, proving no angle or floor-placement shortcut exists anywhere in the room.
      - A required **obstacle/constraint** (Gate, Item Barrier, Window) passes **only if neutralizing it collapses `L*` or invalidates a required maneuver**, proving the obstacle actively enforces the puzzle logic.
  - **Evolutionary Mutator & Search Loop:** Implement room-partitioning seeds and topology-aware mutations (wall/window/barrier swaps, sightline aperture shifts, gate wiring/polarity flips, emitter/plate/tool repositioning) running in parallel across Dart isolates.
  - **Automated Clutter Pruner:** Post-process accepted levels by iteratively attempting to convert unnecessary windows/barriers into plain walls, fill dead floor pockets/alcoves into clean walls, and remove unused plates or receivers—committing each simplification **if and only if** `L*` and every Two-Pass Necessity check remain invariant.
- **Deliverables:**
  - `packages/rbj_gen` CLI tools (`generate`, `verify`, `prune`), JSON spec schemas in `levels/specs/`, and automated verification tests.
- **Definition of Done (Exit Criteria):**
  - Given declarative JSON specs for each of the 4 Worlds, the CLI pipeline unattendedly produces solvable, pruned levels that pass 100% of Two-Pass Necessity checks.
  - Every output room passes an automated zero-clutter audit (removing any single remaining tool, pressure plate, receiver, gate, or window either breaks solvability or collapses a verified necessity constraint).

---

### Phase 4 — Fast Playtest, Curation & Vertical Slice
Validate human fun, pacing, and readability before investing in mobile app polish.

- **Scope & Key Activities:**
  - **Lightweight Local Playtester / Visual Inspector (`apps/rbj_inspector`):**
    - Clean schematic 2D board view running locally on desktop/browser directly on top of `rbj_core` and `rbj_gen`.
    - Interactive play controls (click/drag-to-pick/link/place on floor tiles, infinite undo, instant reset) alongside a **Designer HUD**:
      - Live player step counter vs. solver optimal macro-step count (`L*`) + interactive optimal-solution stepper.
      - Real-time warnings for unused entities, redundant windows/plates, or newly introduced angle cheese when hand-editing tiles.
      - Fast tile/entity brush to tweak a room and re-verify in milliseconds, plus one-key triage (`Keep`, `Polish`, `Discard`).
  - **Generator Tuning & Vertical Slice Curation:**
    - Playtest generated batches to distinguish genuine spatial/logical insights ("aha!" rooms) from dry mechanical shuffling ("Tower-of-Hanoi" tedium), refining generator fitness weights accordingly.
    - Select, hand-polish, and sequence a **~15-level Vertical Slice** spanning core mechanics from Worlds 1–4.
- **Deliverables:**
  - Working local Visual Inspector tool and ~15 curated, necessity-verified JSON levels under `levels/campaign/vertical_slice/`.
- **Definition of Done (Exit Criteria):**
  - You have personally played through the ~15-level vertical slice in the inspector and signed off on the fun factor, clarity, and difficulty curve.
  - Every vertical-slice level passes automated Two-Pass Necessity Verification after all manual edits.

---

### Phase 5 — Flutter Mobile App & Polish
Package the proven puzzle campaign into a tactile, atmospheric iOS and Android experience (`apps/rbj_mobile`).

- **Scope & Key Activities:**
  - **Touch-First Landscape Ergonomics:**
    - Landscape-only mobile presentation with a **single-screen, zero-pan/zoom board viewport** (`W > H`) paired with a slim **vertical side-rail HUD** (`Held Tool`, `Clear Links`, `Undo`, `Reset`) to maximize vertical tile height (`~36–52 dp` per cell).
    - Tap-to-walk A* pathfinding with smooth, snappy character movement (and instant-skip on rapid taps).
    - Contextual tap-to-link & drag/tap-to-place floor workflow with **live dotted preview lines** sweeping dynamically as you hover candidate floor tiles—showing projected laser paths, beam-crossing interference points, and jammer locks *before* committing a move.
    - **Infinite Undo stack** and one-tap Reset (preserving full move history across app backgrounding).
    - Built-in colorblind accessibility (distinct line patterns/glyphs for Red vs. Blue emitters, beams, receivers, and gates alongside color, plus shape badges `● ▲ ■ ◆` linking Receivers/Plates to Gates).
  - **Minimalist Wobbly Pixel Renderer & Audio:**
    - Dark-background custom canvas renderer featuring 3-frame hand-drawn boiling/wobbly pixel sprites for architecture, tools, and character, contrasted against razor-sharp geometric laser beams, intersection sparks, and jammer wave indicators.
    - Subtle, tactile reactive sound effects (tile placement snap, beam hum, crossing static crackle, gate actuation).
  - **Campaign Progression & Store Readiness:**
    - 4-World campaign progression (expanding curated levels from the vertical slice to full world sets), local save persistence, and clean tutorialization without walls of text.
    - iOS and Android release builds, adaptive icons, store assets, and a **strict originality audit** ensuring zero references to third-party game titles or trademarks appear anywhere in app strings, metadata, or store listings.
- **Deliverables:**
  - Production-ready Flutter app (`apps/rbj_mobile`) building cleanly for iOS and Android with the full 4-World campaign.
- **Definition of Done (Exit Criteria):**
  - Smooth 60+ FPS rendering and responsive one-thumb touch UX verified on iOS and Android devices/simulators.
  - Every shipped campaign level passes automated `rbj_gen verify` in CI.
  - Store metadata, bundle identifiers, and assets pass originality and platform compliance review.

---

## 5. Locked-In Design Decisions (v1 Specification)

1. **Free Floor Placement & Grid-Snapped Arbitrary-Angle Rays:** Any carryable tool or Crate can be placed onto any unoccupied **`Floor`** or **`Pressure Plate`** tile (disallowing `Item Barriers`, `Gates`, `Exit`, `Walls`, `Windows`, and static fixtures) with no vertical stacking on Crates.
2. **Optical-Transparent Player & 100% Stateless Board (No Turrets in v1):** The player's body does not block lasers or jammers, and Stationary Turrets are excluded in v1. Standing on an empty Pressure Plate temporarily presses it for live visual feedback/preview (reverting immediately upon stepping off, adding zero solver overhead), and every placement configuration resolves deterministically to one unique state independent of move history.
3. **Universal Beam-Crossing Cancellation:** **Any** two intersecting laser beams—opposite-color (`Red x Blue`) or same-color (`Red x Red`, `Blue x Blue`)—stop each other at their intersection point while remaining live from their source up to that point.
4. **Hop-Count Priority ("Signal Pressure"):** Emitters sit at `0` hops; each Connector or Color Converter adds `+1` hop. When Red and Blue compete at a Connector/Converter, **fewer hops wins**; equal hop counts neutralize the crystal so it emits nothing.
5. **Emitter-Rooted Power & Faulted Self-Oscillators:** Every active beam requires an unbroken chain back to an unjammed Emitter (`hop 0`). Paradoxical self-cutting oscillation loops (e.g. a beam passing through an Inverted Gate into its own Receiver) settle deterministically to a **visual flicker / faulted state** (receivers output no stable power; flickering gates stay closed/impassable).
6. **Obstacle Profiles, 5-Point Jammer Rays & Direct Shape-Badge Wiring:**
   - **Walls, Closed Gates, and Crates (`r = 0.38`)** block lasers and jammer rays behind them.
   - **Placed Connectors & Color Converters (`r = 0.18`)** block unrelated laser beams passing through their core (compact radius prevents clipping shallow diagonal beams on wide landscape grids), whereas low-profile **Jammers (`r = 0.0`)** do **not** block lasers.
   - **Jammer Targeting:** Disables its single selected target (`Gate`, `Emitter`, `Connector`, or `Color Converter`, forcing any Gate type Open) whenever an unobstructed straight ray hits any of **5 sample points** across a Gate's span (or 3 points across a device).
   - **Gate Wiring:** Receivers and Pressure Plates pair directly to Gates via visual **shape badges (`● ▲ ■ ◆`)**—1 pip for Standard/Inverted Gates, 2 pips for Dual-Color Gates—with no floor wire clutter or multi-source `OR` buses.
7. **Active Tools on Pressure Plates:** Tools placed on a **Pressure Plate** both weigh down the plate and actively relay/jam from that tile.
8. **Link Retention UX:** Picking up a Connector, Color Converter, or Jammer **keeps its existing links/target by default**, paired with a one-tap **Clear Links** button while holding the tool.
9. **Landscape Single-Screen Grids (`W > H`):** Played exclusively in mobile **landscape** orientation with controls in a slim vertical side rail and zero camera panning (`11x7`–`12x7` intro, `13x8`–`15x9` standard, `16x9`–`17x10` max).
