import 'package:rbj_core/rbj_core.dart';
import 'package:test/test.dart';

LevelDefinition _gridLevel(
  List<String> rows, {
  List<EmitterDef> emitters = const [],
  List<ReceiverDef> receivers = const [],
  List<PressurePlateDef> plates = const [],
  List<GateDef> gates = const [],
  GridPos player = const GridPos(1, 1),
  List<PlacedItem> items = const [],
}) {
  return LevelCodec.fromJson({
    'id': 'geom_test',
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
  });
}

void main() {
  group('Geometry — Grid Raycasting & Corner Pinch', () {
    test('45-degree diagonal passes cleanly through a 1-tile Window (# W #)',
        () {
      final level = _gridLevel(
        [
          '#####',
          '#..X#',
          '##W##',
          '#...#',
          '#####',
        ],
        player: const GridPos(1, 3),
      );

      final hit = Geometry.segmentSolidGridHitT(
        start: const GridPos(1, 3).center,
        end: const GridPos(3, 1).center,
        width: level.width,
        height: level.height,
        isSolid: (x, y) => level.tileAtXY(x, y) == TileKind.wall,
      );
      expect(hit, isNull);
    });

    test(
        'diagonal corner pinch between two diagonally touching walls blocks ray',
        () {
      final level = _gridLevel(
        [
          '#####',
          '##.X#',
          '#.#.#',
          '#...#',
          '#####',
        ],
        player: const GridPos(1, 3),
      );
      // Walls at (1, 1) and (2, 2) pinch vertex (2, 2).
      final hit = Geometry.segmentSolidGridHitT(
        start: const GridPos(1, 2).center,
        end: const GridPos(2, 1).center,
        width: level.width,
        height: level.height,
        isSolid: (x, y) => level.tileAtXY(x, y) == TileKind.wall,
      );
      expect(hit, isNotNull);
      expect(hit!, closeTo(0.5, 1e-6));
    });

    test(
        'pylon radius 0.18 blocks direct beam but clears 1:4 shallow neighbor diagonal',
        () {
      // Direct beam through (5.5, 5.5).
      final directHit = Geometry.segmentCircleHitT(
        start: const Vec2(3.5, 5.5),
        end: const Vec2(7.5, 5.5),
        center: const Vec2(5.5, 5.5),
        radius: Geometry.pylonRadius,
      );
      expect(directHit, isNotNull);

      // Shallow 1:4 diagonal from (4, 5) to (8, 6) passes 0.2425 away from (5.5, 5.5).
      final shallowHit = Geometry.segmentCircleHitT(
        start: const GridPos(4, 5).center,
        end: const GridPos(8, 6).center,
        center: const GridPos(5, 5).center,
        radius: Geometry.pylonRadius,
      );
      expect(shallowHit, isNull);

      // Same 1:4 diagonal IS blocked by a Crate (`r = 0.38 > 0.2425`).
      final crateHit = Geometry.segmentCircleHitT(
        start: const GridPos(4, 5).center,
        end: const GridPos(8, 6).center,
        center: const GridPos(5, 5).center,
        radius: Geometry.crateRadius,
      );
      expect(crateHit, isNotNull);
    });
  });

  group('Geometry — Segment Intersection', () {
    test('detects interior crossing and excludes shared endpoints', () {
      final cross = Geometry.segmentIntersection(
        const Vec2(0, 0),
        const Vec2(4, 4),
        const Vec2(0, 4),
        const Vec2(4, 0),
      );
      expect(cross, isNotNull);
      expect(cross!.point.x, closeTo(2.0, 1e-6));
      expect(cross.point.y, closeTo(2.0, 1e-6));

      // Shared endpoint at (0, 0) must not collide.
      final shared = Geometry.segmentIntersection(
        const Vec2(0, 0),
        const Vec2(4, 0),
        const Vec2(0, 0),
        const Vec2(0, 4),
      );
      expect(shared, isNull);
    });
  });

  group('Geometry — 5-Point Jammer Sampling', () {
    test(
        'jams Gate via off-center sample point when Gate center is blocked by Wall',
        () {
      final blockedLevel = LevelDefinition(
        id: 'jam_blocked_crate',
        width: 7,
        height: 5,
        tiles: [
          for (var y = 0; y < 5; y++)
            for (var x = 0; x < 7; x++)
              if (x == 0 ||
                  x == 6 ||
                  y == 0 ||
                  y == 4 ||
                  (y == 1 && (x == 2 || x == 4)))
                TileKind.wall
              else if (x == 3 && y == 1)
                TileKind.gate
              else if (x == 5 && y == 1)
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
            pos: GridPos(3, 1),
            kind: GateKind.standard,
            orientation: GateOrientation.horizontal,
            primarySourceId: 'p1',
          ),
        ],
        initialPlayerPos: const GridPos(1, 2),
        initialItems: const [],
      );

      // Crate directly between Jammer (3, 3) and Gate (3, 1) shadows all 5 sample points.
      final fullBlock = Geometry.findJammerHitPoint(
        level: blockedLevel,
        jammerPos: const GridPos(3, 3),
        targetId: 'g1',
        targetPos: const GridPos(3, 1),
        gateTarget: blockedLevel.gateById('g1'),
        gateOpen: const {'g1': false},
        placedItems: [
          PlacedItem(id: 'b1', kind: ToolKind.crate, pos: const GridPos(3, 2)),
        ],
      );
      expect(fullBlock, isNull);

      final partialLevel = LevelDefinition(
        id: 'partial_gate',
        width: 6,
        height: 5,
        tiles: [
          for (var y = 0; y < 5; y++)
            for (var x = 0; x < 6; x++)
              if (x == 0 || x == 5 || y == 0 || y == 4 || (x == 2 && y == 2))
                TileKind.wall
              else if (x == 2 && y == 1)
                TileKind.gate
              else if (x == 4 && y == 1)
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
            pos: GridPos(2, 1),
            kind: GateKind.standard,
            orientation: GateOrientation.horizontal,
            primarySourceId: 'p1',
          ),
        ],
        initialPlayerPos: const GridPos(1, 1),
        initialItems: const [],
      );

      // Center u=0.50 is blocked by Wall (2, 2), but u=0.90 hits the visible right edge of Gate (2, 1)!
      final edgeHit = Geometry.findJammerHitPoint(
        level: partialLevel,
        jammerPos: const GridPos(3, 3),
        targetId: 'g1',
        targetPos: const GridPos(2, 1),
        gateTarget: partialLevel.gateById('g1'),
        gateOpen: const {'g1': false},
        placedItems: const [],
      );
      expect(edgeHit, isNotNull);
      expect(edgeHit!.x, closeTo(2.90, 1e-6));
      expect(edgeHit.y, closeTo(1.50, 1e-6));
    });
  });
}
