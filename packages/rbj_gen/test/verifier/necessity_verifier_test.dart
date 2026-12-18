import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen.dart';
import 'package:test/test.dart';

void main() {
  group('NecessityVerifier — Two-Pass Anti-Cheese Verification', () {
    test(
        'all_entities_mandatory passes on tight level and catches decoy Crate or extra Window',
        () {
      final tight = LevelCodec.fromJson({
        'id': 'tight_w1',
        'width': 9,
        'height': 5,
        'rows': [
          '#########',
          '#E..#..R#',
          '#...W...#',
          '#...G..X#',
          '#########',
        ],
        'player': {'x': 1, 'y': 2},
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
            'pos': {'x': 7, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 4, 'y': 3},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 1, 'y': 3}
          },
        ],
      });

      final spec = LevelSpec(
        id: 'w1_tight_spec',
        width: 9,
        height: 5,
        minMacroSteps: 3,
        maxMacroSteps: 6,
      );

      final tightReport = NecessityVerifier.verify(tight, spec);
      expect(tightReport.passed, isTrue, reason: '${tightReport.failures}');
      expect(tightReport.optimalSteps, equals(3));

      // Add a useless decoy Crate -> Pass 2 MUST reject!
      final withDecoy = LevelDefinition(
        id: 'with_decoy',
        width: tight.width,
        height: tight.height,
        tiles: tight.tiles,
        emitters: tight.emitters,
        receivers: tight.receivers,
        pressurePlates: tight.pressurePlates,
        gates: tight.gates,
        initialPlayerPos: tight.initialPlayerPos,
        initialItems: [
          ...tight.initialItems,
          PlacedItem(
              id: 'b_decoy', kind: ToolKind.crate, pos: const GridPos(2, 3)),
        ],
      );
      final decoyReport = NecessityVerifier.verify(withDecoy, spec);
      expect(decoyReport.passed, isFalse);
      expect(
        decoyReport.failures.any((f) => f.name == 'mandatory_item:b_decoy'),
        isTrue,
      );

      // Add a useless decorative Window at (4, 1) -> Pass 2 MUST reject!
      final withExtraWin = LevelTransforms.replaceTile(
        tight,
        const GridPos(4, 1),
        TileKind.window,
      );
      final winReport = NecessityVerifier.verify(withExtraWin, spec);
      expect(winReport.passed, isFalse);
      expect(
        winReport.failures.any((f) => f.name.startsWith('mandatory_window:')),
        isTrue,
      );
    });

    test(
        'must_reuse >= 2 and must_disconnect proven mandatory on 2-gate Jammer chain',
        () {
      // Player starts in Chamber 0 with 1 Jammer (j1).
      // Chamber 1 is behind Gate g1 at (3, 2); Chamber 2 (Exit) is behind Gate g2 at (6, 2)
      // with a bent wall so j1 CANNOT see g2 from Chamber 0!
      // Solution (5 macro steps):
      // 1. PICK_UP j1
      // 2. PLACE j1 at (2, 2) jamming g1 -> walk into Chamber 1 (g1 is open; stand at (4, 2)? No,
      //    j1 must sit at (3, 1)? Wait: place j1 at (3, 1)? No, (3,1) is Wall.
      //    Put a Window at (3, 1) AND a second doorway? No, even cleaner:
      //    Put PressurePlate p1 at (3, 1) (accessible from BOTH (2, 1) left AND (4, 1) right!)
      //    and Gate g1 at (3, 2) wired to p1!
      //    Actually with Jammer j1 placed on (3, 1) (PressurePlate p1? No, Jammer on Floor (2, 2)
      //    can't be picked up from Chamber 1 if g1 is between them, UNLESS p1 at (3, 1) is
      //    weighted by j1 -> opens g1 -> walk into Chamber 1 -> stand at (4, 1) RIGHT side of
      //    j1 -> PICK_UP j1 (disconnecting p1 / closing g1 behind you!) -> PLACE j1 in Chamber 1
      //    jamming g2 -> REACH_EXIT!).
      //    Wait: even better for Jammer disconnect: put j1 on (2, 2) jamming g1, walk through g1
      //    to (4, 2) — Wait: (3, 2) is g1, so (4, 2) is distance 2 from (2, 2).
      //    Put a second open tile (3, 1) = Floor? No, that bypasses g1!
      //    Put Crate on (3, 1) = P1? No, we want Jammer to JAM g1 AND THEN JAM g2!
      //    HOW do you pick up Jammer from the other side of g1?!
      //    Answer: Put Gate g1 at (3, 2) AND Gate g2 at (6, 3), with a Connector/Jammer pair OR
      //    put an ItemBarrier? No—if g1 is at (3, 2) and Chamber 1 loops around to (2, 1) separated
      //    by a Wall? No—EVEN SIMPLER:
      //    Chamber 0 has Jammer j1 and Gate g1 at (4, 2) hiding Crate b1 inside Chamber 1!
      //    1. PICK_UP(j1), PLACE(j1 jamming g1) -> opens g1!
      //    2. Walk into Chamber 1, PICK_UP(b1), bring b1 back into Chamber 0, PLACE(b1 on p1) -> p1 ALSO opens g1!
      //       (Wait: no OR-bus! p1 opens g1, while j1 jams g1 FIRST so you can enter Chamber 1 to grab b1?
      //       Wait: if b1 is on p1 opening g1, you STILL don't need to reuse j1 unless g2 is ALSO needed!)
      //    YES!! Look at that CLASSIC puzzle:
      //    - Chamber 0 (left): Jammer j1, PressurePlate p1 (opens g1 at (4, 1))
      //    - Chamber 1 (middle, behind g1): Crate b1!
      //    - Chamber 2 (right, behind g2 at (7, 3) wired to unreachable p2): Exit X!
      //    - Wall blocks j1 from seeing g2 from Chamber 0 -> j1 MUST be carried through g1 into Chamber 1!
      //    Solution:
      //    1. PICK_UP(j1), PLACE(j1 jamming g1) -> g1 opens!
      //    2. Enter Chamber 1, PICK_UP(b1), carry b1 back to Chamber 0, PLACE(b1 on p1) -> p1 NOW holds g1 open!
      //    3. PICK_UP(j1) [DISCONNECTS j1 -> g1!], carry j1 through p1-opened g1 into Chamber 1,
      //       PLACE(j1 jamming g2) [REUSE #2 of j1!] -> g2 opens -> REACH_EXIT!
      final level = LevelCodec.fromJson({
        'id': 'jammer_reuse_disconnect',
        'width': 10,
        'height': 6,
        'rows': [
          '##########',
          '#...G...##',
          '#...#P.#.#',
          '#...#..GX#',
          '#...#..#P#',
          '##########',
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
            'pos': {'x': 8, 'y': 4},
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
            'pos': {'x': 7, 'y': 3},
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
            'pos': {'x': 5, 'y': 4}
          },
        ],
      });

      final spec = LevelSpec(
        id: 'reuse_disc_spec',
        world: 3,
        width: 10,
        height: 6,
        minMacroSteps: 5,
        maxMacroSteps: 9,
        requirements: NecessityRequirements(
          allEntitiesMandatory: false,
          mustUseJammer: true,
          mustReuse: const [ReuseRequirement(target: 'jammer', minTimes: 2)],
          mustDisconnect: const [
            DisconnectRequirement(source: 'jammer', target: 'g1'),
          ],
        ),
      );

      final report = NecessityVerifier.verify(level, spec);
      expect(report.solvable, isTrue);
      // Optimal solution is actually 7 steps:
      // 1. PICK_UP j1, 2. PLACE j1 on p1? WAIT A SECOND!
      // Let's check! Can j1 sit on p1 AND jam g2? No, wall (4,2)/(4,3)/(4,4) blocks p1 from g2!
      // Can j1 sit on p1 opening g1, grab b1, wait: you can't put b1 on p1 while j1 is on p1!
      // So: PICK_UP(j1) -> PLACE(j1 jamming g1) -> PICK_UP(b1) -> PLACE(b1 on p1)
      // -> PICK_UP(j1) -> PLACE(j1 jamming g2) -> REACH_EXIT = 7 macro steps!
      expect(report.optimalSteps, equals(7));
      expect(report.passed, isTrue, reason: '${report.failures}');
    });

    test(
        'must_use_converter and must_switch_color verified on ColorConverter puzzle',
        () {
      final level = LevelCodec.fromJson({
        'id': 'conv_verify',
        'width': 9,
        'height': 5,
        'rows': [
          '#########',
          '#E..#..R#',
          '#...W...#',
          '#...G..X#',
          '#########',
        ],
        'player': {'x': 1, 'y': 2},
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
            'pos': {'x': 7, 'y': 1},
            'color': 'blue',
            'badge': 'diamond'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 4, 'y': 3},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'v1',
            'kind': 'colorConverter',
            'pos': {'x': 1, 'y': 3}
          },
        ],
      });

      final spec = LevelSpec(
        id: 'conv_spec',
        world: 4,
        width: 9,
        height: 5,
        minMacroSteps: 3,
        maxMacroSteps: 6,
        requirements: NecessityRequirements(
          allEntitiesMandatory: true,
          mustUseConverter: true,
          mustSwitchColor: true,
        ),
      );

      final report = NecessityVerifier.verify(level, spec);
      expect(report.passed, isTrue, reason: '${report.failures}');
    });

    test(
        'must_occlude_beam_with_crate and must_traverse_barrier_empty verified',
        () {
      final level = LevelCodec.fromJson({
        'id': 'crate_barrier_verify',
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
      });

      final spec = LevelSpec(
        id: 'w3_verify',
        world: 3,
        width: 11,
        height: 5,
        minMacroSteps: 3,
        maxMacroSteps: 7,
        requirements: NecessityRequirements(
          allEntitiesMandatory: false,
          mustOccludeBeamWithCrate: true,
          mustTraverseBarrierEmpty: true,
        ),
      );

      final report = NecessityVerifier.verify(level, spec);
      expect(report.passed, isTrue, reason: '${report.failures}');

      // Strict `mandatory_item_barriers` test:
      // Ch0 has Crate b1 and Emitter e1; Divider 1 has Gate g_side(r1) and ItemBarrier I;
      // Ch1 has Connector c1, Receiver r1, and PressurePlate p1 (walled off from e1);
      // Strict `mandatory_item_barriers` + `all_entities_mandatory` 7-step puzzle:
      // Ch0 has Crate b1 and Red Emitter e1; Divider 1 has Gate g_side(r_side) and ItemBarrier I;
      // Ch1 has Connector c1, r_side (top), r_exit (bottom, separated by wall so c1 can't hit both
      // from one tile while seeing e1), and PressurePlate p1; Divider 2 has DualColor g_exit(r_exit, p1).
      // Optimal 7-step solution:
      // 1-2. Cross I empty-handed, place c1 lighting r_side (opens g_side).
      // 3-4. Bring Crate b1 through g_side onto p1.
      // 5-6. Move c1 to light r_exit (DualColor g_exit opens).
      // 7.   Reach Exit!
      // Bypassing I -> Floor or g_side -> Floor collapses L* from 7 -> 5!
      final strictDetour = LevelCodec.fromJson({
        'id': 'strict_barrier_detour',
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
      });
      final strictSpec = LevelSpec(
        id: 'strict_barrier_spec',
        world: 3,
        width: 12,
        height: 7,
        minMacroSteps: 7,
        maxMacroSteps: 9,
        requirements: NecessityRequirements(
          allEntitiesMandatory: true,
          mustTraverseBarrierEmpty: true,
        ),
      );
      final strictReport = NecessityVerifier.verify(strictDetour, strictSpec);
      expect(strictReport.passed, isTrue, reason: '${strictReport.failures}');
    });
  });
}
