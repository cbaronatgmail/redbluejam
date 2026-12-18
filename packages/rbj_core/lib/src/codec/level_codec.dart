import 'dart:convert';

import '../model/entities.dart';
import '../model/enums.dart';
import '../model/grid_pos.dart';
import '../model/level_definition.dart';

/// Canonical JSON serializer / deserializer for [LevelDefinition].
///
/// Supports compact single-char ASCII row encoding in JSON (`rows`) alongside
/// explicit fixture metadata (`emitters`, `receivers`, `pressurePlates`,
/// `gates`, `items`).
final class LevelCodec {
  const LevelCodec._();

  static const Map<TileKind, String> _tileToChar = {
    TileKind.floor: '.',
    TileKind.wall: '#',
    TileKind.window: 'W',
    TileKind.itemBarrier: 'I',
    TileKind.exit: 'X',
    TileKind.pressurePlate: 'P',
    TileKind.emitter: 'E',
    TileKind.receiver: 'R',
    TileKind.gate: 'G',
  };

  static final Map<String, TileKind> _charToTile = {
    for (final entry in _tileToChar.entries) entry.value: entry.key,
  };

  static Map<String, Object?> toJson(LevelDefinition level) {
    final rows = <String>[];
    for (var y = 0; y < level.height; y++) {
      final buf = StringBuffer();
      for (var x = 0; x < level.width; x++) {
        buf.write(_tileToChar[level.tileAtXY(x, y)]!);
      }
      rows.add(buf.toString());
    }

    return {
      'id': level.id,
      if (level.name.isNotEmpty) 'name': level.name,
      'width': level.width,
      'height': level.height,
      'rows': rows,
      'player': level.initialPlayerPos.toJson(),
      'emitters': [
        for (final e in level.emitters)
          {
            'id': e.id,
            'pos': e.pos.toJson(),
            'color': e.color.name,
            if (e.fixedTargetIds.isNotEmpty)
              'fixedTargets': (e.fixedTargetIds.toList()..sort()),
          },
      ],
      'receivers': [
        for (final r in level.receivers)
          {
            'id': r.id,
            'pos': r.pos.toJson(),
            'color': r.color.name,
            'badge': r.badge.name,
          },
      ],
      'pressurePlates': [
        for (final p in level.pressurePlates)
          {
            'id': p.id,
            'pos': p.pos.toJson(),
            'badge': p.badge.name,
          },
      ],
      'gates': [
        for (final g in level.gates)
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
        for (final item in level.initialItems)
          {
            'id': item.id,
            'kind': item.kind.name,
            'pos': item.pos.toJson(),
            if (item.linkedTargetIds.isNotEmpty)
              'links': (item.linkedTargetIds.toList()..sort()),
            if (item.jamTargetId != null) 'jamTarget': item.jamTargetId,
          },
      ],
      if (level.initialHeldItem != null)
        'heldItem': {
          'id': level.initialHeldItem!.id,
          'kind': level.initialHeldItem!.kind.name,
          if (level.initialHeldItem!.retainedLinks.isNotEmpty)
            'links': (level.initialHeldItem!.retainedLinks.toList()..sort()),
          if (level.initialHeldItem!.retainedJamTarget != null)
            'jamTarget': level.initialHeldItem!.retainedJamTarget,
        },
    };
  }

  static String encodePretty(LevelDefinition level) =>
      const JsonEncoder.withIndent('  ').convert(toJson(level));

  static LevelDefinition decode(String source) =>
      fromJson(jsonDecode(source) as Map<String, Object?>);

