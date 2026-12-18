import 'entities.dart';
import 'enums.dart';
import 'grid_pos.dart';

/// Immutable static blueprint & initial setup of a Red Blue Jam puzzle level.
final class LevelDefinition {
  LevelDefinition({
    required this.id,
    this.name = '',
    required this.width,
    required this.height,
    required List<TileKind> tiles,
    required List<EmitterDef> emitters,
    required List<ReceiverDef> receivers,
    required List<PressurePlateDef> pressurePlates,
    required List<GateDef> gates,
    required this.initialPlayerPos,
    required List<PlacedItem> initialItems,
    this.initialHeldItem,
  })  : tiles = List<TileKind>.unmodifiable(tiles),
        emitters = List<EmitterDef>.unmodifiable(
          _sortedById<EmitterDef>(emitters, (e) => e.id),
        ),
        receivers = List<ReceiverDef>.unmodifiable(
          _sortedById<ReceiverDef>(receivers, (e) => e.id),
        ),
        pressurePlates = List<PressurePlateDef>.unmodifiable(
          _sortedById<PressurePlateDef>(pressurePlates, (e) => e.id),
        ),
        gates = List<GateDef>.unmodifiable(
          _sortedById<GateDef>(gates, (e) => e.id),
        ),
        initialItems = List<PlacedItem>.unmodifiable(
          _sortedById<PlacedItem>(initialItems, (e) => e.id),
        ) {
    if (width <= 0 || height <= 0) {
      throw ArgumentError('Grid dimensions must be positive: ${width}x$height');
    }
    if (this.tiles.length != width * height) {
      throw ArgumentError(
        'Expected ${width * height} tiles, got ${this.tiles.length}',
      );
    }

    final eById = <String, EmitterDef>{};
    final eByIdx = <int, EmitterDef>{};
    for (final e in this.emitters) {
      _assertInBounds(e.pos, 'Emitter ${e.id}');
      if (eById.containsKey(e.id)) {
        throw ArgumentError('Duplicate emitter id: ${e.id}');
      }
      eById[e.id] = e;
      eByIdx[indexOf(e.pos)] = e;
    }

    final rById = <String, ReceiverDef>{};
    final rByIdx = <int, ReceiverDef>{};
    for (final r in this.receivers) {
      _assertInBounds(r.pos, 'Receiver ${r.id}');
      if (rById.containsKey(r.id) || eById.containsKey(r.id)) {
        throw ArgumentError('Duplicate entity id: ${r.id}');
      }
      rById[r.id] = r;
      rByIdx[indexOf(r.pos)] = r;
    }

    final pById = <String, PressurePlateDef>{};
    final pByIdx = <int, PressurePlateDef>{};
    for (final p in this.pressurePlates) {
      _assertInBounds(p.pos, 'PressurePlate ${p.id}');
      if (pById.containsKey(p.id) ||
          rById.containsKey(p.id) ||
          eById.containsKey(p.id)) {
        throw ArgumentError('Duplicate entity id: ${p.id}');
      }
      pById[p.id] = p;
      pByIdx[indexOf(p.pos)] = p;
    }

    final gById = <String, GateDef>{};
    final gByIdx = <int, GateDef>{};
    for (final g in this.gates) {
      _assertInBounds(g.pos, 'Gate ${g.id}');
      if (gById.containsKey(g.id) ||
          pById.containsKey(g.id) ||
          rById.containsKey(g.id) ||
          eById.containsKey(g.id)) {
        throw ArgumentError('Duplicate entity id: ${g.id}');
      }
      gById[g.id] = g;
      gByIdx[indexOf(g.pos)] = g;
    }

    _emittersById = Map.unmodifiable(eById);
    _emittersByIdx = Map.unmodifiable(eByIdx);
    _receiversById = Map.unmodifiable(rById);
    _receiversByIdx = Map.unmodifiable(rByIdx);
    _platesById = Map.unmodifiable(pById);
    _platesByIdx = Map.unmodifiable(pByIdx);
    _gatesById = Map.unmodifiable(gById);
    _gatesByIdx = Map.unmodifiable(gByIdx);

    GridPos? foundExit;
    final wallCells = <int>[];
    for (var i = 0; i < this.tiles.length; i++) {
      final kind = this.tiles[i];
      if (kind == TileKind.exit) {
        if (foundExit != null) {
          throw ArgumentError('Level must have exactly one Exit tile');
        }
        foundExit = posOf(i);
      } else if (kind == TileKind.wall) {
        wallCells.add(i);
      }
    }
    if (foundExit == null) {
      throw ArgumentError('Level must define an Exit tile');
    }
    exitPos = foundExit;
    wallIndices = List.unmodifiable(wallCells);

    _validateConsistency();
  }

  final String id;
  final String name;
  final int width;
  final int height;
  final List<TileKind> tiles;
  final List<EmitterDef> emitters;
  final List<ReceiverDef> receivers;
  final List<PressurePlateDef> pressurePlates;
  final List<GateDef> gates;
  final GridPos initialPlayerPos;
  final List<PlacedItem> initialItems;
  final HeldItem? initialHeldItem;

  late final GridPos exitPos;
  late final List<int> wallIndices;
  late final Map<String, EmitterDef> _emittersById;
  late final Map<int, EmitterDef> _emittersByIdx;
  late final Map<String, ReceiverDef> _receiversById;
  late final Map<int, ReceiverDef> _receiversByIdx;
  late final Map<String, PressurePlateDef> _platesById;
  late final Map<int, PressurePlateDef> _platesByIdx;
  late final Map<String, GateDef> _gatesById;
  late final Map<int, GateDef> _gatesByIdx;
  List<int>? _archSightlineCache;

