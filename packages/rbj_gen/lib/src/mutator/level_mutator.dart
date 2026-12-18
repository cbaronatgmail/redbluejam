import 'dart:math' as math;

import 'package:rbj_core/rbj_core.dart';

import '../spec/level_spec.dart';

/// Generates chamber-structured landscape room seeds and applies topology-aware
/// mutations matching a declarative [LevelSpec].
final class LevelMutator {
  const LevelMutator._();

  static const List<BadgeShape> _badges = BadgeShape.values;

  /// Builds a clean chamber-partitioned landscape room seed conforming to [spec].
  static LevelDefinition generateSeed(
    LevelSpec spec,
    math.Random rng, {
    required String levelId,
  }) {
    final w = spec.width;
    final h = spec.height;
    final pal = spec.palette;
    final req = spec.requirements;

    final tiles = List<TileKind>.filled(w * h, TileKind.floor);
    int idx(int x, int y) => y * w + x;

    // 1. Outer perimeter walls.
    for (var x = 0; x < w; x++) {
      tiles[idx(x, 0)] = TileKind.wall;
      tiles[idx(x, h - 1)] = TileKind.wall;
    }
    for (var y = 0; y < h; y++) {
      tiles[idx(0, y)] = TileKind.wall;
      tiles[idx(w - 1, y)] = TileKind.wall;
    }

    // 2. Partition interior into side-by-side chambers (left-to-right landscape flow).
    final chambers = pal.chambers.clamp(2, 3);
    final dividerXs = <int>[];
    if (chambers == 2) {
      final mid = (w ~/ 2) + (rng.nextInt(3) - 1);
      dividerXs.add(mid.clamp(3, w - 4));
    } else {
      final x1 = (w ~/ 3).clamp(3, w - 6);
      final x2 = ((2 * w) ~/ 3).clamp(x1 + 3, w - 3);
      dividerXs
        ..add(x1)
        ..add(x2);
    }

    for (final dx in dividerXs) {
      for (var y = 1; y < h - 1; y++) {
        tiles[idx(dx, y)] = TileKind.wall;
      }
    }

    // Optionally add 1-2 interior sightline walls (pillars) for diagonal angle depth.
    if (rng.nextDouble() < 0.55) {
      final pillarCount = 1 + rng.nextInt(2);
      for (var k = 0; k < pillarCount; k++) {
        final px = 2 + rng.nextInt(w - 4);
        final py = 2 + rng.nextInt(h - 4);
        if (!dividerXs.contains(px) && tiles[idx(px, py)] == TileKind.floor) {
          tiles[idx(px, py)] = TileKind.wall;
        }
      }
    }

    // Helper: empty floor cells inside chamber index `c` (0..chambers-1).
    List<GridPos> chamberFloors(int chamberIdx) {
      final minX = chamberIdx == 0 ? 1 : dividerXs[chamberIdx - 1] + 1;
      final maxX =
          chamberIdx == dividerXs.length ? w - 2 : dividerXs[chamberIdx] - 1;
      final result = <GridPos>[];
      for (var y = 1; y < h - 1; y++) {
        for (var x = minX; x <= maxX; x++) {
          if (tiles[idx(x, y)] == TileKind.floor) {
            result.add(GridPos(x, y));
          }
        }
      }
      return result;
    }

    GridPos? pickCell(List<GridPos> pool) {
      if (pool.isEmpty) return null;
      return pool.removeAt(rng.nextInt(pool.length));
    }

    // 3. Place Exit in the rightmost chamber.
    final rightPool = chamberFloors(chambers - 1);
    final exitPos = pickCell(rightPool) ?? GridPos(w - 2, h ~/ 2);
    tiles[idx(exitPos.x, exitPos.y)] = TileKind.exit;

    // 4. Carve Gates, Windows, and ItemBarriers on divider walls.
    final gatePositions = <GridPos>[];
    final useBarrierDivider =
        (pal.allowItemBarriers || req.mustTraverseBarrierEmpty) &&
            dividerXs.isNotEmpty;

    for (var dIdx = 0; dIdx < dividerXs.length; dIdx++) {
      final dx = dividerXs[dIdx];
      final validYs = [for (var y = 1; y < h - 1; y++) y];

      // If this spec needs an ItemBarrier and we have 2 dividers, make the first
      // divider an ItemBarrier doorway (and the final divider the Exit Gate!).
      // If only 1 divider, carve both a Gate and (optionally) a Window/Barrier.
      final isBarrierOnlyDivider =
          useBarrierDivider && dividerXs.length >= 2 && dIdx == 0;

      if (isBarrierOnlyDivider) {
        final by = validYs.removeAt(rng.nextInt(validYs.length));
        tiles[idx(dx, by)] = TileKind.itemBarrier;
      } else {
        final gy = validYs.removeAt(rng.nextInt(validYs.length));
        tiles[idx(dx, gy)] = TileKind.gate;
        gatePositions.add(GridPos(dx, gy));

        if (useBarrierDivider && dividerXs.length == 1 && validYs.isNotEmpty) {
          // Carve an ItemBarrier into an internal sub-chamber or secondary wall later,
          // NOT bypassing the sole exit gate directly!
        }
      }

      if (pal.allowWindows && validYs.isNotEmpty) {
        final winCount = 1 + rng.nextInt(math.min(2, validYs.length));
        for (var k = 0; k < winCount && validYs.isNotEmpty; k++) {
          final wy = validYs.removeAt(rng.nextInt(validYs.length));
          tiles[idx(dx, wy)] = TileKind.window;
        }
      }
    }

    // If ItemBarriers are required/allowed with only 1 main divider, add an interior
    // partial ItemBarrier pen inside Chamber 0 separating tool-access from empty traversal!
    if (useBarrierDivider && dividerXs.length == 1 && dividerXs.first >= 5) {
      final bx = 2 + rng.nextInt(math.max(1, dividerXs.first - 3));
      for (var y = 1; y < h - 1; y++) {
        tiles[idx(bx, y)] = TileKind.wall;
      }
      final by = 1 + rng.nextInt(h - 2);
      tiles[idx(bx, by)] = TileKind.itemBarrier;
      if (pal.allowWindows && h >= 5) {
        final wy = by == 1 ? 2 : by - 1;
        tiles[idx(bx, wy)] = TileKind.window;
      }
    }

    // Recompute pools per chamber after divider/barrier carving.
    final allFloors = <GridPos>[
      for (var y = 1; y < h - 1; y++)
        for (var x = 1; x < w - 1; x++)
          if (tiles[idx(x, y)] == TileKind.floor) GridPos(x, y),
    ];
    final leftFloors = chamberFloors(0);
    final farFloors = <GridPos>[
      for (var c = 1; c < chambers; c++) ...chamberFloors(c),
    ];

    GridPos takeFloor({required bool preferLeft, bool preferFar = false}) {
      GridPos? chosen;
      if (preferLeft && leftFloors.isNotEmpty) {
        chosen = leftFloors.removeAt(rng.nextInt(leftFloors.length));
        allFloors.remove(chosen);
        farFloors.remove(chosen);
      } else if (preferFar && farFloors.isNotEmpty) {
        chosen = farFloors.removeAt(rng.nextInt(farFloors.length));
        allFloors.remove(chosen);
        leftFloors.remove(chosen);
      } else {
        chosen = allFloors.removeAt(rng.nextInt(allFloors.length));
        leftFloors.remove(chosen);
        farFloors.remove(chosen);
      }
      return chosen;
    }

    // 5. Place Player in Chamber 0.
    final playerPos = takeFloor(preferLeft: true);

    // 6. Place Emitters (prefer Chamber 0 or middle chambers).
    final emitters = <EmitterDef>[];
    var eNum = 1;
    for (var i = 0; i < pal.redEmitters; i++) {
      final pos = takeFloor(preferLeft: i == 0 || rng.nextBool());
      tiles[idx(pos.x, pos.y)] = TileKind.emitter;
      emitters
          .add(EmitterDef(id: 'e${eNum++}', pos: pos, color: LaserColor.red));
    }
    for (var i = 0; i < pal.blueEmitters; i++) {
      final pos = takeFloor(preferLeft: rng.nextBool());
      tiles[idx(pos.x, pos.y)] = TileKind.emitter;
      emitters
          .add(EmitterDef(id: 'e${eNum++}', pos: pos, color: LaserColor.blue));
    }

    // 7. Place Receivers (prefer far/across-window chambers so beams must thread openings).
    final receivers = <ReceiverDef>[];
    var rNum = 1;
    var badgeIdx = 0;
    for (var i = 0; i < pal.redReceivers; i++) {
      final pos =
          takeFloor(preferLeft: false, preferFar: rng.nextDouble() < 0.75);
      tiles[idx(pos.x, pos.y)] = TileKind.receiver;
      receivers.add(
        ReceiverDef(
          id: 'r${rNum++}',
          pos: pos,
          color: LaserColor.red,
          badge: _badges[badgeIdx++ % _badges.length],
        ),
      );
    }
    for (var i = 0; i < pal.blueReceivers; i++) {
      final pos =
          takeFloor(preferLeft: false, preferFar: rng.nextDouble() < 0.75);
      tiles[idx(pos.x, pos.y)] = TileKind.receiver;
      receivers.add(
        ReceiverDef(
          id: 'r${rNum++}',
          pos: pos,
          color: LaserColor.blue,
          badge: _badges[badgeIdx++ % _badges.length],
        ),
      );
    }

    // 8. Place Pressure Plates.
    final plates = <PressurePlateDef>[];
    for (var i = 0; i < pal.pressurePlates; i++) {
      final pos = takeFloor(preferLeft: i == 0 || rng.nextBool());
      tiles[idx(pos.x, pos.y)] = TileKind.pressurePlate;
      plates.add(
        PressurePlateDef(
          id: 'p${i + 1}',
          pos: pos,
          badge: _badges[badgeIdx++ % _badges.length],
        ),
      );
    }

    // 9. Wire Gates to available Receivers / Pressure Plates.
    final redSources = <String>[
      for (final r in receivers)
        if (r.color == LaserColor.red) r.id,
      for (final p in plates) p.id,
    ];
    final blueSources = <String>[
      for (final r in receivers)
        if (r.color == LaserColor.blue) r.id,
      for (final p in plates) p.id,
    ];
    final allSources = <String>[
      for (final r in receivers) r.id,
      for (final p in plates) p.id,
    ];

    final gates = <GateDef>[];
    for (var i = 0; i < gatePositions.length; i++) {
      final gPos = gatePositions[i];
      if (allSources.isEmpty) {
        // Fallback: revert gate to floor if spec defines zero receivers & plates.
        tiles[idx(gPos.x, gPos.y)] = TileKind.floor;
        continue;
      }

      var kind = pal.gateKinds[rng.nextInt(pal.gateKinds.length)];
      if (kind == GateKind.dualColor && allSources.length < 2) {
        kind = GateKind.standard;
      }

      String primary;
      String? secondary;
      if (kind == GateKind.dualColor) {
        primary = redSources.isNotEmpty
            ? redSources[rng.nextInt(redSources.length)]
            : allSources[0];
        final secCandidates = [
          for (final s in blueSources)
            if (s != primary) s,
        ];
        secondary = secCandidates.isNotEmpty
            ? secCandidates[rng.nextInt(secCandidates.length)]
            : allSources.firstWhere((s) => s != primary);
      } else {
        primary = allSources[i % allSources.length];
      }

      gates.add(
        GateDef(
          id: 'g${i + 1}',
          pos: gPos,
          kind: kind,
          orientation: GateOrientation.vertical,
          primarySourceId: primary,
          secondarySourceId: secondary,
        ),
      );
    }

    // Optional fixed Emitter -> Receiver beams (for Jammer-interferer & Crate-occlusion specs).
    final wiredEmitters = <EmitterDef>[];
    for (final e in emitters) {
      if (pal.allowFixedEmitterBeams &&
          receivers.isNotEmpty &&
          rng.nextDouble() < 0.65) {
        final sameColor = [
          for (final r in receivers)
            if (r.color == e.color) r.id,
        ];
        final target = sameColor.isNotEmpty
            ? sameColor[rng.nextInt(sameColor.length)]
            : receivers[rng.nextInt(receivers.length)].id;
        wiredEmitters.add(
          EmitterDef(
            id: e.id,
            pos: e.pos,
            color: e.color,
            fixedTargetIds: {target},
          ),
        );
      } else {
        wiredEmitters.add(e);
      }
    }

    // 10. Place Carryable Tools & Crates (primarily in Chamber 0 so player can pick them up).
    final items = <PlacedItem>[];
    void addTools(ToolKind kind, int count, String prefix) {
      for (var i = 0; i < count; i++) {
        if (allFloors.isEmpty) break;
        final preferLeft = i == 0 || rng.nextDouble() < 0.8;
        final pos = takeFloor(preferLeft: preferLeft);
        items.add(PlacedItem(id: '$prefix${i + 1}', kind: kind, pos: pos));
      }
    }

    addTools(ToolKind.connector, pal.connectors, 'c');
    addTools(ToolKind.jammer, pal.jammers, 'j');
    addTools(ToolKind.crate, pal.crates, 'b');
    addTools(ToolKind.colorConverter, pal.colorConverters, 'v');

    return LevelDefinition(
      id: levelId,
      name: 'Generated ${spec.id}',
      width: w,
      height: h,
      tiles: tiles,
      emitters: wiredEmitters,
      receivers: receivers,
      pressurePlates: plates,
      gates: gates,
      initialPlayerPos: playerPos,
      initialItems: items,
    );
  }

