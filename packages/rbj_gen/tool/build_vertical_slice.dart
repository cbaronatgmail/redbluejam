import 'dart:convert';
import 'dart:io';

import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen.dart';

/// Builds, Two-Pass verifies, micro-replays, and exports the curated 15-level
/// Vertical Slice into both `levels/campaign/vertical_slice/` and
/// `apps/rbj_inspector/assets/vertical_slice/`.
void main() {
  final entries = <_SliceEntry>[
    // =========================================================================
    // WORLD 1 — RED & BLUE (Levels 01–04)
    // =========================================================================
    _SliceEntry(
      fileName: '01_first_beam.json',
      world: 1,
      subtitle: 'Link Red Emitter through the Window to unlock Exit',
      level: LevelCodec.fromJson({
        'id': 'vs_01_first_beam',
        'name': '01 · First Beam',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '##...G.####',
          '##...W.####',
          '#....#...R#',
          '#..#E##X###',
          '#...#######',
          '###########',
        ],
        'player': {'x': 3, 'y': 5},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 4, 'y': 4},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 9, 'y': 3},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 5, 'y': 1},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 2, 'y': 4}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_01',
        world: 1,
        width: 11,
        height: 7,
        minMacroSteps: 3,
        maxMacroSteps: 5,
      ),
    ),

    _SliceEntry(
      fileName: '02_around_the_corner.json',
      world: 1,
      subtitle: 'Chain two Connectors around a solid divider wall',
      level: LevelCodec.fromJson({
        'id': 'vs_02_around_the_corner',
        'name': '02 · Around the Corner',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#E..#..#..#',
          '#...#..#..#',
          '#...#..G.X#',
          '#......W..#',
          '#......#.R#',
          '###########',
        ],
        'player': {'x': 1, 'y': 4},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 1, 'y': 1},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 9, 'y': 5},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 7, 'y': 3},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 2, 'y': 5}
          },
          {
            'id': 'c2',
            'kind': 'connector',
            'pos': {'x': 3, 'y': 5}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_02',
        world: 1,
        width: 11,
        height: 7,
        minMacroSteps: 5,
        maxMacroSteps: 7,
      ),
    ),

    _SliceEntry(
      fileName: '03_split_lanes.json',
      world: 1,
      subtitle: 'Route Red North and Blue South without crossing streams',
      level: LevelCodec.fromJson({
        'id': 'vs_03_split_lanes',
        'name': '03 · Split Lanes',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#E..#.R####',
          '#........##',
          '#..##...GX#',
          '#........##',
          '#E..#.R####',
          '###########',
        ],
        'player': {'x': 2, 'y': 2},
        'emitters': [
          {
            'id': 'er',
            'pos': {'x': 1, 'y': 1},
            'color': 'red'
          },
          {
            'id': 'eb',
            'pos': {'x': 1, 'y': 5},
            'color': 'blue'
          },
        ],
        'receivers': [
          {
            'id': 'rr',
            'pos': {'x': 6, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'rb',
            'pos': {'x': 6, 'y': 5},
            'color': 'blue',
            'badge': 'triangle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 8, 'y': 3},
            'kind': 'dualColor',
            'orientation': 'vertical',
            'primarySource': 'rr',
            'secondarySource': 'rb',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 1, 'y': 2}
          },
          {
            'id': 'c2',
            'kind': 'connector',
            'pos': {'x': 1, 'y': 4}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_03',
        world: 1,
        width: 11,
        height: 7,
        minMacroSteps: 5,
        maxMacroSteps: 7,
      ),
    ),

    _SliceEntry(
      fileName: '04_sweet_spot.json',
      world: 1,
      subtitle:
          'Find the one floor tile that links one Emitter to two Receivers',
      level: LevelCodec.fromJson({
        'id': 'vs_04_sweet_spot',
        'name': '04 · Sweet Spot',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#....#.R###',
          '#....W...##',
          '#E...G...X#',
          '#....W...##',
          '#....#.R###',
          '###########',
        ],
        'player': {'x': 1, 'y': 2},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 1, 'y': 3},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 7, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'r2',
            'pos': {'x': 7, 'y': 5},
            'color': 'red',
            'badge': 'diamond'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 5, 'y': 3},
            'kind': 'dualColor',
            'orientation': 'vertical',
            'primarySource': 'r1',
            'secondarySource': 'r2',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 1, 'y': 5}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_04',
        world: 1,
        width: 11,
        height: 7,
        minMacroSteps: 3,
        maxMacroSteps: 5,
      ),
    ),

    // =========================================================================
    // WORLD 2 — THE JAM (Levels 05–08)
    // =========================================================================
    _SliceEntry(
      fileName: '05_signal_jam.json',
      world: 2,
      subtitle: 'Aim the Jammer through the Window to force the Exit Gate open',
      level: LevelCodec.fromJson({
        'id': 'vs_05_signal_jam',
        'name': '05 · Signal Jam',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#....#...##',
          '#....G...X#',
          '#...##...##',
          '#...W....##',
          '#...#...R##',
          '###########',
        ],
        'player': {'x': 1, 'y': 2},
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 8, 'y': 5},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 5, 'y': 2},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'j1',
            'kind': 'jammer',
            'pos': {'x': 1, 'y': 5}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_05',
        world: 2,
        width: 11,
        height: 7,
        minMacroSteps: 3,
        maxMacroSteps: 5,
        requirements: NecessityRequirements(
          allEntitiesMandatory: false,
          mustUseJammer: true,
        ),
      ),
    ),

    _SliceEntry(
      fileName: '06_cut_the_static.json',
      world: 2,
      subtitle:
          'Jam the interfering Blue Emitter so the Red beam opens the distant Gate',
      level: LevelCodec.fromJson({
        'id': 'vs_06_cut_the_static',
        'name': '06 · Cut the Static',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#####R#####',
          '#E..W..W.R#',
          '#...#..#.##',
          '#...I..#.##',
          '#...#E..GX#',
          '###########',
        ],
        'player': {'x': 1, 'y': 4},
        'emitters': [
          {
            'id': 'e_red',
            'pos': {'x': 1, 'y': 2},
            'color': 'red',
            'fixedTargets': ['r_red'],
          },
          {
            'id': 'e_blue',
            'pos': {'x': 5, 'y': 5},
            'color': 'blue',
            'fixedTargets': ['r_blue'],
          },
        ],
        'receivers': [
          {
            'id': 'r_red',
            'pos': {'x': 9, 'y': 2},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'r_blue',
            'pos': {'x': 5, 'y': 1},
            'color': 'blue',
            'badge': 'triangle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 8, 'y': 5},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r_red',
          },
        ],
        'items': [
          {
            'id': 'j1',
            'kind': 'jammer',
            'pos': {'x': 1, 'y': 5}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_06',
        world: 2,
        width: 11,
        height: 7,
        minMacroSteps: 3,
        maxMacroSteps: 5,
        requirements: NecessityRequirements(
          allEntitiesMandatory: false,
          mustUseJammer: true,
        ),
      ),
    ),

    _SliceEntry(
      fileName: '07_two_stage_relay.json',
      world: 2,
      subtitle:
          'Jam the first Gate, carry the Connector through, and thread both Windows',
      level: LevelCodec.fromJson({
        'id': 'vs_07_two_stage_relay',
        'name': '07 · Two-Stage Relay',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#.E###.G.##',
          '#..W...#.R#',
          '#..G...#.X#',
          '#..#...W.##',
          '#..###.####',
          '###########',
        ],
        'player': {'x': 2, 'y': 5},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 2, 'y': 1},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 9, 'y': 2},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 3, 'y': 3},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
          {
            'id': 'g2',
            'pos': {'x': 7, 'y': 1},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'j1',
            'kind': 'jammer',
            'pos': {'x': 1, 'y': 3}
          },
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 2, 'y': 4}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_07',
        world: 2,
        width: 11,
        height: 7,
        minMacroSteps: 5,
        maxMacroSteps: 7,
        requirements: NecessityRequirements(
          allEntitiesMandatory: true,
          mustUseJammer: true,
        ),
      ),
    ),

    _SliceEntry(
      fileName: '08_chained_jammers.json',
      world: 2,
      subtitle:
          'Leapfrog both Jammers across Gates 1 & 2, then weigh down the Plate to open Exit',
      level: LevelCodec.fromJson({
        'id': 'vs_08_chained_jammers',
        'name': '08 · Chained Jammers',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#..#..G.P##',
          '#..#..#..##',
          '#..G..##I##',
          '#..#####.##',
          '#..#XG...##',
          '###########',
        ],
        'player': {'x': 1, 'y': 2},
        'pressurePlates': [
          {
            'id': 'p1',
            'pos': {'x': 8, 'y': 1},
            'badge': 'circle',
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 3, 'y': 3},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'p1',
          },
          {
            'id': 'g2',
            'pos': {'x': 6, 'y': 1},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'p1',
          },
          {
            'id': 'g3',
            'pos': {'x': 5, 'y': 5},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'p1',
          },
        ],
        'items': [
          {
            'id': 'j1',
            'kind': 'jammer',
            'pos': {'x': 1, 'y': 4},
          },
          {
            'id': 'j2',
            'kind': 'jammer',
            'pos': {'x': 2, 'y': 5},
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_08',
        world: 2,
        width: 11,
        height: 7,
        minMacroSteps: 9,
        maxMacroSteps: 11,
        requirements: NecessityRequirements(
          allEntitiesMandatory: true,
          mustUseJammer: true,
          mustTraverseBarrierEmpty: true,
          mustReuse: const [
            ReuseRequirement(target: 'jammer', minTimes: 2),
          ],
          mustDisconnect: const [
            DisconnectRequirement(source: 'jammer', target: 'g1'),
          ],
        ),
      ),
    ),

    // =========================================================================
    // WORLD 3 — BARRIERS & WEIGHT (Levels 09–11)
    // =========================================================================
    _SliceEntry(
      fileName: '09_shadow_box.json',
      world: 3,
      subtitle:
          'Block the Red laser with a Crate, then cross the Item Barrier empty-handed',
      level: LevelCodec.fromJson({
        'id': 'vs_09_shadow_box',
        'name': '09 · Shadow Box',
        'width': 11,
        'height': 5,
        'rows': [
          '###########',
          '#E..I..R#X#',
          '#...I...G.#',
          '#...I...#.#',
          '###########',
        ],
        'player': {'x': 1, 'y': 2},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 1, 'y': 1},
            'color': 'red',
            'fixedTargets': ['r1'],
          },
        ],
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 7, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 8, 'y': 2},
            'kind': 'inverted',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'b1',
            'kind': 'crate',
            'pos': {'x': 1, 'y': 3}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_09',
        world: 3,
        width: 11,
        height: 5,
        minMacroSteps: 3,
        maxMacroSteps: 5,
        requirements: NecessityRequirements(
          allEntitiesMandatory: false,
          mustOccludeBeamWithCrate: true,
          mustTraverseBarrierEmpty: true,
        ),
      ),
    ),

    _SliceEntry(
      fileName: '10_which_side_of_the_plate.json',
      world: 3,
      subtitle:
          'Step through first, lift the Crate from the far side, and weigh down the Exit plate',
      level: LevelCodec.fromJson({
        'id': 'vs_10_which_side_of_the_plate',
        'name': '10 · Which Side of the Plate?',
        'width': 11,
        'height': 5,
        'rows': [
          '###########',
          '#...P...#.#',
          '#...G...GX#',
          '#...#..P#.#',
          '###########',
        ],
        'player': {'x': 1, 'y': 2},
        'pressurePlates': [
          {
            'id': 'p1',
            'pos': {'x': 4, 'y': 1},
            'badge': 'circle'
          },
          {
            'id': 'p2',
            'pos': {'x': 7, 'y': 3},
            'badge': 'triangle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 4, 'y': 2},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'p1',
          },
          {
            'id': 'g2',
            'pos': {'x': 8, 'y': 2},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'p2',
          },
        ],
        'items': [
          {
            'id': 'b1',
            'kind': 'crate',
            'pos': {'x': 4, 'y': 1}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_10',
        world: 3,
        width: 11,
        height: 5,
        minMacroSteps: 3,
        maxMacroSteps: 5,
        requirements: NecessityRequirements(allEntitiesMandatory: false),
      ),
    ),

    _SliceEntry(
      fileName: '11_smugglers_detour.json',
      world: 3,
      subtitle:
          'Cross empty-handed, unlock the side gate for the Crate, then retarget the Connector',
      level: LevelCodec.fromJson({
        'id': 'vs_11_smugglers_detour',
        'name': '11 · Smuggler’s Detour',
        'width': 12,
        'height': 7,
        'rows': [
          '############',
          '#...G.R.##.#',
          '#...#.P###.#',
          '#E..I....GX#',
          '#...###..#.#',
          '#...#..R.#.#',
          '############',
        ],
        'player': {'x': 1, 'y': 2},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 1, 'y': 3},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r_side',
            'pos': {'x': 6, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'r_exit',
            'pos': {'x': 7, 'y': 5},
            'color': 'red',
            'badge': 'triangle'
          },
        ],
        'pressurePlates': [
          {
            'id': 'p1',
            'pos': {'x': 6, 'y': 2},
            'badge': 'square'
          },
        ],
        'gates': [
          {
            'id': 'g_side',
            'pos': {'x': 4, 'y': 1},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r_side',
          },
          {
            'id': 'g_exit',
            'pos': {'x': 9, 'y': 3},
            'kind': 'dualColor',
            'orientation': 'vertical',
            'primarySource': 'r_exit',
            'secondarySource': 'p1',
          },
        ],
        'items': [
          {
            'id': 'b1',
            'kind': 'crate',
            'pos': {'x': 1, 'y': 5}
          },
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 7, 'y': 4}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_11',
        world: 3,
        width: 12,
        height: 7,
        minMacroSteps: 7,
        maxMacroSteps: 9,
        requirements: NecessityRequirements(
          allEntitiesMandatory: true,
          mustTraverseBarrierEmpty: true,
          mustReuse: const [ReuseRequirement(target: 'connector', minTimes: 2)],
        ),
      ),
    ),

    // =========================================================================
    // WORLD 4 — INVERSION (Levels 12–15)
    // =========================================================================
    _SliceEntry(
      fileName: '12_color_flip.json',
      world: 4,
      subtitle: 'Invert a Red beam into Blue using the Color Converter',
      level: LevelCodec.fromJson({
        'id': 'vs_12_color_flip',
        'name': '12 · Color Flip',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '##....G.R##',
          '##....W..##',
          '##..E##..X#',
          '##...######',
          '##.########',
          '###########',
        ],
        'player': {'x': 4, 'y': 4},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 4, 'y': 3},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 8, 'y': 1},
            'color': 'blue',
            'badge': 'diamond'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 6, 'y': 1},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'v1',
            'kind': 'colorConverter',
            'pos': {'x': 2, 'y': 5}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_12',
        world: 4,
        width: 11,
        height: 7,
        minMacroSteps: 3,
        maxMacroSteps: 5,
        requirements: NecessityRequirements(
          allEntitiesMandatory: true,
          mustUseConverter: true,
          mustSwitchColor: true,
        ),
      ),
    ),

    _SliceEntry(
      fileName: '13_split_spectrum.json',
      world: 4,
      subtitle:
          'Feed BOTH Red and Blue receivers from a single Red Emitter without crossing',
      level: LevelCodec.fromJson({
        'id': 'vs_13_split_spectrum',
        'name': '13 · Split Spectrum',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#E....#..R#',
          '#.....W...#',
          '#.....G..X#',
          '#.....W...#',
          '#.....#..R#',
          '###########',
        ],
        'player': {'x': 1, 'y': 3},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 1, 'y': 1},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r_red',
            'pos': {'x': 9, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'r_blue',
            'pos': {'x': 9, 'y': 5},
            'color': 'blue',
            'badge': 'diamond'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 6, 'y': 3},
            'kind': 'dualColor',
            'orientation': 'vertical',
            'primarySource': 'r_red',
            'secondarySource': 'r_blue',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 1, 'y': 5}
          },
          {
            'id': 'v1',
            'kind': 'colorConverter',
            'pos': {'x': 2, 'y': 5}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_13',
        world: 4,
        width: 11,
        height: 7,
        minMacroSteps: 5,
        maxMacroSteps: 7,
        requirements: NecessityRequirements(
          allEntitiesMandatory: true,
          mustUseConverter: true,
          mustSwitchColor: true,
        ),
      ),
    ),

    _SliceEntry(
      fileName: '14_hop_pressure.json',
      world: 4,
      subtitle: 'Overpower a 2-hop Blue chain with a shorter 1-hop Red feed',
      level: LevelCodec.fromJson({
        'id': 'vs_14_hop_pressure',
        'name': '14 · Hop Pressure',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#E..#....E#',
          '#...W.....#',
          '#...##W####',
          '#....G...X#',
          '#....#R####',
          '###########',
        ],
        'player': {'x': 1, 'y': 4},
        'emitters': [
          {
            'id': 'er',
            'pos': {'x': 1, 'y': 1},
            'color': 'red'
          },
          {
            'id': 'eb',
            'pos': {'x': 9, 'y': 1},
            'color': 'blue'
          },
        ],
        'receivers': [
          {
            'id': 'rr',
            'pos': {'x': 6, 'y': 5},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 5, 'y': 4},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'rr',
          },
        ],
        'items': [
          {
            'id': 'c_b1',
            'kind': 'connector',
            'pos': {'x': 8, 'y': 2},
            'links': ['eb', 'c_b2'],
          },
          {
            'id': 'c_b2',
            'kind': 'connector',
            'pos': {'x': 7, 'y': 2},
            'links': ['c_b1', 'c_mid'],
          },
          {
            'id': 'c_mid',
            'kind': 'connector',
            'pos': {'x': 6, 'y': 2},
            'links': ['c_b2', 'rr'],
          },
          {
            'id': 'c_red',
            'kind': 'connector',
            'pos': {'x': 1, 'y': 5}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_14',
        world: 4,
        width: 11,
        height: 7,
        minMacroSteps: 3,
        maxMacroSteps: 5,
        requirements: NecessityRequirements(
          allEntitiesMandatory: false,
          mustWinHopPriority: true,
        ),
      ),
    ),

    _SliceEntry(
      fileName: '15_grand_swap.json',
      world: 4,
      subtitle:
          'Jam Gate 1, secure it with the Crate, then disconnect & reuse the Jammer on Gate 2',
      level: LevelCodec.fromJson({
        'id': 'vs_15_grand_swap',
        'name': '15 · Grand Swap',
        'width': 11,
        'height': 6,
        'rows': [
          '###########',
          '#...G....##',
          '#...#P..#.#',
          '#...#...GX#',
          '#...#...#P#',
          '###########',
        ],
        'player': {'x': 1, 'y': 1},
        'pressurePlates': [
          {
            'id': 'p1',
            'pos': {'x': 5, 'y': 2},
            'badge': 'circle'
          },
          {
            'id': 'p2',
            'pos': {'x': 9, 'y': 4},
            'badge': 'triangle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 4, 'y': 1},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'p1',
          },
          {
            'id': 'g2',
            'pos': {'x': 8, 'y': 3},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'p2',
          },
        ],
        'items': [
          {
            'id': 'j1',
            'kind': 'jammer',
            'pos': {'x': 2, 'y': 4}
          },
          {
            'id': 'b1',
            'kind': 'crate',
            'pos': {'x': 6, 'y': 4}
          },
        ],
      }),
      spec: LevelSpec(
        id: 'vs_15',
        world: 4,
        width: 11,
        height: 6,
        minMacroSteps: 7,
        maxMacroSteps: 9,
        requirements: NecessityRequirements(
          allEntitiesMandatory: false,
          mustUseJammer: true,
          mustReuse: const [ReuseRequirement(target: 'jammer', minTimes: 2)],
          mustDisconnect: const [
            DisconnectRequirement(source: 'jammer', target: 'g1'),
          ],
        ),
      ),
    ),
  ];

  // Wait: ensure Level 05 & Level 06 & Level 14 are reachable! Check Level 05 & 14 during run!
  final outDirs = [
    Directory('levels/campaign/vertical_slice')..createSync(recursive: true),
    Directory('apps/rbj_inspector/assets/vertical_slice')
      ..createSync(recursive: true),
  ];

  final manifest = <Map<String, Object?>>[];
  var failedCount = 0;

  for (final entry in entries) {
    final report = NecessityVerifier.verify(entry.level, entry.spec);
    var microOk = false;
    String microErr = '';
    if (report.solvable) {
      try {
        final micro = MacroSolver.reconstructMicroSteps(
          entry.level,
          report.pass1Result.actions,
        );
        microOk = micro.isNotEmpty &&
            micro.last is WalkMicroStep &&
            (micro.last as WalkMicroStep).toPos == entry.level.exitPos;
      } catch (e) {
        microErr = '$e';
      }
    }

    final ok = report.passed && microOk;
    stdout.writeln(
      '${ok ? '[PASS]' : '[FAIL]'} ${entry.fileName} (World ${entry.world}, '
      'L*=${report.optimalSteps}, checks=${report.passedCount}/${report.totalChecks}, micro=$microOk)',
    );
    if (!ok) {
      failedCount++;
      for (final f in report.failures) {
        stdout.writeln('    $f');
      }
      if (microErr.isNotEmpty) stdout.writeln('    micro error: $microErr');
    }

    final encoded = LevelCodec.encodePretty(entry.level);
    for (final dir in outDirs) {
      File('${dir.path}${Platform.pathSeparator}${entry.fileName}')
          .writeAsStringSync(encoded);
    }

    manifest.add({
      'file': entry.fileName,
      'id': entry.level.id,
      'name': entry.level.name,
      'world': entry.world,
      'subtitle': entry.subtitle,
      'optimalSteps': report.optimalSteps,
      'verifiedChecks': [
        for (final c in report.checks)
          {
            'name': c.name,
            'passed': c.passed,
            'detail': c.detail,
          },
      ],
      'spec': entry.spec.toJson(),
    });
  }

  final manifestJson = const JsonEncoder.withIndent('  ').convert({
    'levels': manifest,
  });
  for (final dir in outDirs) {
    File('${dir.path}${Platform.pathSeparator}manifest.json')
        .writeAsStringSync(manifestJson);
  }

  if (failedCount > 0) {
    stderr.writeln('\n$failedCount level(s) failed verification!');
    exit(1);
  }
  stdout.writeln(
      '\nAll ${entries.length} vertical-slice levels verified and written cleanly!');
}

final class _SliceEntry {
  const _SliceEntry({
    required this.fileName,
    required this.world,
    required this.subtitle,
    required this.level,
    required this.spec,
  });

  final String fileName;
  final int world;
  final String subtitle;
  final LevelDefinition level;
  final LevelSpec spec;
}
