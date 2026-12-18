import 'package:rbj_core/rbj_core.dart';

/// Pure immutable level-transformation helpers shared by the Two-Pass Necessity
/// Verifier, Clutter Pruner, and Evolutionary Mutator.
final class LevelTransforms {
  const LevelTransforms._();

  /// Replaces a single non-fixture tile at [pos] with [newTile].
  static LevelDefinition replaceTile(
    LevelDefinition level,
    GridPos pos,
    TileKind newTile,
  ) {
    final tiles = List<TileKind>.of(level.tiles);
    tiles[level.indexOf(pos)] = newTile;
    return LevelDefinition(
      id: level.id,
      name: level.name,
      width: level.width,
      height: level.height,
      tiles: tiles,
      emitters: level.emitters,
      receivers: level.receivers,
      pressurePlates: level.pressurePlates,
      gates: level.gates,
      initialPlayerPos: level.initialPlayerPos,
      initialItems: level.initialItems,
      initialHeldItem: level.initialHeldItem,
    );
  }

  /// Replaces every tile matching [from] with [to].
  static LevelDefinition replaceAllTiles(
    LevelDefinition level,
    TileKind from,
    TileKind to,
  ) {
    final tiles = [
      for (final t in level.tiles) t == from ? to : t,
    ];
    return LevelDefinition(
      id: level.id,
      name: level.name,
      width: level.width,
      height: level.height,
      tiles: tiles,
      emitters: level.emitters,
      receivers: level.receivers,
      pressurePlates: level.pressurePlates,
      gates: level.gates,
      initialPlayerPos: level.initialPlayerPos,
      initialItems: level.initialItems,
      initialHeldItem: level.initialHeldItem,
    );
  }

  /// Removes a carryable item [itemId] from `initialItems` and cleans any references to it.
  static LevelDefinition withoutItem(LevelDefinition level, String itemId) {
    final items = <PlacedItem>[];
    for (final item in level.initialItems) {
      if (item.id == itemId) continue;
      final links = Set<String>.of(item.linkedTargetIds)..remove(itemId);
      final jam = item.jamTargetId == itemId ? null : item.jamTargetId;
      items.add(
        PlacedItem(
          id: item.id,
          kind: item.kind,
          pos: item.pos,
          linkedTargetIds: links,
          jamTargetId: jam,
        ),
      );
    }
    return LevelDefinition(
      id: level.id,
      name: level.name,
      width: level.width,
      height: level.height,
      tiles: level.tiles,
      emitters: level.emitters,
      receivers: level.receivers,
      pressurePlates: level.pressurePlates,
      gates: level.gates,
      initialPlayerPos: level.initialPlayerPos,
      initialItems: items,
      initialHeldItem: level.initialHeldItem,
    );
  }

  /// Bypasses [gateId] by replacing its tile with open [TileKind.floor] and removing it.
  static LevelDefinition withoutGate(LevelDefinition level, String gateId) {
    final gate = level.gateById(gateId);
    if (gate == null) return level;
    final tiles = List<TileKind>.of(level.tiles);
    tiles[level.indexOf(gate.pos)] = TileKind.floor;
    final gates = [
      for (final g in level.gates)
        if (g.id != gateId) g,
    ];
    final items = [
      for (final item in level.initialItems)
        item.jamTargetId == gateId ? item.copyWith(clearJamTarget: true) : item,
    ];
    return LevelDefinition(
      id: level.id,
      name: level.name,
      width: level.width,
      height: level.height,
      tiles: tiles,
      emitters: level.emitters,
      receivers: level.receivers,
      pressurePlates: level.pressurePlates,
      gates: gates,
      initialPlayerPos: level.initialPlayerPos,
      initialItems: items,
      initialHeldItem: level.initialHeldItem,
    );
  }

  /// Removes [emitterId] and turns its housing tile into a solid [TileKind.wall].
  static LevelDefinition withoutEmitter(
    LevelDefinition level,
    String emitterId,
  ) {
    final emitter = level.emitterById(emitterId);
    if (emitter == null) return level;
    final tiles = List<TileKind>.of(level.tiles);
    tiles[level.indexOf(emitter.pos)] = TileKind.wall;
    final emitters = [
      for (final e in level.emitters)
        if (e.id != emitterId) e,
    ];
    final items = <PlacedItem>[];
    for (final item in level.initialItems) {
      final links = Set<String>.of(item.linkedTargetIds)..remove(emitterId);
      final jam = item.jamTargetId == emitterId ? null : item.jamTargetId;
      items.add(
        PlacedItem(
          id: item.id,
          kind: item.kind,
          pos: item.pos,
          linkedTargetIds: links,
          jamTargetId: jam,
        ),
      );
    }
    return LevelDefinition(
      id: level.id,
      name: level.name,
      width: level.width,
      height: level.height,
      tiles: tiles,
      emitters: emitters,
      receivers: level.receivers,
      pressurePlates: level.pressurePlates,
      gates: level.gates,
      initialPlayerPos: level.initialPlayerPos,
      initialItems: items,
      initialHeldItem: level.initialHeldItem,
    );
  }
}