  /// Applies 1–2 topology-aware random mutations to [level], returning a valid
  /// mutated [LevelDefinition] (or [level] unchanged if a mutation could not apply).
  static LevelDefinition mutate(
    LevelDefinition level,
    LevelSpec spec,
    math.Random rng,
  ) {
    var curr = level;
    final steps = 1 + (rng.nextDouble() < 0.35 ? 1 : 0);
    for (var s = 0; s < steps; s++) {
      final next = _mutateOnce(curr, spec, rng);
      if (next != null) curr = next;
    }
    return curr;
  }

  static LevelDefinition? _mutateOnce(
    LevelDefinition level,
    LevelSpec spec,
    math.Random rng,
  ) {
    final pal = spec.palette;
    final op = rng.nextInt(8);

    try {
      switch (op) {
        case 0:
          // Toggle an interior non-fixture cell between Wall / Floor / Window / ItemBarrier.
          return _mutateTileAperture(level, pal, rng);
        case 1:
          // Relocate an Emitter, Receiver, or PressurePlate.
          return _mutateMoveFixture(level, rng);
        case 2:
          // Relocate an initial carryable item to an empty floor cell.
          return _mutateMoveItem(level, rng);
        case 3:
          // Slide a Gate to an adjacent Wall/Window/Floor cell.
          return _mutateSlideGate(level, rng);
        case 4:
          // Rewire a Gate's source(s) or flip its GateKind among allowed kinds.
          return _mutateGateWiring(level, pal, rng);
        case 5:
          // Toggle a fixed Emitter -> Receiver beam (if allowed by spec).
          if (!pal.allowFixedEmitterBeams) {
            return _mutateTileAperture(level, pal, rng);
          }
          return _mutateFixedEmitterBeam(level, rng);
        case 6:
          // Relocate initialPlayerPos to another empty Floor cell.
          return _mutateMovePlayer(level, rng);
        default:
          // Relocate Exit to another empty Floor cell.
          return _mutateMoveExit(level, rng);
      }
    } on ArgumentError {
      return null;
    }
  }

