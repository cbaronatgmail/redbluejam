import '../model/board_state.dart';
import '../model/entities.dart';
import '../model/enums.dart';
import '../model/grid_pos.dart';
import '../model/level_definition.dart';
import 'board_evaluator.dart';
import 'geometry.dart';

/// Result of attempting a player action during live gameplay.
final class ActionOutcome {
  const ActionOutcome.ok(this.state, this.equilibrium) : rejectionReason = null;

  const ActionOutcome.rejected(this.rejectionReason)
      : state = null,
        equilibrium = null;

  final BoardState? state;
  final BoardEquilibrium? equilibrium;
  final String? rejectionReason;

  bool get isOk => state != null;
}

/// Pure, validated single-step gameplay rules matching DESIGN.md Section 1.
final class GameRules {
  const GameRules._();

  static bool isSolved(LevelDefinition level, BoardState state) =>
      state.playerPos == level.exitPos;

  /// Whether cell [pos] is walkable under [equilibrium] and [isHoldingItem].
  static bool isWalkableCell({
    required LevelDefinition level,
    required BoardState state,
    required BoardEquilibrium equilibrium,
    required GridPos pos,
  }) {
    if (!level.inBounds(pos)) return false;
    if (state.itemAt(pos) != null) return false;

    final tile = level.tileAt(pos);
    return switch (tile) {
      TileKind.floor || TileKind.exit || TileKind.pressurePlate => true,
      TileKind.itemBarrier => !state.isHoldingItem,
      TileKind.gate =>
        equilibrium.isGateOpen(level.gateAtIndex(level.indexOf(pos))!.id),
      TileKind.wall ||
      TileKind.window ||
      TileKind.emitter ||
      TileKind.receiver =>
        false,
    };
  }

  /// Moves the player strictly 1 grid square in cardinal direction [dir].
  ///
  /// When stepping OFF a Pressure Plate, destination walkability is checked after
  /// the player's foot lifts off the plate (so an adjacent Inverted Gate can never
  /// trap the player on its own plate).
  static ActionOutcome stepCardinal(
    LevelDefinition level,
    BoardState state,
    Direction dir,
  ) {
    final target = state.playerPos.step(dir);
    if (!level.inBounds(target)) {
      return const ActionOutcome.rejected('Out of bounds');
    }

    // Evaluate destination state (foot lifted from old tile, placed on target).
    final nextState = state.copyWith(playerPos: target);
    final nextEq = BoardEvaluator.evaluate(
      level,
      nextState,
      includePlayerPlatePress: true,
    );

    if (!isWalkableCell(
      level: level,
      state: nextState,
      equilibrium: nextEq,
      pos: target,
    )) {
      return const ActionOutcome.rejected('Target tile is blocked');
    }

    return ActionOutcome.ok(nextState, nextEq);
  }

  /// Picks up the placed item at cardinally adjacent [targetPos], retaining its links by default.
  static ActionOutcome pickUp(
    LevelDefinition level,
    BoardState state,
    GridPos targetPos,
  ) {
    if (state.isHoldingItem) {
      return const ActionOutcome.rejected('Already holding an item');
    }
    if (!state.playerPos.isCardinallyAdjacentTo(targetPos)) {
      return const ActionOutcome.rejected(
          'Target tile is not cardinally adjacent');
    }

    final item = state.itemAt(targetPos);
    if (item == null) {
      return const ActionOutcome.rejected('No item on target tile');
    }

    // Retain all links (including symmetric links pointing to this item from other relays).
    final retainedLinks = <String>{...item.linkedTargetIds};
    final remainingItems = <PlacedItem>[];
    for (final other in state.placedItems) {
      if (other.id == item.id) continue;
      if (other.linkedTargetIds.contains(item.id)) {
        retainedLinks.add(other.id);
        final updatedOtherLinks = Set<String>.of(other.linkedTargetIds)
          ..remove(item.id);
        remainingItems.add(other.copyWith(linkedTargetIds: updatedOtherLinks));
      } else {
        remainingItems.add(other);
      }
    }

    final held = HeldItem(
      id: item.id,
      kind: item.kind,
      retainedLinks: retainedLinks,
      retainedJamTarget: item.jamTargetId,
    );

    final nextState = BoardState(
      playerPos: state.playerPos,
      heldItem: held,
      placedItems: remainingItems,
    );
    final nextEq = BoardEvaluator.evaluate(
      level,
      nextState,
      includePlayerPlatePress: true,
    );

    // Self-trap guard on Gate doorways (DESIGN.md Section 1.2).
    if (_wouldTrapPlayerInClosedGate(level, nextState, nextEq)) {
      return const ActionOutcome.rejected('Cannot close gate onto player');
    }

    return ActionOutcome.ok(nextState, nextEq);
  }

