import 'package:rbj_core/rbj_core.dart';
import 'package:test/test.dart';

LevelDefinition _makeLevel(
  List<String> rows, {
  List<EmitterDef> emitters = const [],
  List<ReceiverDef> receivers = const [],
  List<PressurePlateDef> plates = const [],
  List<GateDef> gates = const [],
  GridPos player = const GridPos(1, 1),
  List<PlacedItem> items = const [],
  HeldItem? heldItem,
}) {
  return LevelCodec.fromJson({
    'id': 'matrix_test',
    'width': rows.first.length,
    'height': rows.length,
    'rows': rows,
    'player': player.toJson(),
    'emitters': [
      for (final e in emitters)
        {
          'id': e.id,
          'pos': e.pos.toJson(),
          'color': e.color.name,
          'fixedTargets': e.fixedTargetIds.toList(),
        },
    ],
    'receivers': [
      for (final r in receivers)
        {
          'id': r.id,
          'pos': r.pos.toJson(),
          'color': r.color.name,
          'badge': r.badge.name,
        },
    ],
    'pressurePlates': [
      for (final p in plates)
        {
          'id': p.id,
          'pos': p.pos.toJson(),
          'badge': p.badge.name,
        },
    ],
    'gates': [
      for (final g in gates)
        {
          'id': g.id,
          'pos': g.pos.toJson(),
          'kind': g.kind.name,
          'orientation': g.orientation.name,
          'primarySource': g.primarySourceId,
          if (g.secondarySourceId != null)
            'secondarySource': g.secondarySourceId,
        },
    ],
    'items': [
      for (final item in items)
        {
          'id': item.id,
          'kind': item.kind.name,
          'pos': item.pos.toJson(),
          'links': item.linkedTargetIds.toList(),
          if (item.jamTargetId != null) 'jamTarget': item.jamTargetId,
        },
    ],
    if (heldItem != null)
      'heldItem': {
        'id': heldItem.id,
        'kind': heldItem.kind.name,
        'links': heldItem.retainedLinks.toList(),
        if (heldItem.retainedJamTarget != null)
          'jamTarget': heldItem.retainedJamTarget,
      },
  });
}