  static LevelDefinition? _mutateTileAperture(
    LevelDefinition level,
    LevelPalette pal,
    math.Random rng,
  ) {
    final occupied = {
      level.indexOf(level.initialPlayerPos),
      for (final item in level.initialItems) level.indexOf(item.pos),
    };
    final candidates = <int>[];
    for (var y = 1; y < level.height - 1; y++) {
      for (var x = 1; x < level.width - 1; x++) {
        final idx = level.indexOfXY(x, y);
        if (occupied.contains(idx)) continue;
        final t = level.tileAtIndex(idx);
        if (t == TileKind.wall ||
            t == TileKind.floor ||
            t == TileKind.window ||
            t == TileKind.itemBarrier) {
          candidates.add(idx);
        }
      }
    }
    if (candidates.isEmpty) return null;

    final chosenIdx = candidates[rng.nextInt(candidates.length)];
    final currTile = level.tileAtIndex(chosenIdx);
    final allowed = <TileKind>[
      TileKind.wall,
      TileKind.floor,
      if (pal.allowWindows) TileKind.window,
      if (pal.allowItemBarriers) TileKind.itemBarrier,
    ]..remove(currTile);
    if (allowed.isEmpty) return null;

    final nextTile = allowed[rng.nextInt(allowed.length)];
    final tiles = List<TileKind>.of(level.tiles);
    tiles[chosenIdx] = nextTile;
    return _rebuild(level, tiles: tiles);
  }

