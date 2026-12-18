import 'dart:collection';

import '../model/board_state.dart';
import '../model/enums.dart';
import '../model/grid_pos.dart';
import '../model/level_definition.dart';

/// Walkable connected-component reachability result from a starting cell.
final class WalkableZone {
  WalkableZone({
    required this.canonicalId,
    required Set<int> cellIndices,
  }) : cellIndices = Set.unmodifiable(cellIndices);

  /// Lexicographically smallest cell index `(y * width + x)` inside this zone.
  final int canonicalId;
  final Set<int> cellIndices;

  bool containsIndex(int index) => cellIndices.contains(index);
}

/// 4-way cardinal flood-fill reachability and shortest-path utilities.
final class Reachability {
  const Reachability._();

  /// Returns `true` iff cell [index] is walkable under [equilibrium], [occupiedCells],
  /// and [holdingItem].
  static bool isWalkableIndex({
    required LevelDefinition level,
    required BoardEquilibrium equilibrium,
    required Set<int> occupiedCells,
    required bool holdingItem,
    required int index,
  }) {
    if (occupiedCells.contains(index)) return false;
    final tile = level.tileAtIndex(index);
    return switch (tile) {
      TileKind.floor || TileKind.exit || TileKind.pressurePlate => true,
      TileKind.itemBarrier => !holdingItem,
      TileKind.gate => equilibrium.isGateOpen(level.gateAtIndex(index)!.id),
      TileKind.wall ||
      TileKind.window ||
      TileKind.emitter ||
      TileKind.receiver =>
        false,
    };
  }

  /// Computes the connected walkable zone containing [startPos].
  static WalkableZone computeZone({
    required LevelDefinition level,
    required BoardEquilibrium equilibrium,
    required Set<int> occupiedCells,
    required bool holdingItem,
    required GridPos startPos,
  }) {
    final startIdx = level.indexOf(startPos);
    final visited = <int>{startIdx};
    final queue = Queue<int>()..add(startIdx);
    var minIdx = startIdx;

    while (queue.isNotEmpty) {
      final curr = queue.removeFirst();
      final x = curr % level.width;
      final y = curr ~/ level.width;

      void tryVisit(int nx, int ny) {
        if (nx < 0 || nx >= level.width || ny < 0 || ny >= level.height) return;
        final nextIdx = ny * level.width + nx;
        if (visited.contains(nextIdx)) return;
        if (!isWalkableIndex(
          level: level,
          equilibrium: equilibrium,
          occupiedCells: occupiedCells,
          holdingItem: holdingItem,
          index: nextIdx,
        )) {
          return;
        }
        visited.add(nextIdx);
        if (nextIdx < minIdx) minIdx = nextIdx;
        queue.add(nextIdx);
      }

      tryVisit(x, y - 1);
      tryVisit(x, y + 1);
      tryVisit(x + 1, y);
      tryVisit(x - 1, y);
    }

    return WalkableZone(canonicalId: minIdx, cellIndices: visited);
  }

  /// Returns `true` if blocking [cellIdx] would disconnect any of its walkable
  /// neighbors inside [zone] (i.e. [cellIdx] is a corridor choke / cut vertex).
  static bool isZoneChokeCell({
    required LevelDefinition level,
    required WalkableZone zone,
    required int cellIdx,
  }) {
    if (!zone.containsIndex(cellIdx)) return false;
    final x = cellIdx % level.width;
    final y = cellIdx ~/ level.width;
    final neighbors = <int>[];
    for (final (nx, ny) in [
      (x, y - 1),
      (x, y + 1),
      (x + 1, y),
      (x - 1, y),
    ]) {
      if (nx < 0 || nx >= level.width || ny < 0 || ny >= level.height) continue;
      final nIdx = ny * level.width + nx;
      if (zone.containsIndex(nIdx)) neighbors.add(nIdx);
    }
    if (neighbors.length <= 1) return false;

    // BFS from neighbors[0] within zone \ {cellIdx} to verify all other neighbors stay reachable.
    final seen = <int>{neighbors.first};
    final queue = Queue<int>()..add(neighbors.first);
    var reachedNeighbors = 1;

    while (queue.isNotEmpty) {
      final curr = queue.removeFirst();
      final cx = curr % level.width;
      final cy = curr ~/ level.width;
      for (final (nx, ny) in [
        (cx, cy - 1),
        (cx, cy + 1),
        (cx + 1, cy),
        (cx - 1, cy),
      ]) {
        if (nx < 0 || nx >= level.width || ny < 0 || ny >= level.height) {
          continue;
        }
        final nIdx = ny * level.width + nx;
        if (nIdx == cellIdx || !zone.containsIndex(nIdx) || !seen.add(nIdx)) {
          continue;
        }
        if (neighbors.contains(nIdx)) {
          reachedNeighbors++;
          if (reachedNeighbors == neighbors.length) return false;
        }
        queue.add(nIdx);
      }
    }

    return reachedNeighbors < neighbors.length;
  }

  /// Computes a shortest 4-way cardinal tile path from [start] to [goal]
  /// (including [start] and [goal]), or `null` if unreachable.
  static List<GridPos>? findShortestPath({
    required LevelDefinition level,
    required BoardEquilibrium equilibrium,
    required Set<int> occupiedCells,
    required bool holdingItem,
    required GridPos start,
    required GridPos goal,
  }) {
    if (start == goal) return [start];
    final startIdx = level.indexOf(start);
    final goalIdx = level.indexOf(goal);

    if (!isWalkableIndex(
      level: level,
      equilibrium: equilibrium,
      occupiedCells: occupiedCells,
      holdingItem: holdingItem,
      index: goalIdx,
    )) {
      return null;
    }

    final parent = <int, int>{startIdx: -1};
    final queue = Queue<int>()..add(startIdx);

    while (queue.isNotEmpty) {
      final curr = queue.removeFirst();
      final cx = curr % level.width;
      final cy = curr ~/ level.width;

      for (final (nx, ny) in [
        (cx, cy - 1),
        (cx, cy + 1),
        (cx + 1, cy),
        (cx - 1, cy),
      ]) {
        if (nx < 0 || nx >= level.width || ny < 0 || ny >= level.height) {
          continue;
        }
        final nIdx = ny * level.width + nx;
        if (parent.containsKey(nIdx)) continue;
        if (!isWalkableIndex(
          level: level,
          equilibrium: equilibrium,
          occupiedCells: occupiedCells,
          holdingItem: holdingItem,
          index: nIdx,
        )) {
          continue;
        }
        parent[nIdx] = curr;
        if (nIdx == goalIdx) {
          final path = <GridPos>[];
          var trace = goalIdx;
          while (trace != -1) {
            path.add(level.posOf(trace));
            trace = parent[trace]!;
          }
          return path.reversed.toList(growable: false);
        }
        queue.add(nIdx);
      }
    }

    return null;
  }
}