void main() {
  group('Interaction Matrix — Movement, Barriers, Placement & Plates', () {
    test(
        'ItemBarrier allows empty-handed walk, blocks carrying walk, disallows placement',
        () {
      final level = _makeLevel(
        [
          '#######',
          '#..I.X#',
          '#######',
        ],
        player: const GridPos(2, 1),
        items: [
          PlacedItem(id: 'b1', kind: ToolKind.crate, pos: const GridPos(1, 1)),
        ],
      );

      // Empty-handed can step into ItemBarrier at (3, 1).
      final emptyWalk = GameRules.stepCardinal(
        level,
        BoardState.initial(level),
        Direction.east,
      );
      expect(emptyWalk.isOk, isTrue);
      expect(emptyWalk.state!.playerPos, equals(const GridPos(3, 1)));

      // Pick up Crate at (1, 1), then stepping east into ItemBarrier must fail.
      final picked = GameRules.pickUp(
        level,
        BoardState.initial(level),
        const GridPos(1, 1),
      );
      expect(picked.isOk, isTrue);
      final carryWalk = GameRules.stepCardinal(
        level,
        picked.state!,
        Direction.east,
      );
      expect(carryWalk.isOk, isFalse);

      // Placing Crate ONTO ItemBarrier (3, 1) must be rejected (anti-smuggling).
      final placeOnBarrier = GameRules.place(
        level,
        picked.state!,
        const GridPos(3, 1),
      );
      expect(placeOnBarrier.isOk, isFalse);
    });

    test(
        'Disallows placing items onto Gate doorways, Exit, Wall, Window, Emitter, Receiver',
        () {
      final level = _makeLevel(
        [
          '#########',
          '#..G.X.E#',
          '#..W.P.R#',
          '#########',
        ],
        emitters: [
          EmitterDef(id: 'e1', pos: const GridPos(7, 1), color: LaserColor.red),
        ],
        receivers: const [
          ReceiverDef(
            id: 'r1',
            pos: GridPos(7, 2),
            color: LaserColor.red,
            badge: BadgeShape.circle,
          ),
        ],
        plates: const [
          PressurePlateDef(
              id: 'p1', pos: GridPos(5, 2), badge: BadgeShape.triangle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(3, 1),
            kind: GateKind.inverted,
            orientation: GateOrientation.vertical,
            primarySourceId: 'p1',
          ),
        ],
        player: const GridPos(2, 1),
        heldItem: HeldItem(id: 'b1', kind: ToolKind.crate),
      );

      final start = BoardState.initial(level);
      // Gate (3,1) is Open (Inverted), yet placement inside Gate doorway is disallowed.
      expect(GameRules.place(level, start, const GridPos(3, 1)).isOk, isFalse);
      // Wall (2,0) disallowed.
      expect(GameRules.place(level, start, const GridPos(2, 0)).isOk, isFalse);
      // Floor (1,1) allowed.
      expect(GameRules.place(level, start, const GridPos(1, 1)).isOk, isTrue);
      // Window (3,2) from (2,2) disallowed.
      final at22 = start.copyWith(playerPos: const GridPos(2, 2));
      expect(GameRules.place(level, at22, const GridPos(3, 2)).isOk, isFalse);
      // Exit (5,1) from (4,1) disallowed.
      final at41 = start.copyWith(playerPos: const GridPos(4, 1));
      expect(GameRules.place(level, at41, const GridPos(5, 1)).isOk, isFalse);
      // PressurePlate (5,2) from (4,2) allowed!
      final at42 = start.copyWith(playerPos: const GridPos(4, 2));
      expect(GameRules.place(level, at42, const GridPos(5, 2)).isOk, isTrue);
    });

    test(
        'Player standing on empty PressurePlate activates Gate live and never traps on Inverted Gate',
        () {
      final level = _makeLevel(
        [
          '#######',
          '#.P.G.X',
          '#######',
        ],
        plates: const [
          PressurePlateDef(
              id: 'p1', pos: GridPos(2, 1), badge: BadgeShape.circle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(4, 1),
            kind: GateKind.standard,
            orientation: GateOrientation.vertical,
            primarySourceId: 'p1',
          ),
        ],
        player: const GridPos(1, 1),
      );

      final s0 = BoardState.initial(level);
      expect(
        BoardEvaluator.evaluate(level, s0, includePlayerPlatePress: true)
            .isGateOpen('g1'),
        isFalse,
      );

      // Step east onto Pressure Plate (2, 1): Gate g1 opens live!
      final onPlate = GameRules.stepCardinal(level, s0, Direction.east);
      expect(onPlate.isOk, isTrue);
      expect(onPlate.equilibrium!.isPlateActive('p1'), isTrue);
      expect(onPlate.equilibrium!.isGateOpen('g1'), isTrue);

      // Solver evaluation ignores player body on plate (`includePlayerPlatePress: false`).
      expect(
        BoardEvaluator.evaluate(level, onPlate.state!).isGateOpen('g1'),
        isFalse,
      );

      // Step east off plate -> Gate immediately closes.
      final offPlate =
          GameRules.stepCardinal(level, onPlate.state!, Direction.east);
      expect(offPlate.isOk, isTrue);
      expect(offPlate.equilibrium!.isGateOpen('g1'), isFalse);

      // Adjacent Inverted Gate next to its own Plate: stepping OFF plate onto Gate re-opens Gate cleanly!
      final invLevel = _makeLevel(
        [
          '######',
          '#.PGX#',
          '######',
        ],
        plates: const [
          PressurePlateDef(
              id: 'p1', pos: GridPos(2, 1), badge: BadgeShape.circle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(3, 1),
            kind: GateKind.inverted,
            orientation: GateOrientation.vertical,
            primarySourceId: 'p1',
          ),
        ],
        player: const GridPos(2, 1),
      );
      final invStart = BoardState.initial(invLevel);
      expect(
        BoardEvaluator.evaluate(invLevel, invStart,
                includePlayerPlatePress: true)
            .isGateOpen('g1'),
        isFalse,
      );
      // Stepping east off P onto G lifts foot off P, opening G so step succeeds!
      final stepThrough =
          GameRules.stepCardinal(invLevel, invStart, Direction.east);
      expect(stepThrough.isOk, isTrue);
      expect(stepThrough.state!.playerPos, equals(const GridPos(3, 1)));
    });

    test(
        'Self-trap guard rejects picking up item while standing inside Gate doorway that closes',
        () {
      final level = _makeLevel(
        [
          '#######',
          '#.PG.X#',
          '#######',
        ],
        plates: const [
          PressurePlateDef(
              id: 'p1', pos: GridPos(2, 1), badge: BadgeShape.circle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(3, 1),
            kind: GateKind.standard,
            orientation: GateOrientation.vertical,
            primarySourceId: 'p1',
          ),
        ],
        player: const GridPos(3, 1), // Standing inside open Gate g1!
        items: [
          PlacedItem(id: 'b1', kind: ToolKind.crate, pos: const GridPos(2, 1)),
        ],
      );

      final res = GameRules.pickUp(
        level,
        BoardState.initial(level),
        const GridPos(2, 1),
      );
      expect(res.isOk, isFalse);
    });

    test('Player body is transparent to laser beams', () {
      final level = _makeLevel(
        [
          '#######',
          '#E...R#',
          '#....X#',
          '#######',
        ],
        emitters: [
          EmitterDef(
            id: 'e1',
            pos: const GridPos(1, 1),
            color: LaserColor.red,
            fixedTargetIds: const {'r1'},
          ),
        ],
        receivers: const [
          ReceiverDef(
            id: 'r1',
            pos: GridPos(5, 1),
            color: LaserColor.red,
            badge: BadgeShape.circle,
          ),
        ],
        player: const GridPos(3, 1), // Standing directly in the laser path!
      );

      final eq = BoardEvaluator.evaluate(
        level,
        BoardState.initial(level),
        includePlayerPlatePress: true,
      );
      expect(eq.isReceiverActive('r1'), isTrue);
    });
  });

  group('Interaction Matrix — Beams, Crossings, Hops & Converters', () {
    test(
        'Opposite-color (Red x Blue) and Same-color (Red x Red) crossings stop BOTH beams',
        () {
      for (final secondColor in [LaserColor.blue, LaserColor.red]) {
        final level = _makeLevel(
          [
            '#######',
            '###E###',
            '#..X..#',
            '#E...R#',
            '#.....#',
            '###R###',
            '#######',
          ],
          emitters: [
            EmitterDef(
              id: 'e1',
              pos: const GridPos(1, 3),
              color: LaserColor.red,
              fixedTargetIds: const {'r1'},
            ),
            EmitterDef(
              id: 'e2',
              pos: const GridPos(3, 1),
              color: secondColor,
              fixedTargetIds: const {'r2'},
            ),
          ],
          receivers: [
            const ReceiverDef(
              id: 'r1',
              pos: GridPos(5, 3),
              color: LaserColor.red,
              badge: BadgeShape.circle,
            ),
            ReceiverDef(
              id: 'r2',
              pos: const GridPos(3, 5),
              color: secondColor,
              badge: BadgeShape.triangle,
            ),
          ],
          player: const GridPos(1, 4),
        );

        final eq = BoardEvaluator.evaluate(level, BoardState.initial(level));
        expect(eq.isReceiverActive('r1'), isFalse);
        expect(eq.isReceiverActive('r2'), isFalse);
        expect(eq.laserSegments, hasLength(2));
        for (final seg in eq.laserSegments) {
          expect(seg.cutByCrossing, isTrue);
          expect(seg.end.x, closeTo(3.5, 1e-6));
          expect(seg.end.y, closeTo(3.5, 1e-6));
        }
      }
    });

    test(
        '3-beam cascade: distant Ray 1 cuts Ray 2 upstream, freeing Ray 3 cleanly',
        () {
      // Ray 1: (1, 2) -> (11, 2) horizontal Red (distance 9 to crossing at x=10.5, y=2.5).
      // Ray 2: (10, 1) -> (10, 7) vertical Blue (distance 1 to crossing with Ray 1 at y=2.5;
      //        would cross Ray 3 at y=6.5, distance 5).
      // Ray 3: (9, 6) -> (11, 6) horizontal Red (crosses Ray 2's path at x=10.5, y=6.5).
      final level = _makeLevel(
        [
          '#############',
          '#.........E.#',
          '#E.........R#',
          '#...........#',
          '#...........#',
          '#...........#',
          '#..X.....E.R#',
          '#.........R.#',
          '#############',
        ],
        emitters: [
          EmitterDef(
            id: 'e1',
            pos: const GridPos(1, 2),
            color: LaserColor.red,
            fixedTargetIds: const {'r1'},
          ),
          EmitterDef(
            id: 'e2',
            pos: const GridPos(10, 1),
            color: LaserColor.blue,
            fixedTargetIds: const {'r2'},
          ),
          EmitterDef(
            id: 'e3',
            pos: const GridPos(9, 6),
            color: LaserColor.red,
            fixedTargetIds: const {'r3'},
          ),
        ],
        receivers: const [
          ReceiverDef(
              id: 'r1',
              pos: GridPos(11, 2),
              color: LaserColor.red,
              badge: BadgeShape.circle),
          ReceiverDef(
              id: 'r2',
              pos: GridPos(10, 7),
              color: LaserColor.blue,
              badge: BadgeShape.triangle),
          ReceiverDef(
              id: 'r3',
              pos: GridPos(11, 6),
              color: LaserColor.red,
              badge: BadgeShape.square),
        ],
        player: const GridPos(1, 6),
      );

      final eq = BoardEvaluator.evaluate(level, BoardState.initial(level));
      // Ray 1 & Ray 2 cancel each other at (10.5, 2.5); Ray 3 reaches r3 unobstructed!
      expect(eq.isReceiverActive('r1'), isFalse);
      expect(eq.isReceiverActive('r2'), isFalse);
      expect(eq.isReceiverActive('r3'), isTrue);
    });

    test(
        'Hop-count priority: odd chain neutralizes middle crystal; even chain clashes at midpoint',
        () {
      // Odd chain (3 connectors): E_R -- c1 -- c2 -- c3 -- E_B
      // c1 = Red@1, c3 = Blue@1, c2 = Neutralized (equal hop 1 tie).
      final oddLevel = _makeLevel(
        [
          '###########',
          '#E.......E#',
          '#....R...X#',
          '###########',
        ],
        emitters: [
          EmitterDef(id: 'er', pos: const GridPos(1, 1), color: LaserColor.red),
          EmitterDef(
              id: 'eb', pos: const GridPos(9, 1), color: LaserColor.blue),
        ],
        receivers: const [
          ReceiverDef(
              id: 'rr',
              pos: GridPos(5, 2),
              color: LaserColor.red,
              badge: BadgeShape.circle),
        ],
        player: const GridPos(1, 2),
        items: [
          PlacedItem(
              id: 'c1',
              kind: ToolKind.connector,
              pos: const GridPos(3, 1),
              linkedTargetIds: const {'er', 'c2'}),
          PlacedItem(
              id: 'c2',
              kind: ToolKind.connector,
              pos: const GridPos(5, 1),
              linkedTargetIds: const {'c1', 'c3', 'rr'}),
          PlacedItem(
              id: 'c3',
              kind: ToolKind.connector,
              pos: const GridPos(7, 1),
              linkedTargetIds: const {'eb', 'c2'}),
        ],
      );

      final oddEq =
          BoardEvaluator.evaluate(oddLevel, BoardState.initial(oddLevel));
      expect(oddEq.nodeOutputs['c1'],
          equals(const NodeLaserOutput.active(LaserColor.red, 1)));
      expect(oddEq.nodeOutputs['c3'],
          equals(const NodeLaserOutput.active(LaserColor.blue, 1)));
      expect(
          oddEq.nodeOutputs['c2'], equals(const NodeLaserOutput.neutralized()));
      expect(oddEq.isReceiverActive('rr'), isFalse);

      // Asymmetric chain: E_R -- c2 -- c3 -- c4 -- E_B
      // c2 receives Red@0 (from E_R) and Blue@2 (from c3) => Red wins! c2 = Red@1!
      // c3 receives Red@1 (from c2) and Blue@1 (from c4) => c3 Neutralized!
      final asymLevel = _makeLevel(
        [
          '###########',
          '#E.......E#',
          '#...R....X#',
          '###########',
        ],
        emitters: [
          EmitterDef(id: 'er', pos: const GridPos(1, 1), color: LaserColor.red),
          EmitterDef(
              id: 'eb', pos: const GridPos(9, 1), color: LaserColor.blue),
        ],
        receivers: const [
          ReceiverDef(
              id: 'rr',
              pos: GridPos(4, 2),
              color: LaserColor.red,
              badge: BadgeShape.circle),
        ],
        player: const GridPos(1, 2),
        items: [
          PlacedItem(
              id: 'c2',
              kind: ToolKind.connector,
              pos: const GridPos(3, 1),
              linkedTargetIds: const {'er', 'c3', 'rr'}),
          PlacedItem(
              id: 'c3',
              kind: ToolKind.connector,
              pos: const GridPos(5, 1),
              linkedTargetIds: const {'c2', 'c4'}),
          PlacedItem(
              id: 'c4',
              kind: ToolKind.connector,
              pos: const GridPos(7, 1),
              linkedTargetIds: const {'eb', 'c3'}),
        ],
      );
      final asymEq =
          BoardEvaluator.evaluate(asymLevel, BoardState.initial(asymLevel));
      expect(asymEq.nodeOutputs['c2'],
          equals(const NodeLaserOutput.active(LaserColor.red, 1)));
      expect(asymEq.nodeOutputs['c3'],
          equals(const NodeLaserOutput.neutralized()));
      expect(asymEq.nodeOutputs['c4'],
          equals(const NodeLaserOutput.active(LaserColor.blue, 1)));
      expect(asymEq.isReceiverActive('rr'), isTrue);

      // Even chain (2 connectors): E_R -- c1 -- c2 -- E_B
      // c1 = Red@1, c2 = Blue@1, midpoint clash halfway between (3.5, 1.5) and (7.5, 1.5) = (5.5, 1.5)!
      final evenLevel = _makeLevel(
        [
          '###########',
          '#E.......E#',
          '#........X#',
          '###########',
        ],
        emitters: [
          EmitterDef(id: 'er', pos: const GridPos(1, 1), color: LaserColor.red),
          EmitterDef(
              id: 'eb', pos: const GridPos(9, 1), color: LaserColor.blue),
        ],
        player: const GridPos(1, 2),
        items: [
          PlacedItem(
              id: 'c1',
              kind: ToolKind.connector,
              pos: const GridPos(3, 1),
              linkedTargetIds: const {'er', 'c2'}),
          PlacedItem(
              id: 'c2',
              kind: ToolKind.connector,
              pos: const GridPos(7, 1),
              linkedTargetIds: const {'eb', 'c1'}),
        ],
      );
      final evenEq =
          BoardEvaluator.evaluate(evenLevel, BoardState.initial(evenLevel));
      expect(evenEq.nodeOutputs['c1'],
          equals(const NodeLaserOutput.active(LaserColor.red, 1)));
      expect(evenEq.nodeOutputs['c2'],
          equals(const NodeLaserOutput.active(LaserColor.blue, 1)));
      final midSegs = evenEq.laserSegments
          .where((s) =>
              (s.fromId == 'c1' && s.toId == 'c2') ||
              (s.fromId == 'c2' && s.toId == 'c1'))
          .toList();
      expect(midSegs, hasLength(2));
      for (final s in midSegs) {
        expect(s.end.x, closeTo(5.5, 1e-6));
        expect(s.cutByCrossing, isTrue);
      }
    });

    test(
        'Color Converter flips Red <-> Blue and stays stable in self-feedback loop',
        () {
      final level = _makeLevel(
        [
          '#########',
          '#E.....R#',
          '#......X#',
          '#########',
        ],
        emitters: [
          EmitterDef(id: 'er', pos: const GridPos(1, 1), color: LaserColor.red),
        ],
        receivers: const [
          ReceiverDef(
              id: 'rb',
              pos: GridPos(7, 1),
              color: LaserColor.blue,
              badge: BadgeShape.circle),
        ],
        player: const GridPos(1, 2),
        items: [
          PlacedItem(
              id: 'c1',
              kind: ToolKind.connector,
              pos: const GridPos(3, 1),
              linkedTargetIds: const {'er', 'v1'}),
          PlacedItem(
              id: 'v1',
              kind: ToolKind.colorConverter,
              pos: const GridPos(5, 1),
              linkedTargetIds: const {'c1', 'rb'}),
        ],
      );

      final eq = BoardEvaluator.evaluate(level, BoardState.initial(level));
      expect(eq.hadCycleFault, isFalse);
      expect(eq.nodeOutputs['c1'],
          equals(const NodeLaserOutput.active(LaserColor.red, 1)));
      expect(eq.nodeOutputs['v1'],
          equals(const NodeLaserOutput.active(LaserColor.blue, 2)));
      expect(eq.isReceiverActive('rb'), isTrue);
    });

    test(
        'Disconnected connector loop immediately extinguishes when Emitter is jammed',
        () {
      final level = _makeLevel(
        [
          '#########',
          '#E.....R#',
          '#......X#',
          '#########',
        ],
        emitters: [
          EmitterDef(id: 'er', pos: const GridPos(1, 1), color: LaserColor.red),
        ],
        receivers: const [
          ReceiverDef(
              id: 'rr',
              pos: GridPos(7, 1),
              color: LaserColor.red,
              badge: BadgeShape.circle),
        ],
        player: const GridPos(1, 2),
        items: [
          PlacedItem(
              id: 'c1',
              kind: ToolKind.connector,
              pos: const GridPos(3, 1),
              linkedTargetIds: const {'er', 'c2'}),
          PlacedItem(
              id: 'c2',
              kind: ToolKind.connector,
              pos: const GridPos(5, 1),
              linkedTargetIds: const {'c1', 'rr'}),
          PlacedItem(
              id: 'j1',
              kind: ToolKind.jammer,
              pos: const GridPos(2, 2),
              jamTargetId: 'er'),
        ],
      );

      final eq = BoardEvaluator.evaluate(level, BoardState.initial(level));
      expect(eq.isJammed('er'), isTrue);
      expect(eq.nodeOutputs['er'], equals(const NodeLaserOutput.off()));
      expect(eq.nodeOutputs['c1'], equals(const NodeLaserOutput.off()));
      expect(eq.nodeOutputs['c2'], equals(const NodeLaserOutput.off()));
      expect(eq.isReceiverActive('rr'), isFalse);
    });

    test(
        'Self-cutting Inverted Gate enters FAULTED state; jamming it forces it stably Open',
        () {
      final level = _makeLevel(
        [
          '#######',
          '#E.G.R#',
          '#....X#',
          '#######',
        ],
        emitters: [
          EmitterDef(
            id: 'e1',
            pos: const GridPos(1, 1),
            color: LaserColor.red,
            fixedTargetIds: const {'r1'},
          ),
        ],
        receivers: const [
          ReceiverDef(
              id: 'r1',
              pos: GridPos(5, 1),
              color: LaserColor.red,
              badge: BadgeShape.circle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(3, 1),
            kind: GateKind.inverted,
            orientation: GateOrientation.vertical,
            primarySourceId: 'r1',
          ),
        ],
        player: const GridPos(1, 2),
      );

      final eqFault = BoardEvaluator.evaluate(level, BoardState.initial(level));
      expect(eqFault.hadCycleFault, isTrue);
      expect(eqFault.faultedGateIds, contains('g1'));
      expect(eqFault.faultedReceiverIds, contains('r1'));
      expect(eqFault.isGateOpen('g1'), isFalse);
      expect(eqFault.isReceiverActive('r1'), isFalse);

      // Add a Jammer targeting g1 -> overrides fault and holds g1 stably Open!
      final jammedState = BoardState.initial(level).copyWith(
        placedItems: [
          PlacedItem(
              id: 'j1',
              kind: ToolKind.jammer,
              pos: const GridPos(3, 2),
              jamTargetId: 'g1'),
        ],
      );
      final eqJammed = BoardEvaluator.evaluate(level, jammedState);
      expect(eqJammed.hadCycleFault, isFalse);
      expect(eqJammed.isJammed('g1'), isTrue);
      expect(eqJammed.isGateOpen('g1'), isTrue);
      expect(eqJammed.isReceiverActive('r1'), isTrue);
    });

    test(
        'Placed Jammer on PressurePlate presses plate, jams target, and lets lasers pass over it',
        () {
      final level = _makeLevel(
        [
          '#########',
          '#E..P..R#',
          '#...G..X#',
          '#########',
        ],
        emitters: [
          EmitterDef(
            id: 'e1',
            pos: const GridPos(1, 1),
            color: LaserColor.red,
            fixedTargetIds: const {'r1'},
          ),
        ],
        receivers: const [
          ReceiverDef(
              id: 'r1',
              pos: GridPos(7, 1),
              color: LaserColor.red,
              badge: BadgeShape.circle),
        ],
        plates: const [
          PressurePlateDef(
              id: 'p1', pos: GridPos(4, 1), badge: BadgeShape.triangle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(4, 2),
            kind: GateKind.dualColor,
            orientation: GateOrientation.horizontal,
            primarySourceId: 'r1',
            secondarySourceId: 'p1',
          ),
        ],
        player: const GridPos(1, 2),
        items: [
          // Jammer sits right on PressurePlate (4, 1) DIRECTLY in the beam E->R!
          PlacedItem(id: 'j1', kind: ToolKind.jammer, pos: const GridPos(4, 1)),
        ],
      );

      final eq = BoardEvaluator.evaluate(level, BoardState.initial(level));
      // Plate is weighted AND low-profile Jammer does NOT block beam E->R!
      expect(eq.isPlateActive('p1'), isTrue);
      expect(eq.isReceiverActive('r1'), isTrue);
      expect(eq.isGateOpen('g1'), isTrue);

      // Replacing Jammer with a Connector on (4, 1) DOES block the unrelated beam E->R!
      final withConnector = BoardState.initial(level).copyWith(
        placedItems: [
          PlacedItem(
              id: 'c1', kind: ToolKind.connector, pos: const GridPos(4, 1)),
        ],
      );
      final eqConn = BoardEvaluator.evaluate(level, withConnector);
      expect(eqConn.isPlateActive('p1'), isTrue);
      expect(eqConn.isReceiverActive('r1'), isFalse);
      expect(eqConn.isGateOpen('g1'), isFalse);
    });

    test('Secondary Jammer shoots through Gate opened by Primary Jammer', () {
      final chainedLevel = LevelDefinition(
        id: 'chained_jam',
        width: 9,
        height: 5,
        tiles: [
          for (var y = 0; y < 5; y++)
            for (var x = 0; x < 9; x++)
              if (x == 0 ||
                  x == 8 ||
                  y == 0 ||
                  y == 4 ||
                  ((x == 3 || x == 6) && y != 2))
                TileKind.wall
              else if (x == 3 && y == 2)
                TileKind.gate
              else if (x == 6 && y == 2)
                TileKind.gate
              else if (x == 7 && y == 2)
                TileKind.exit
              else if (x == 1 && y == 3)
                TileKind.pressurePlate
              else
                TileKind.floor,
        ],
        emitters: const [],
        receivers: const [],
        pressurePlates: const [
          PressurePlateDef(
              id: 'p1', pos: GridPos(1, 3), badge: BadgeShape.circle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(3, 2),
            kind: GateKind.standard,
            orientation: GateOrientation.vertical,
            primarySourceId: 'p1',
          ),
          GateDef(
            id: 'g2',
            pos: GridPos(6, 2),
            kind: GateKind.standard,
            orientation: GateOrientation.vertical,
            primarySourceId: 'p1',
          ),
        ],
        initialPlayerPos: const GridPos(1, 1),
        initialItems: [
          PlacedItem(
              id: 'j1',
              kind: ToolKind.jammer,
              pos: const GridPos(2, 1),
              jamTargetId: 'g1'),
          // j2 aims straight through g1 at g2!
          PlacedItem(
              id: 'j2',
              kind: ToolKind.jammer,
              pos: const GridPos(2, 2),
              jamTargetId: 'g2'),
        ],
      );

      final eq = BoardEvaluator.evaluate(
          chainedLevel, BoardState.initial(chainedLevel));
      expect(eq.isGateOpen('g1'), isTrue);
      expect(eq.isGateOpen('g2'), isTrue);
      expect(eq.isJammed('g2'), isTrue);
    });

    test(
        'Retained links persist on pickup, drop wall-blocked links on place, keep Gate-blocked links',
        () {
      final level = _makeLevel(
        [
          '#########',
          '#E..#..R#',
          '#...G...#',
          '#......X#',
          '#########',
        ],
        emitters: [
          EmitterDef(id: 'e1', pos: const GridPos(1, 1), color: LaserColor.red),
        ],
        receivers: const [
          ReceiverDef(
              id: 'r1',
              pos: GridPos(7, 1),
              color: LaserColor.red,
              badge: BadgeShape.circle),
        ],
        gates: const [
          GateDef(
            id: 'g1',
            pos: GridPos(4, 2),
            kind: GateKind.standard,
            orientation: GateOrientation.vertical,
            primarySourceId: 'r1',
          ),
        ],
        player: const GridPos(2, 2),
        items: [
          PlacedItem(
            id: 'c1',
            kind: ToolKind.connector,
            pos: const GridPos(3, 2),
            linkedTargetIds: const {'e1', 'r1'},
          ),
        ],
      );

      final picked = GameRules.pickUp(
          level, BoardState.initial(level), const GridPos(3, 2));
      expect(picked.isOk, isTrue);
      expect(picked.state!.heldItem!.retainedLinks, equals({'e1', 'r1'}));

      // Move to (2, 1) and place at (3, 1): r1 is behind Wall (4, 1) -> dropped, e1 kept!
      final at21 = picked.state!.copyWith(playerPos: const GridPos(2, 1));
      final placedWallBlocked =
          GameRules.place(level, at21, const GridPos(3, 1));
      expect(placedWallBlocked.isOk, isTrue);
      expect(placedWallBlocked.state!.itemById('c1')!.linkedTargetIds,
          equals({'e1'}));

      // Place instead at (3, 2) where r1 is across Closed Gate (4, 2) -> r1 IS retained!
      // Wait: segment (3.5, 2.5) -> (7.5, 1.5) crosses x=4 at y=2.375 (Gate), x=5 at y=2.125 (Gate),
      // so it does NOT hit Wall (4, 1)! Both e1 and r1 are retained!
      final placedAcrossGate =
          GameRules.place(level, picked.state!, const GridPos(3, 2));
      expect(placedAcrossGate.isOk, isTrue);
      expect(placedAcrossGate.state!.itemById('c1')!.linkedTargetIds,
          equals({'e1', 'r1'}));
    });
  });
}