  static LevelDefinition? _mutateMoveFixture(
    LevelDefinition level,
    math.Random rng,
  ) {
    final freeFloors = _emptyFloorCells(level);
    if (freeFloors.isEmpty) return null;
    final dest = freeFloors[rng.nextInt(freeFloors.length)];
    final total = level.emitters.length +
        level.receivers.length +
        level.pressurePlates.length;
    if (total == 0) return null;

    var pick = rng.nextInt(total);
    final tiles = List<TileKind>.of(level.tiles);

    if (pick < level.emitters.length) {
      final e = level.emitters[pick];
      tiles[level.indexOf(e.pos)] = TileKind.floor;
      tiles[level.indexOf(dest)] = TileKind.emitter;
      final emitters = [
        for (final other in level.emitters)
          other.id == e.id
              ? EmitterDef(
                  id: e.id,
                  pos: dest,
                  color: e.color,
                  fixedTargetIds: e.fixedTargetIds,
                )
              : other,
      ];
      return _rebuild(level, tiles: tiles, emitters: emitters);
    }
    pick -= level.emitters.length;

    if (pick < level.receivers.length) {
      final r = level.receivers[pick];
      tiles[level.indexOf(r.pos)] = TileKind.floor;
      tiles[level.indexOf(dest)] = TileKind.receiver;
      final receivers = [
        for (final other in level.receivers)
          other.id == r.id
              ? ReceiverDef(
                  id: r.id,
                  pos: dest,
                  color: r.color,
                  badge: r.badge,
                )
              : other,
      ];
      return _rebuild(level, tiles: tiles, receivers: receivers);
    }
    pick -= level.receivers.length;

    final p = level.pressurePlates[pick];
    // Don't move a plate if an item sits on it (move item separately).
    if (level.initialItems.any((it) => it.pos == p.pos)) return null;
    tiles[level.indexOf(p.pos)] = TileKind.floor;
    tiles[level.indexOf(dest)] = TileKind.pressurePlate;
    final plates = [
      for (final other in level.pressurePlates)
        other.id == p.id
            ? PressurePlateDef(id: p.id, pos: dest, badge: p.badge)
            : other,
    ];
    return _rebuild(level, tiles: tiles, pressurePlates: plates);
  }