  /// Cached `O(1)` Static Architectural Sightline check between cell indices [idxA] and [idxB].
  ///
  /// Populated lazily by [Geometry.hasStaticArchitecturalSightline].
  bool? cachedArchSightline(int idxA, int idxB) {
    final cache = _archSightlineCache;
    if (cache == null) return null;
    final v = cache[idxA * cellCount + idxB];
    if (v == 0) return null;
    return v == 2;
  }

  void storeArchSightline(int idxA, int idxB, bool visible) {
    final cache =
        _archSightlineCache ??= List<int>.filled(cellCount * cellCount, 0);
    final code = visible ? 2 : 1;
    cache[idxA * cellCount + idxB] = code;
    cache[idxB * cellCount + idxA] = code;
  }

  int get cellCount => width * height;

  bool inBoundsXY(int x, int y) => x >= 0 && x < width && y >= 0 && y < height;
  bool inBounds(GridPos pos) => inBoundsXY(pos.x, pos.y);

  int indexOf(GridPos pos) => pos.y * width + pos.x;
  int indexOfXY(int x, int y) => y * width + x;
  GridPos posOf(int index) => GridPos(index % width, index ~/ width);

  TileKind tileAt(GridPos pos) => tiles[indexOf(pos)];
  TileKind tileAtXY(int x, int y) => tiles[y * width + x];
  TileKind tileAtIndex(int index) => tiles[index];

  EmitterDef? emitterById(String id) => _emittersById[id];
  EmitterDef? emitterAtIndex(int idx) => _emittersByIdx[idx];
  ReceiverDef? receiverById(String id) => _receiversById[id];
  ReceiverDef? receiverAtIndex(int idx) => _receiversByIdx[idx];
  PressurePlateDef? plateById(String id) => _platesById[id];
  PressurePlateDef? plateAtIndex(int idx) => _platesByIdx[idx];
  GateDef? gateById(String id) => _gatesById[id];
  GateDef? gateAtIndex(int idx) => _gatesByIdx[idx];

  /// Whether a static entity ID refers to a Receiver or Pressure Plate.
  bool isGateSourceId(String id) =>
      _receiversById.containsKey(id) || _platesById.containsKey(id);

  void _assertInBounds(GridPos pos, String label) {
    if (!inBounds(pos)) {
      throw ArgumentError('$label at $pos is out of bounds (${width}x$height)');
    }
  }

  void _validateConsistency() {
    _assertInBounds(initialPlayerPos, 'initialPlayerPos');

    for (final e in emitters) {
      if (tileAt(e.pos) != TileKind.emitter) {
        throw ArgumentError(
            'Emitter ${e.id} at ${e.pos} must sit on TileKind.emitter');
      }
    }
    for (final r in receivers) {
      if (tileAt(r.pos) != TileKind.receiver) {
        throw ArgumentError(
            'Receiver ${r.id} at ${r.pos} must sit on TileKind.receiver');
      }
    }
    for (final p in pressurePlates) {
      if (tileAt(p.pos) != TileKind.pressurePlate) {
        throw ArgumentError(
          'PressurePlate ${p.id} at ${p.pos} must sit on TileKind.pressurePlate',
        );
      }
    }
    for (final g in gates) {
      if (tileAt(g.pos) != TileKind.gate) {
        throw ArgumentError(
            'Gate ${g.id} at ${g.pos} must sit on TileKind.gate');
      }
      if (!isGateSourceId(g.primarySourceId)) {
        throw ArgumentError(
          'Gate ${g.id} references unknown primarySourceId: ${g.primarySourceId}',
        );
      }
      if (g.kind == GateKind.dualColor) {
        if (g.secondarySourceId == null ||
            !isGateSourceId(g.secondarySourceId!)) {
          throw ArgumentError(
            'DualColor Gate ${g.id} requires valid secondarySourceId',
          );
        }
      }
    }

    final occupiedByItem = <int>{};
    final itemIds = <String>{};
    for (final item in initialItems) {
      _assertInBounds(item.pos, 'Item ${item.id}');
      final idx = indexOf(item.pos);
      if (!tiles[idx].allowsItemPlacement) {
        throw ArgumentError(
          'Initial item ${item.id} at ${item.pos} cannot sit on ${tiles[idx].name}',
        );
      }
      if (!occupiedByItem.add(idx)) {
        throw ArgumentError('Multiple initial items on ${item.pos}');
      }
      if (!itemIds.add(item.id) ||
          _emittersById.containsKey(item.id) ||
          _receiversById.containsKey(item.id) ||
          _platesById.containsKey(item.id) ||
          _gatesById.containsKey(item.id)) {
        throw ArgumentError('Duplicate item id: ${item.id}');
      }
    }
    if (initialHeldItem != null && itemIds.contains(initialHeldItem!.id)) {
      throw ArgumentError(
          'Held item id duplicates placed item: ${initialHeldItem!.id}');
    }
    if (occupiedByItem.contains(indexOf(initialPlayerPos))) {
      throw ArgumentError('initialPlayerPos overlaps an initial placed item');
    }
  }

  static List<T> _sortedById<T>(List<T> items, String Function(T) idOf) {
    final copy = List<T>.of(items);
    copy.sort((a, b) => idOf(a).compareTo(idOf(b)));
    return copy;
  }
}
