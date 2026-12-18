import 'entities.dart';
import 'enums.dart';
import 'grid_pos.dart';
import 'level_definition.dart';

/// Mutable-free runtime puzzle state (player position, held item, and placed items).
final class BoardState {
  BoardState({
    required this.playerPos,
    this.heldItem,
    required List<PlacedItem> placedItems,
  }) : placedItems = List.unmodifiable(_sorted(placedItems));

  factory BoardState.initial(LevelDefinition level) => BoardState(
        playerPos: level.initialPlayerPos,
        heldItem: level.initialHeldItem,
        placedItems: level.initialItems,
      );

  final GridPos playerPos;
  final HeldItem? heldItem;
  final List<PlacedItem> placedItems;

  bool get isHoldingItem => heldItem != null;

  PlacedItem? itemAt(GridPos pos) {
    for (final item in placedItems) {
      if (item.pos == pos) return item;
    }
    return null;
  }

  PlacedItem? itemById(String id) {
    for (final item in placedItems) {
      if (item.id == id) return item;
    }
    return null;
  }

  BoardState copyWith({
    GridPos? playerPos,
    HeldItem? heldItem,
    bool clearHeldItem = false,
    List<PlacedItem>? placedItems,
  }) =>
      BoardState(
        playerPos: playerPos ?? this.playerPos,
        heldItem: clearHeldItem ? null : (heldItem ?? this.heldItem),
        placedItems: placedItems ?? this.placedItems,
      );

  static List<PlacedItem> _sorted(List<PlacedItem> items) {
    final copy = List<PlacedItem>.of(items);
    copy.sort((a, b) => a.id.compareTo(b.id));
    return copy;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! BoardState) return false;
    if (playerPos != other.playerPos || heldItem != other.heldItem) {
      return false;
    }
    if (placedItems.length != other.placedItems.length) return false;
    for (var i = 0; i < placedItems.length; i++) {
      if (placedItems[i] != other.placedItems[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(playerPos, heldItem, Object.hashAll(placedItems));
}

/// Output state of a laser node (`Emitter`, `Connector`, or `ColorConverter`).
enum LaserOutputKind {
  off,
  active,
  neutralized,
  faulted,
}

final class NodeLaserOutput {
  const NodeLaserOutput._({
    required this.kind,
    this.color,
    this.hop,
  });

  const NodeLaserOutput.off() : this._(kind: LaserOutputKind.off);

  const NodeLaserOutput.neutralized()
      : this._(kind: LaserOutputKind.neutralized);

  const NodeLaserOutput.faulted() : this._(kind: LaserOutputKind.faulted);

  const NodeLaserOutput.active(LaserColor color, int hop)
      : this._(kind: LaserOutputKind.active, color: color, hop: hop);

  final LaserOutputKind kind;
  final LaserColor? color;
  final int? hop;

  bool get isActive => kind == LaserOutputKind.active;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NodeLaserOutput &&
          kind == other.kind &&
          color == other.color &&
          hop == other.hop;

  @override
  int get hashCode => Object.hash(kind, color, hop);

  @override
  String toString() => switch (kind) {
        LaserOutputKind.off => 'Off',
        LaserOutputKind.neutralized => 'Neutralized',
        LaserOutputKind.faulted => 'Faulted',
        LaserOutputKind.active => '${color!.name}@$hop',
      };
}

/// A resolved geometric beam segment produced by the stateless evaluator.
final class LaserSegment {
  const LaserSegment({
    required this.fromId,
    required this.toId,
    required this.start,
    required this.end,
    required this.color,
    required this.hop,
    required this.reachedTarget,
    required this.cutByCrossing,
  });

  final String fromId;
  final String toId;
  final Vec2 start;
  final Vec2 end;
  final LaserColor color;
  final int hop;
  final bool reachedTarget;
  final bool cutByCrossing;

  @override
  String toString() =>
      'Laser($fromId->$toId ${color.name}@$hop $start..$end reached=$reachedTarget cut=$cutByCrossing)';
}

/// A resolved Jammer wireless ray from Jammer center to the chosen visible sample point.
final class JammerRay {
  const JammerRay({
    required this.jammerId,
    required this.targetId,
    required this.start,
    required this.end,
  });

  final String jammerId;
  final String targetId;
  final Vec2 start;
  final Vec2 end;
}

/// Complete deterministic equilibrium produced by evaluating a board layout.
final class BoardEquilibrium {
  BoardEquilibrium({
    required Map<String, bool> plateActive,
    required Set<String> jammedIds,
    required Map<String, JammerRay> activeJammerRays,
    required Map<String, NodeLaserOutput> nodeOutputs,
    required List<LaserSegment> laserSegments,
    required Map<String, bool> receiverActive,
    required Map<String, bool> gateOpen,
    required Set<String> faultedGateIds,
    required Set<String> faultedReceiverIds,
    required Set<String> faultedNodeIds,
    required this.convergedTicks,
    required this.hadCycleFault,
  })  : plateActive = Map.unmodifiable(plateActive),
        jammedIds = Set.unmodifiable(jammedIds),
        activeJammerRays = Map.unmodifiable(activeJammerRays),
        nodeOutputs = Map.unmodifiable(nodeOutputs),
        laserSegments = List.unmodifiable(laserSegments),
        receiverActive = Map.unmodifiable(receiverActive),
        gateOpen = Map.unmodifiable(gateOpen),
        faultedGateIds = Set.unmodifiable(faultedGateIds),
        faultedReceiverIds = Set.unmodifiable(faultedReceiverIds),
        faultedNodeIds = Set.unmodifiable(faultedNodeIds);

  final Map<String, bool> plateActive;
  final Set<String> jammedIds;
  final Map<String, JammerRay> activeJammerRays;
  final Map<String, NodeLaserOutput> nodeOutputs;
  final List<LaserSegment> laserSegments;
  final Map<String, bool> receiverActive;
  final Map<String, bool> gateOpen;
  final Set<String> faultedGateIds;
  final Set<String> faultedReceiverIds;
  final Set<String> faultedNodeIds;
  final int convergedTicks;
  final bool hadCycleFault;

  bool isGateOpen(String gateId) => gateOpen[gateId] ?? false;
  bool isReceiverActive(String receiverId) =>
      receiverActive[receiverId] ?? false;
  bool isPlateActive(String plateId) => plateActive[plateId] ?? false;
  bool isJammed(String entityId) => jammedIds.contains(entityId);
}