  static LevelDefinition? _mutateMoveItem(
    LevelDefinition level,
    math.Random rng,
  ) {
    if (level.initialItems.isEmpty) return null;
    final freeFloors = _emptyFloorCells(level);
    if (freeFloors.isEmpty) return null;
    final item = level.initialItems[rng.nextInt(level.initialItems.length)];
    final dest = freeFloors[rng.nextInt(freeFloors.length)];
    final items = [
      for (final other in level.initialItems)
        other.id == item.id ? item.copyWith(pos: dest) : other,
    ];
    return _rebuild(level, initialItems: items);
  }

  static LevelDefinition? _mutateSlideGate(
    LevelDefinition level,
    math.Random rng,
  ) {
    if (level.gates.isEmpty) return null;
    final g = level.gates[rng.nextInt(level.gates.length)];
    final neighbors = g.pos.cardinalNeighbors.where((p) {
      if (p.x <= 0 ||
          p.x >= level.width - 1 ||
          p.y <= 0 ||
          p.y >= level.height - 1) {
        return false;
      }
      if (p == level.initialPlayerPos) return false;
      if (level.initialItems.any((it) => it.pos == p)) return false;
      final t = level.tileAt(p);
      return t == TileKind.wall || t == TileKind.window;
    }).toList();
    if (neighbors.isEmpty) return null;

    final dest = neighbors[rng.nextInt(neighbors.length)];
    final tiles = List<TileKind>.of(level.tiles);
    tiles[level.indexOf(g.pos)] = TileKind.wall;
    tiles[level.indexOf(dest)] = TileKind.gate;
    final gates = [
      for (final other in level.gates)
        other.id == g.id
            ? GateDef(
                id: g.id,
                pos: dest,
                kind: g.kind,
                orientation: g.orientation,
                primarySourceId: g.primarySourceId,
                secondarySourceId: g.secondarySourceId,
              )
            : other,
    ];
    return _rebuild(level, tiles: tiles, gates: gates);
  }