  static LevelDefinition fromJson(Map<String, Object?> json) {
    final id = json['id'] as String;
    final name = (json['name'] as String?) ?? '';
    final width = (json['width'] as num).toInt();
    final height = (json['height'] as num).toInt();
    final rows = (json['rows'] as List<Object?>).cast<String>();
    if (rows.length != height) {
      throw FormatException('Expected $height rows, got ${rows.length}');
    }

    final tiles = <TileKind>[];
    for (var y = 0; y < height; y++) {
      final row = rows[y];
      if (row.length != width) {
        throw FormatException(
            'Row $y expected length $width, got ${row.length}');
      }
      for (var x = 0; x < width; x++) {
        final ch = row[x];
        final tile = _charToTile[ch];
        if (tile == null) {
          throw FormatException('Unknown tile char "$ch" at ($x, $y)');
        }
        tiles.add(tile);
      }
    }

    final emitters = <EmitterDef>[
      for (final raw in (json['emitters'] as List<Object?>? ?? const []))
        _parseEmitter(raw as Map<String, Object?>),
    ];
    final receivers = <ReceiverDef>[
      for (final raw in (json['receivers'] as List<Object?>? ?? const []))
        _parseReceiver(raw as Map<String, Object?>),
    ];
    final pressurePlates = <PressurePlateDef>[
      for (final raw in (json['pressurePlates'] as List<Object?>? ?? const []))
        _parsePlate(raw as Map<String, Object?>),
    ];
    final gates = <GateDef>[
      for (final raw in (json['gates'] as List<Object?>? ?? const []))
        _parseGate(raw as Map<String, Object?>),
    ];
    final items = <PlacedItem>[
      for (final raw in (json['items'] as List<Object?>? ?? const []))
        _parseItem(raw as Map<String, Object?>),
    ];

    final heldRaw = json['heldItem'] as Map<String, Object?>?;
    final heldItem = heldRaw == null ? null : _parseHeldItem(heldRaw);

    return LevelDefinition(
      id: id,
      name: name,
      width: width,
      height: height,
      tiles: tiles,
      emitters: emitters,
      receivers: receivers,
      pressurePlates: pressurePlates,
      gates: gates,
      initialPlayerPos:
          GridPos.fromJson(json['player'] as Map<String, Object?>),
      initialItems: items,
      initialHeldItem: heldItem,
    );
  }

  static EmitterDef _parseEmitter(Map<String, Object?> m) => EmitterDef(
        id: m['id'] as String,
        pos: GridPos.fromJson(m['pos'] as Map<String, Object?>),
        color: LaserColor.values.byName(m['color'] as String),
        fixedTargetIds: {
          for (final t in (m['fixedTargets'] as List<Object?>? ?? const []))
            t as String,
        },
      );

  static ReceiverDef _parseReceiver(Map<String, Object?> m) => ReceiverDef(
        id: m['id'] as String,
        pos: GridPos.fromJson(m['pos'] as Map<String, Object?>),
        color: LaserColor.values.byName(m['color'] as String),
        badge: BadgeShape.values.byName(m['badge'] as String),
      );

  static PressurePlateDef _parsePlate(Map<String, Object?> m) =>
      PressurePlateDef(
        id: m['id'] as String,
        pos: GridPos.fromJson(m['pos'] as Map<String, Object?>),
        badge: BadgeShape.values.byName(m['badge'] as String),
      );

  static GateDef _parseGate(Map<String, Object?> m) => GateDef(
        id: m['id'] as String,
        pos: GridPos.fromJson(m['pos'] as Map<String, Object?>),
        kind: GateKind.values.byName(m['kind'] as String),
        orientation: GateOrientation.values.byName(m['orientation'] as String),
        primarySourceId: m['primarySource'] as String,
        secondarySourceId: m['secondarySource'] as String?,
      );

  static PlacedItem _parseItem(Map<String, Object?> m) => PlacedItem(
        id: m['id'] as String,
        kind: ToolKind.values.byName(m['kind'] as String),
        pos: GridPos.fromJson(m['pos'] as Map<String, Object?>),
        linkedTargetIds: {
          for (final l in (m['links'] as List<Object?>? ?? const []))
            l as String,
        },
        jamTargetId: m['jamTarget'] as String?,
      );

  static HeldItem _parseHeldItem(Map<String, Object?> m) => HeldItem(
        id: m['id'] as String,
        kind: ToolKind.values.byName(m['kind'] as String),
        retainedLinks: {
          for (final l in (m['links'] as List<Object?>? ?? const []))
            l as String,
        },
        retainedJamTarget: m['jamTarget'] as String?,
      );
}
