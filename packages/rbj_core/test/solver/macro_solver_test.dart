import 'package:rbj_core/rbj_core.dart';
import 'package:test/test.dart';

void main() {
  group('MacroSolver — All 4 Worlds Reference Puzzles & Replay Validation', () {
    test('World 1: Route Red laser diagonally through Window to open Exit Gate',
        () {
      final level = LevelCodec.fromJson({
        'id': 'w1_window_diag',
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

      final pruned = MacroSolver.solve(level);
      final unpruned = MacroSolver.solve(
        level,
        options: const SolverOptions(usePlacementEquivalencePruning: false),
      );

      expect(pruned.solvable, isTrue);
      expect(pruned.optimalSteps, equals(3)); // PICK_UP -> PLACE -> REACH_EXIT
      expect(pruned.optimalSteps, equals(unpruned.optimalSteps));
      expect(pruned.exploredStates, lessThanOrEqualTo(unpruned.exploredStates));

      final micro = MacroSolver.reconstructMicroSteps(level, pruned.actions);
      expect(micro.last, isA<WalkMicroStep>());
      expect((micro.last as WalkMicroStep).toPos, equals(level.exitPos));
    });

    test(
        'World 2: Jam interfering Emitter so Red beam reaches Receiver and opens Exit',
        () {
      // Wall/Window divider at x=4 seals Exit chamber behind Gate g1 at (4, 4).
      // Blue emitter e_blue is pre-wired to r_blue, cutting c1 -> r_red!
      // Player must pick up Jammer j1 and aim it at e_blue (or g1) to reach Exit!
      final level = LevelCodec.fromJson({
        'id': 'w2_jam_interferer',
        'width': 9,
        'height': 7,
        'rows': [
          '#########',
          '####E####',
          '#...W...#',
          '#E..W..R#',
          '#...G..X#',
          '####R####',
          '#########',
        ],
        'player': {'x': 1, 'y': 2},
        'emitters': [
          {
            'id': 'e_red',
            'pos': {'x': 1, 'y': 3},
            'color': 'red'
          },
          {
            'id': 'e_blue',
            'pos': {'x': 4, 'y': 1},
            'color': 'blue',
            'fixedTargets': ['r_blue'],
          },
        ],
        'receivers': [
          {
            'id': 'r_red',
            'pos': {'x': 7, 'y': 3},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'r_blue',
            'pos': {'x': 4, 'y': 5},
            'color': 'blue',
            'badge': 'triangle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 4, 'y': 4},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r_red',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 2, 'y': 2},
            'links': ['e_red', 'r_red'],
          },
          {
            'id': 'j1',
            'kind': 'jammer',
            'pos': {'x': 2, 'y': 4}
          },
        ],
      });

      // Initially e_blue -> r_blue cuts c1 -> r_red!
      final initEq = BoardEvaluator.evaluate(level, BoardState.initial(level));
      expect(initEq.isReceiverActive('r_red'), isFalse);
      expect(initEq.isGateOpen('g1'), isFalse);

      // Put player at (1, 4) so they can freely reach j1 without picking up c1.
      final startState = BoardState.initial(level).copyWith(
        playerPos: const GridPos(1, 4),
      );
      final res = MacroSolver.solve(level, initialState: startState);
      expect(res.solvable, isTrue);
      expect(res.optimalSteps,
          equals(3)); // PICK_UP(j1) -> PLACE(j1) -> REACH_EXIT

      final micro = MacroSolver.reconstructMicroSteps(
        level,
        res.actions,
        initialState: startState,
      );
      expect((micro.last as WalkMicroStep).toPos, equals(level.exitPos));
    });

    test(
        'World 3: Item Barrier + Pressure Plate + Crate blocking beam to Inverted Gate',
        () {
      // Room divided by vertical Item Barrier wall at x=4:
      // Left chamber has a Crate b1 and an active Red Emitter shooting into r1
      // (which keeps Inverted Gate g1 CLOSED!).
      // Player must place Crate b1 in the beam to open g1, OR walk empty-handed
      // across Item Barrier to Exit (Exit is behind g1, which is behind Item Barrier!).
      final level = LevelCodec.fromJson({
        'id': 'w3_crate_occlude_barrier',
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

      final pruned = MacroSolver.solve(level);
      final unpruned = MacroSolver.solve(
        level,
        options: const SolverOptions(usePlacementEquivalencePruning: false),
      );
      expect(pruned.solvable, isTrue);
      expect(pruned.optimalSteps,
          equals(3)); // PICK_UP(b1) -> PLACE(b1 in beam) -> REACH_EXIT
      expect(pruned.optimalSteps, equals(unpruned.optimalSteps));

      final micro = MacroSolver.reconstructMicroSteps(level, pruned.actions);
      expect((micro.last as WalkMicroStep).toPos, equals(level.exitPos));
    });

    test(
        'World 4: Color Converter + Dual-Color Gate + Red & Blue non-crossing routing',
        () {
      // Only a Red Emitter exists! Dual-Color Gate g1 requires BOTH Red (r_red)
      // AND Blue (r_blue). Player has 1 Connector (c1) and 1 Color Converter (v1).
      final level = LevelCodec.fromJson({
        'id': 'w4_converter_dual_gate',
        'width': 11,
        'height': 7,
        'rows': [
          '###########',
          '#E....#..R#',
          '#.....W...#',
          '#.....#G#X#',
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
            'pos': {'x': 7, 'y': 3},
            'kind': 'dualColor',
            'orientation': 'horizontal',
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
      });

      // Wait: g1 is at (7,3) flanked by Walls (6,3) and (8,3), so Gate connects
      // (7,2) to (7,4), while Exit is at (9,3) inside right room! Let's put Wall
      // at x=6 everywhere except Windows (6,2)/(6,4) and Gate (6,3) leading into Exit!
      final cleanW4 = LevelCodec.fromJson({
        'id': 'w4_converter_dual_gate',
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
      });

      final res = MacroSolver.solve(cleanW4);
      expect(res.solvable, isTrue);
      // Must pick up & place both c1 (routing Red) and v1 (converting Red->Blue): 5 macro steps!
      expect(res.optimalSteps, equals(5));
      expect(res.elapsedMicros,
          lessThan(2000000)); // Well under 2s (typically ~10-50ms)

      final micro = MacroSolver.reconstructMicroSteps(cleanW4, res.actions);
      expect((micro.last as WalkMicroStep).toPos, equals(cleanW4.exitPos));
      expect(level.width, equals(11));
    });
  });

  group(
      'MacroSolver — Invariance, Pruning Soundness & Phase 3 Counterfactual Hook',
      () {
    test(
        'Shuffling internal entity order produces identical equilibrium and optimalSteps',
        () {
      LevelDefinition buildWithOrder(bool reversed) {
        final emitters = [
          {
            'id': 'e1',
            'pos': {'x': 1, 'y': 1},
            'color': 'red'
          },
          {
            'id': 'e2',
            'pos': {'x': 1, 'y': 5},
            'color': 'blue'
          },
        ];
        final receivers = [
          {
            'id': 'r1',
            'pos': {'x': 7, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
          {
            'id': 'r2',
            'pos': {'x': 7, 'y': 5},
            'color': 'blue',
            'badge': 'square'
          },
        ];
        final items = [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 2, 'y': 2}
          },
          {
            'id': 'c2',
            'kind': 'connector',
            'pos': {'x': 2, 'y': 4}
          },
        ];
        return LevelCodec.fromJson({
          'id': 'perm_test',
          'width': 9,
          'height': 7,
          'rows': [
            '#########',
            '#E..#..R#',
            '#...W...#',
            '#...G..X#',
            '#...W...#',
            '#E..#..R#',
            '#########',
          ],
          'player': {'x': 1, 'y': 3},
          'emitters': reversed ? emitters.reversed.toList() : emitters,
          'receivers': reversed ? receivers.reversed.toList() : receivers,
          'gates': [
            {
              'id': 'g1',
              'pos': {'x': 4, 'y': 3},
              'kind': 'dualColor',
              'orientation': 'vertical',
              'primarySource': 'r1',
              'secondarySource': 'r2',
            },
          ],
          'items': reversed ? items.reversed.toList() : items,
        });
      }

      final lvlA = buildWithOrder(false);
      final lvlB = buildWithOrder(true);
      final resA = MacroSolver.solve(lvlA);
      final resB = MacroSolver.solve(lvlB);

      expect(resA.solvable, isTrue);
      expect(resB.solvable, isTrue);
      expect(resA.optimalSteps, equals(resB.optimalSteps));
      expect(resA.exploredStates, equals(resB.exploredStates));
    });

    test(
        'Pruning preserves North-vs-South non-crossing routing AND proves Jordan-Curve crossed layout unsolvable',
        () {
      // Solvable non-crossing routing around a central pillar:
      // Red E(1,1)->R(6,1) routes North over pillar (3,3)/(4,3);
      // Blue E(1,5)->R(6,5) routes South under pillar (3,3)/(4,3)!
      // Putting c1 on the wrong side blocks Blue; half-plane pruning keeps both sides!
      final solvable = LevelCodec.fromJson({
        'id': 'open_non_crossing_solvable',
        'width': 10,
        'height': 7,
        'rows': [
          '##########',
          '#E..#.R###',
          '#.......##',
          '#..##..GX#',
          '#.......##',
          '#E..#.R###',
          '##########',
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
            'pos': {'x': 7, 'y': 3},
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
      });

      final resSolvable = MacroSolver.solve(solvable);
      expect(resSolvable.solvable, isTrue);
      expect(resSolvable.optimalSteps, equals(5));
      expect(resSolvable.elapsedMicros, lessThan(2000000));
      final micro =
          MacroSolver.reconstructMicroSteps(solvable, resSolvable.actions);
      expect((micro.last as WalkMicroStep).toPos, equals(solvable.exitPos));

      // Mathematically UNSOLVABLE by Jordan Curve Theorem:
      // er=(1,1) -> rr=(6,5) diagonally crosses eb=(1,5) -> rb=(6,1) inside a planar room!
      final jordanUnsolvable = LevelCodec.fromJson({
        'id': 'jordan_unsolvable',
        'width': 10,
        'height': 7,
        'rows': [
          '##########',
          '#E....R###',
          '#.......##',
          '#......GX#',
          '#.......##',
          '#E....R###',
          '##########',
        ],
        'player': {'x': 2, 'y': 3},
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
            'id': 'rb',
            'pos': {'x': 6, 'y': 1},
            'color': 'blue',
            'badge': 'triangle'
          },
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
            'pos': {'x': 7, 'y': 3},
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
      });

      final resUnsolvable = MacroSolver.solve(
        jordanUnsolvable,
        options: const SolverOptions(maxMacroSteps: 5),
      );
      expect(resUnsolvable.solvable, isFalse);
      expect(resUnsolvable.hitStateLimit, isFalse);
    });

    test(
        'Phase 3 transitionFilter counterfactual hook proves mandatory tool use',
        () {
      final level = LevelCodec.fromJson({
        'id': 'counterfactual_hook',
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

      // Pass 1: unrestricted -> solvable in 3 steps.
      final pass1 = MacroSolver.solve(level);
      expect(pass1.solvable, isTrue);

      // Pass 2: forbid picking up c1 -> strictly unsolvable (proves c1 is mandatory!).
      final pass2 = MacroSolver.solve(
        level,
        options: SolverOptions(
          preserveItemIdsInStateKey: true,
          transitionFilter: (_, __, action, ___, ____) {
            if (action is PickUpMacroAction && action.itemId == 'c1') {
              return false;
            }
            return true;
          },
        ),
      );
      expect(pass2.solvable, isFalse);
    });

    test(
        'Multi-stage stand-side puzzle: must step through Gate before lifting Plate weight, then reuse Crate',
        () {
      // Chamber 1 (left) and Chamber 2 (right) are separated by Wall + Standard Gate g1 at (4, 2)
      // controlled by Pressure Plate p1 at (3, 2) (adjacent to g1!).
      // Wait: if Crate b1 starts on p1 at (3, 2), g1 is Open!
      // The player starts in Chamber 1 at (1, 2). If they pick up b1 from the LEFT side (2, 2),
      // g1 shuts and traps them in Chamber 1!
      // Instead, they must walk through open g1 into Chamber 2, stand on p1's RIGHT/wait—
      // (4, 2) IS g1 (so standing ON g1 to pick up b1 is rejected by self-trap guard!),
      // so place p1 at (4, 1) accessible from BOTH (3, 1) left AND (5, 1) right across a
      // central divider at x=4 (`(4,1) = P`, `(4,2) = G1`, `(4,3) = #`)!
      // Wait: if `(4, 1)` is P with a Crate on it, you CANNOT walk through `(4, 1)` while the Crate
      // is on it! So:
      // 1. Walk through Open g1 at (4, 2) into Chamber 2 (right)!
      // 2. Stand at (5, 1) (RIGHT side of Plate (4, 1)!) and PICK_UP Crate b1 -> g1 slams shut behind you,
      //    leaving you in Chamber 2 WITH the Crate!
      // 3. PLACE Crate b1 onto Pressure Plate p2 at (7, 3) in Chamber 2 -> opens Exit Gate g2 at (8, 2) -> REACH_EXIT!
      final level = LevelCodec.fromJson({
        'id': 'w3_stand_side_reuse',
        'name': 'Which Side of the Plate?',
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
      });

      final pruned = MacroSolver.solve(level);
      final unpruned = MacroSolver.solve(
        level,
        options: const SolverOptions(usePlacementEquivalencePruning: false),
      );
      expect(pruned.solvable, isTrue);
      expect(
          pruned.optimalSteps,
          equals(
              3)); // PICK_UP(from right side (5,1)) -> PLACE(on p2) -> REACH_EXIT
      expect(pruned.optimalSteps, equals(unpruned.optimalSteps));
      // Verify the solver explicitly stood on the right side (5, 1) to pick up b1!
      final firstAction = pruned.actions.first as PickUpMacroAction;
      expect(firstAction.standPos, equals(const GridPos(5, 1)));

      final micro = MacroSolver.reconstructMicroSteps(level, pruned.actions);
      expect((micro.last as WalkMicroStep).toPos, equals(level.exitPos));
    });
  });
}
