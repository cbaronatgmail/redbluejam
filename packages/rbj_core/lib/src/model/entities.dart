import 'enums.dart';
import 'grid_pos.dart';

/// Static laser source (`hop = 0`) on the board.
final class EmitterDef {
  EmitterDef({
    required this.id,
    required this.pos,
    required this.color,
    Set<String> fixedTargetIds = const {},
  }) : fixedTargetIds = Set.unmodifiable(fixedTargetIds);

  final String id;
  final GridPos pos;
  final LaserColor color;

  /// Optional pre-wired target IDs (e.g., fixed hallway beams active from turn 0).
  final Set<String> fixedTargetIds;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EmitterDef &&
          id == other.id &&
          pos == other.pos &&
          color == other.color &&
          _setEquals(fixedTargetIds, other.fixedTargetIds);

  @override
  int get hashCode =>
      Object.hash(id, pos, color, Object.hashAllUnordered(fixedTargetIds));
}

/// Static color-keyed laser sensor wired to one or more Gates via [badge].
final class ReceiverDef {
  const ReceiverDef({
    required this.id,
    required this.pos,
    required this.color,
    required this.badge,
  });

  final String id;
  final GridPos pos;
  final LaserColor color;
  final BadgeShape badge;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReceiverDef &&
          id == other.id &&
          pos == other.pos &&
          color == other.color &&
          badge == other.badge;

  @override
  int get hashCode => Object.hash(id, pos, color, badge);
}

/// Static floor switch activated by placed items or temporarily by the player standing on it.
final class PressurePlateDef {
  const PressurePlateDef({
    required this.id,
    required this.pos,
    required this.badge,
  });

  final String id;
  final GridPos pos;
  final BadgeShape badge;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PressurePlateDef &&
          id == other.id &&
          pos == other.pos &&
          badge == other.badge;

  @override
  int get hashCode => Object.hash(id, pos, badge);
}

/// Static doorway gate wired directly to 1 (Standard/Inverted) or 2 (Dual-Color) source IDs.
final class GateDef {
  const GateDef({
    required this.id,
    required this.pos,
    required this.kind,
    required this.orientation,
    required this.primarySourceId,
    this.secondarySourceId,
  });

  final String id;
  final GridPos pos;
  final GateKind kind;
  final GateOrientation orientation;

  /// Receiver or Pressure Plate ID driving Standard/Inverted gates, or the Red input for Dual-Color.
  final String primarySourceId;

  /// Second Receiver or Pressure Plate ID (Blue input), required iff [kind] == [GateKind.dualColor].
  final String? secondarySourceId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GateDef &&
          id == other.id &&
          pos == other.pos &&
          kind == other.kind &&
          orientation == other.orientation &&
          primarySourceId == other.primarySourceId &&
          secondarySourceId == other.secondarySourceId;

  @override
  int get hashCode => Object.hash(
        id,
        pos,
        kind,
        orientation,
        primarySourceId,
        secondarySourceId,
      );
}

/// A carryable tool or crate currently placed on an unoccupied Floor or Pressure Plate tile.
final class PlacedItem {
  PlacedItem({
    required this.id,
    required this.kind,
    required this.pos,
    Set<String> linkedTargetIds = const {},
    this.jamTargetId,
  }) : linkedTargetIds = Set.unmodifiable(linkedTargetIds);

  final String id;
  final ToolKind kind;
  final GridPos pos;

  /// Configured target node IDs for [ToolKind.connector] and [ToolKind.colorConverter].
  final Set<String> linkedTargetIds;

  /// Configured single target ID for [ToolKind.jammer].
  final String? jamTargetId;

  PlacedItem copyWith({
    GridPos? pos,
    Set<String>? linkedTargetIds,
    String? jamTargetId,
    bool clearJamTarget = false,
  }) =>
      PlacedItem(
        id: id,
        kind: kind,
        pos: pos ?? this.pos,
        linkedTargetIds: linkedTargetIds ?? this.linkedTargetIds,
        jamTargetId: clearJamTarget ? null : (jamTargetId ?? this.jamTargetId),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlacedItem &&
          id == other.id &&
          kind == other.kind &&
          pos == other.pos &&
          jamTargetId == other.jamTargetId &&
          _setEquals(linkedTargetIds, other.linkedTargetIds);

  @override
  int get hashCode => Object.hash(
        id,
        kind,
        pos,
        jamTargetId,
        Object.hashAllUnordered(linkedTargetIds),
      );

  @override
  String toString() =>
      'PlacedItem($id, ${kind.name}, $pos, links=$linkedTargetIds, jam=$jamTargetId)';
}

/// A carryable item currently held by the player (retains links/target by default).
final class HeldItem {
  HeldItem({
    required this.id,
    required this.kind,
    Set<String> retainedLinks = const {},
    this.retainedJamTarget,
  }) : retainedLinks = Set.unmodifiable(retainedLinks);

  final String id;
  final ToolKind kind;
  final Set<String> retainedLinks;
  final String? retainedJamTarget;

  HeldItem cleared() => HeldItem(id: id, kind: kind);

  HeldItem copyWith({
    Set<String>? retainedLinks,
    String? retainedJamTarget,
    bool clearJamTarget = false,
  }) =>
      HeldItem(
        id: id,
        kind: kind,
        retainedLinks: retainedLinks ?? this.retainedLinks,
        retainedJamTarget: clearJamTarget
            ? null
            : (retainedJamTarget ?? this.retainedJamTarget),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HeldItem &&
          id == other.id &&
          kind == other.kind &&
          retainedJamTarget == other.retainedJamTarget &&
          _setEquals(retainedLinks, other.retainedLinks);

  @override
  int get hashCode => Object.hash(
        id,
        kind,
        retainedJamTarget,
        Object.hashAllUnordered(retainedLinks),
      );

  @override
  String toString() =>
      'HeldItem($id, ${kind.name}, links=$retainedLinks, jam=$retainedJamTarget)';
}

bool _setEquals<T>(Set<T> a, Set<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final e in a) {
    if (!b.contains(e)) return false;
  }
  return true;
}