  /// Places the currently held item onto cardinally adjacent unoccupied Floor or Pressure Plate [targetPos].
  ///
  /// Retained links without Static Architectural Sightline from [targetPos] are
  /// automatically filtered out; links across dynamic obstacles (Gates, Crates, beams)
  /// are preserved.
  static ActionOutcome place(
    LevelDefinition level,
    BoardState state,
    GridPos targetPos, {
    Set<String>? overrideLinks,
    String? overrideJamTarget,
    bool useOverrideJamTarget = false,
  }) {
    final held = state.heldItem;
    if (held == null) {
      return const ActionOutcome.rejected('Not holding an item');
    }
    if (!state.playerPos.isCardinallyAdjacentTo(targetPos)) {
      return const ActionOutcome.rejected(
          'Target tile is not cardinally adjacent');
    }
    if (!level.inBounds(targetPos)) {
      return const ActionOutcome.rejected('Target out of bounds');
    }
    if (!level.tileAt(targetPos).allowsItemPlacement) {
      return const ActionOutcome.rejected(
        'Items can only be placed on unoccupied Floor or Pressure Plate tiles',
      );
    }
    if (state.itemAt(targetPos) != null) {
      return const ActionOutcome.rejected('Target tile is already occupied');
    }

    final rawLinks = overrideLinks ?? held.retainedLinks;
    final filteredLinks = <String>{};
    if (held.kind.isOpticalRelay) {
      for (final targetId in rawLinks) {
        if (targetId == held.id) continue;
        final otherPos = _opticalNodePos(level, state.placedItems, targetId);
        if (otherPos == null) continue;
        if (Geometry.hasStaticArchitecturalSightline(
          level: level,
          posA: targetPos,
          posB: otherPos,
          excludeIdA: held.id,
          excludeIdB: targetId,
        )) {
          filteredLinks.add(targetId);
        }
      }
    }

    String? jamTarget;
    if (held.kind == ToolKind.jammer) {
      final candidate =
          useOverrideJamTarget ? overrideJamTarget : held.retainedJamTarget;
      if (candidate != null &&
          isValidJamTarget(level, state.placedItems, candidate)) {
        jamTarget = candidate;
      }
    }

    final placed = PlacedItem(
      id: held.id,
      kind: held.kind,
      pos: targetPos,
      linkedTargetIds: filteredLinks,
      jamTargetId: jamTarget,
    );

    final nextState = BoardState(
      playerPos: state.playerPos,
      heldItem: null,
      placedItems: [...state.placedItems, placed],
    );
    final nextEq = BoardEvaluator.evaluate(
      level,
      nextState,
      includePlayerPlatePress: true,
    );

    if (_wouldTrapPlayerInClosedGate(level, nextState, nextEq)) {
      return const ActionOutcome.rejected('Cannot close gate onto player');
    }

    return ActionOutcome.ok(nextState, nextEq);
  }

  /// Toggles a link or jam target on the currently held tool (for UI link configuration).
  static BoardState toggleHeldTarget(
    LevelDefinition level,
    BoardState state,
    String targetId,
  ) {
    final held = state.heldItem;
    if (held == null || targetId == held.id) return state;

    if (held.kind.isOpticalRelay) {
      if (_opticalNodePos(level, state.placedItems, targetId) == null) {
        return state;
      }
      final updated = Set<String>.of(held.retainedLinks);
      if (!updated.remove(targetId)) {
        updated.add(targetId);
      }
      return state.copyWith(heldItem: held.copyWith(retainedLinks: updated));
    }

    if (held.kind == ToolKind.jammer) {
      if (!isValidJamTarget(level, state.placedItems, targetId)) return state;
      final nextTarget = held.retainedJamTarget == targetId ? null : targetId;
      return state.copyWith(
        heldItem: held.copyWith(
          retainedJamTarget: nextTarget,
          clearJamTarget: nextTarget == null,
        ),
      );
    }

    return state;
  }

  /// Clears all retained links/jam target on the currently held tool.
  static BoardState clearHeldLinks(BoardState state) {
    final held = state.heldItem;
    if (held == null) return state;
    return state.copyWith(heldItem: held.cleared());
  }

  static bool isValidJamTarget(
    LevelDefinition level,
    List<PlacedItem> placedItems,
    String targetId,
  ) {
    if (level.gateById(targetId) != null) return true;
    if (level.emitterById(targetId) != null) return true;
    for (final item in placedItems) {
      if (item.id == targetId && item.kind.isOpticalRelay) return true;
    }
    return false;
  }

  static GridPos? _opticalNodePos(
    LevelDefinition level,
    List<PlacedItem> placedItems,
    String nodeId,
  ) {
    final e = level.emitterById(nodeId);
    if (e != null) return e.pos;
    final r = level.receiverById(nodeId);
    if (r != null) return r.pos;
    for (final item in placedItems) {
      if (item.id == nodeId && item.kind.isOpticalRelay) return item.pos;
    }
    return null;
  }

  static bool _wouldTrapPlayerInClosedGate(
    LevelDefinition level,
    BoardState state,
    BoardEquilibrium eq,
  ) {
    final idx = level.indexOf(state.playerPos);
    if (level.tileAtIndex(idx) != TileKind.gate) return false;
    final gate = level.gateAtIndex(idx)!;
    return !eq.isGateOpen(gate.id);
  }
}