  static LevelDefinition? _mutateGateWiring(
    LevelDefinition level,
    LevelPalette pal,
    math.Random rng,
  ) {
    if (level.gates.isEmpty) return null;
    final allSources = <String>[
      for (final r in level.receivers) r.id,
      for (final p in level.pressurePlates) p.id,
    ];
    if (allSources.isEmpty) return null;

    final g = level.gates[rng.nextInt(level.gates.length)];
    var nextKind = pal.gateKinds[rng.nextInt(pal.gateKinds.length)];
    if (nextKind == GateKind.dualColor && allSources.length < 2) {
      nextKind = GateKind.standard;
    }

    final primary = allSources[rng.nextInt(allSources.length)];
    String? secondary;
    if (nextKind == GateKind.dualColor) {
      final others = [
        for (final s in allSources)
          if (s != primary) s,
      ];
      secondary = others[rng.nextInt(others.length)];
    }

    final gates = [
      for (final other in level.gates)
        other.id == g.id
            ? GateDef(
                id: g.id,
                pos: g.pos,
                kind: nextKind,
                orientation: g.orientation,
                primarySourceId: primary,
                secondarySourceId: secondary,
              )
            : other,
    ];
    return _rebuild(level, gates: gates);
  }

  static LevelDefinition? _mutateFixedEmitterBeam(
    LevelDefinition level,
    math.Random rng,
  ) {
    if (level.emitters.isEmpty || level.receivers.isEmpty) return null;
    final e = level.emitters[rng.nextInt(level.emitters.length)];
    final r = level.receivers[rng.nextInt(level.receivers.length)];
    final nextTargets = Set<String>.of(e.fixedTargetIds);
    if (!nextTargets.remove(r.id)) {
      nextTargets
        ..clear()
        ..add(r.id);
    }
    final emitters = [
      for (final other in level.emitters)
        other.id == e.id
            ? EmitterDef(
                id: e.id,
                pos: e.pos,
                color: e.color,
                fixedTargetIds: nextTargets,
              )
            : other,
    ];
    return _rebuild(level, emitters: emitters);
  }

  static LevelDefinition? _mutateMovePlayer(
    LevelDefinition level,
    math.Random rng,
  ) {
    final free = _emptyFloorCells(level);
    if (free.isEmpty) return null;
    return _rebuild(level, initialPlayerPos: free[rng.nextInt(free.length)]);
  }

  static LevelDefinition? _mutateMoveExit(
    LevelDefinition level,
    math.Random rng,
  ) {
    final free = _emptyFloorCells(level);
    if (free.isEmpty) return null;
    final dest = free[rng.nextInt(free.length)];
    final tiles = List<TileKind>.of(level.tiles);
    tiles[level.indexOf(level.exitPos)] = TileKind.floor;
    tiles[level.indexOf(dest)] = TileKind.exit;
    return _rebuild(level, tiles: tiles);
  }

  static List<GridPos> _emptyFloorCells(LevelDefinition level) {
    final occupied = {
      level.indexOf(level.initialPlayerPos),
      for (final item in level.initialItems) level.indexOf(item.pos),
    };
    return [
      for (var y = 1; y < level.height - 1; y++)
        for (var x = 1; x < level.width - 1; x++)
          if (level.tileAtXY(x, y) == TileKind.floor &&
              !occupied.contains(level.indexOfXY(x, y)))
            GridPos(x, y),
    ];
  }

  static LevelDefinition _rebuild(
    LevelDefinition level, {
    List<TileKind>? tiles,
    List<EmitterDef>? emitters,
    List<ReceiverDef>? receivers,
    List<PressurePlateDef>? pressurePlates,
    List<GateDef>? gates,
    GridPos? initialPlayerPos,
    List<PlacedItem>? initialItems,
  }) =>
      LevelDefinition(
        id: level.id,
        name: level.name,
        width: level.width,
        height: level.height,
        tiles: tiles ?? level.tiles,
        emitters: emitters ?? level.emitters,
        receivers: receivers ?? level.receivers,
        pressurePlates: pressurePlates ?? level.pressurePlates,
        gates: gates ?? level.gates,
        initialPlayerPos: initialPlayerPos ?? level.initialPlayerPos,
        initialItems: initialItems ?? level.initialItems,
        initialHeldItem: level.initialHeldItem,
      );
}
