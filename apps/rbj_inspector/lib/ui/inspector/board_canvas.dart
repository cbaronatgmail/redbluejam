import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rbj_core/rbj_core.dart';

/// Dark-background schematic 2D board renderer for Red Blue Jam with crisp
/// geometric laser beams, crossing sparks, 5-point Jammer rays, shape badges,
/// and live dotted hover placement previews.
class BoardCanvas extends StatelessWidget {
  const BoardCanvas({
    super.key,
    required this.level,
    required this.boardState,
    required this.equilibrium,
    this.hoverTile,
    this.previewEquilibrium,
    required this.onTapTile,
    required this.onHoverTile,
  });

  final LevelDefinition level;
  final BoardState boardState;
  final BoardEquilibrium equilibrium;
  final GridPos? hoverTile;
  final BoardEquilibrium? previewEquilibrium;
  final ValueChanged<GridPos> onTapTile;
  final ValueChanged<GridPos?> onHoverTile;

  GridPos? _offsetToGrid(Offset localPos, Size size) {
    final cellSize = math.min(
      size.width / level.width,
      size.height / level.height,
    );
    final boardW = cellSize * level.width;
    final boardH = cellSize * level.height;
    final originX = (size.width - boardW) / 2;
    final originY = (size.height - boardH) / 2;

    final gx = ((localPos.dx - originX) / cellSize).floor();
    final gy = ((localPos.dy - originY) / cellSize).floor();
    if (gx < 0 || gx >= level.width || gy < 0 || gy >= level.height) {
      return null;
    }
    return GridPos(gx, gy);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (ev) => onHoverTile(_offsetToGrid(ev.localPosition, size)),
          onExit: (_) => onHoverTile(null),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerMove: (ev) {
              onHoverTile(_offsetToGrid(ev.localPosition, size));
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                final pos = _offsetToGrid(details.localPosition, size);
                if (pos != null) onTapTile(pos);
              },
              child: CustomPaint(
                size: size,
                painter: _BoardPainter(
                  level: level,
                  boardState: boardState,
                  equilibrium: equilibrium,
                  hoverTile: hoverTile,
                  previewEquilibrium: previewEquilibrium,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BoardPainter extends CustomPainter {
  const _BoardPainter({
    required this.level,
    required this.boardState,
    required this.equilibrium,
    required this.hoverTile,
    required this.previewEquilibrium,
  });

  final LevelDefinition level;
  final BoardState boardState;
  final BoardEquilibrium equilibrium;
  final GridPos? hoverTile;
  final BoardEquilibrium? previewEquilibrium;

  static const Color _bgColor = Color(0xFF0B0E14);
  static const Color _floorColor = Color(0xFF151A24);
  static const Color _wallFill = Color(0xFF283042);
  static const Color _wallStroke = Color(0xFF3E4A63);
  static const Color _redBeam = Color(0xFFFF3860);
  static const Color _blueBeam = Color(0xFF38A1FF);
  static const Color _jamColor = Color(0xFFC77DFF);
  static const Color _exitColor = Color(0xFF2EE59D);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _bgColor);

    final cellSize = math.min(
      size.width / level.width,
      size.height / level.height,
    );
    final boardW = cellSize * level.width;
    final boardH = cellSize * level.height;
    final origin = Offset(
      (size.width - boardW) / 2,
      (size.height - boardH) / 2,
    );

    canvas.save();
    canvas.translate(origin.dx, origin.dy);

    // 1. Base static tiles.
    for (var y = 0; y < level.height; y++) {
      for (var x = 0; x < level.width; x++) {
        final rect =
            Rect.fromLTWH(x * cellSize, y * cellSize, cellSize, cellSize);
        final idx = level.indexOfXY(x, y);
        final tile = level.tileAtIndex(idx);
        _drawBaseTile(canvas, rect, idx, tile, cellSize);
      }
    }

    // 2. Active Jammer wireless rays (drawn beneath lasers).
    for (final ray in equilibrium.activeJammerRays.values) {
      _drawDashedLine(
        canvas,
        Offset(ray.start.x * cellSize, ray.start.y * cellSize),
        Offset(ray.end.x * cellSize, ray.end.y * cellSize),
        Paint()
          ..color = _jamColor.withValues(alpha: 0.85)
          ..strokeWidth = cellSize * 0.065
          ..strokeCap = StrokeCap.round,
        dashLength: cellSize * 0.16,
        gapLength: cellSize * 0.10,
      );
    }

    // 3. Crisp geometric laser beams + crossing sparks.
    for (final seg in equilibrium.laserSegments) {
      final p1 = Offset(seg.start.x * cellSize, seg.start.y * cellSize);
      final p2 = Offset(seg.end.x * cellSize, seg.end.y * cellSize);
      final baseCol = seg.color == LaserColor.red ? _redBeam : _blueBeam;

      // Soft outer glow.
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = baseCol.withValues(alpha: 0.30)
          ..strokeWidth = cellSize * 0.18
          ..strokeCap = StrokeCap.round,
      );
      // Main crisp beam.
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = baseCol
          ..strokeWidth = cellSize * 0.08
          ..strokeCap = StrokeCap.round,
      );
      // Bright white hot core.
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.78)
          ..strokeWidth = cellSize * 0.025
          ..strokeCap = StrokeCap.round,
      );

      if (seg.cutByCrossing) {
        _drawSpark(canvas, p2, cellSize * 0.16);
      }
    }

    // 4. Live dotted hover placement preview (when holding a tool over a valid floor/plate).
    if (hoverTile != null && boardState.isHoldingItem) {
      final hRect = Rect.fromLTWH(
        hoverTile!.x * cellSize,
        hoverTile!.y * cellSize,
        cellSize,
        cellSize,
      );
      final validPlace = level.tileAt(hoverTile!).allowsItemPlacement &&
          boardState.itemAt(hoverTile!) == null;
      canvas.drawRect(
        hRect.deflate(2),
        Paint()
          ..color = (validPlace ? _exitColor : _redBeam).withValues(alpha: 0.22)
          ..style = PaintingStyle.fill,
      );
      canvas.drawRect(
        hRect.deflate(2),
        Paint()
          ..color = (validPlace ? _exitColor : _redBeam).withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

      if (validPlace && previewEquilibrium != null) {
        final heldId = boardState.heldItem!.id;
        for (final seg in previewEquilibrium!.laserSegments) {
          if (seg.fromId != heldId && seg.toId != heldId) continue;
          final col = seg.color == LaserColor.red ? _redBeam : _blueBeam;
          _drawDashedLine(
            canvas,
            Offset(seg.start.x * cellSize, seg.start.y * cellSize),
            Offset(seg.end.x * cellSize, seg.end.y * cellSize),
            Paint()
              ..color = col.withValues(alpha: 0.85)
              ..strokeWidth = cellSize * 0.06,
            dashLength: cellSize * 0.14,
            gapLength: cellSize * 0.10,
          );
        }
        final previewJam = previewEquilibrium!.activeJammerRays[heldId];
        if (previewJam != null) {
          _drawDashedLine(
            canvas,
            Offset(
                previewJam.start.x * cellSize, previewJam.start.y * cellSize),
            Offset(previewJam.end.x * cellSize, previewJam.end.y * cellSize),
            Paint()
              ..color = _jamColor
              ..strokeWidth = cellSize * 0.07,
            dashLength: cellSize * 0.12,
            gapLength: cellSize * 0.08,
          );
        }

        // Also show unpowered configured link preview lines in soft white dashed ink.
        for (final targetId in boardState.heldItem!.retainedLinks) {
          final targetPos = _entityPos(targetId);
          if (targetPos == null) continue;
          final clear = Geometry.hasStaticArchitecturalSightline(
            level: level,
            posA: hoverTile!,
            posB: targetPos,
          );
          _drawDashedLine(
            canvas,
            Offset(
                hoverTile!.center.x * cellSize, hoverTile!.center.y * cellSize),
            Offset(
                targetPos.center.x * cellSize, targetPos.center.y * cellSize),
            Paint()
              ..color =
                  (clear ? Colors.white : _redBeam).withValues(alpha: 0.42)
              ..strokeWidth = 1.6,
            dashLength: 5,
            gapLength: 5,
          );
        }
      }
    }

    // 5. Placed tools & crates.
    for (final item in boardState.placedItems) {
      _drawPlacedItem(canvas, item, cellSize);
    }

    // 6. Highlight currently selected link/jam targets when holding a tool.
    if (boardState.isHoldingItem) {
      final held = boardState.heldItem!;
      final targets = <String>[
        ...held.retainedLinks,
        if (held.retainedJamTarget != null) held.retainedJamTarget!,
      ];
      for (final targetId in targets) {
        final pos = _entityPos(targetId);
        if (pos == null) continue;
        final rect = Rect.fromLTWH(
          pos.x * cellSize,
          pos.y * cellSize,
          cellSize,
          cellSize,
        ).deflate(cellSize * 0.06);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()
            ..color = Colors.amberAccent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
      }
    }

    // 7. Player character.
    _drawPlayer(canvas, boardState.playerPos, boardState.heldItem, cellSize);

    canvas.restore();
  }

  void _drawBaseTile(
    Canvas canvas,
    Rect rect,
    int idx,
    TileKind tile,
    double cellSize,
  ) {
    // Base floor fill + subtle grid lines.
    canvas.drawRect(rect, Paint()..color = _floorColor);
    canvas.drawRect(
      rect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    switch (tile) {
      case TileKind.floor:
        break;
      case TileKind.wall:
        canvas.drawRect(rect.deflate(0.5), Paint()..color = _wallFill);
        canvas.drawRect(
          rect.deflate(1.5),
          Paint()
            ..color = _wallStroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      case TileKind.window:
        canvas.drawRect(
          rect.deflate(2),
          Paint()..color = const Color(0xFF1A3A4A).withValues(alpha: 0.75),
        );
        canvas.drawRect(
          rect.deflate(2),
          Paint()
            ..color = const Color(0xFF64DFDF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        // Diagonal glass shine ticks.
        canvas.drawLine(
          rect.topLeft + Offset(cellSize * 0.25, cellSize * 0.25),
          rect.bottomRight - Offset(cellSize * 0.25, cellSize * 0.25),
          Paint()
            ..color = const Color(0xFF64DFDF).withValues(alpha: 0.45)
            ..strokeWidth = 1.5,
        );
      case TileKind.itemBarrier:
        canvas.drawRect(
          rect.deflate(1),
          Paint()..color = const Color(0xFF7209B7).withValues(alpha: 0.28),
        );
        final barPaint = Paint()
          ..color = const Color(0xFFF72585).withValues(alpha: 0.85)
          ..strokeWidth = 2;
        for (var k = 1; k <= 3; k++) {
          final bx = rect.left + rect.width * (k / 4);
          canvas.drawLine(
            Offset(bx, rect.top + 3),
            Offset(bx, rect.bottom - 3),
            barPaint,
          );
        }
      case TileKind.exit:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              rect.deflate(cellSize * 0.10), const Radius.circular(6)),
          Paint()..color = _exitColor.withValues(alpha: 0.22),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              rect.deflate(cellSize * 0.10), const Radius.circular(6)),
          Paint()
            ..color = _exitColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        _drawCenteredText(
            canvas, 'EXIT', rect.center, cellSize * 0.24, _exitColor);
      case TileKind.pressurePlate:
        final plate = level.plateAtIndex(idx)!;
        final active = equilibrium.isPlateActive(plate.id);
        final pad = rect.deflate(cellSize * 0.14);
        canvas.drawRRect(
          RRect.fromRectAndRadius(pad, const Radius.circular(5)),
          Paint()
            ..color = active
                ? const Color(0xFFFFC857).withValues(alpha: 0.35)
                : const Color(0xFF2B3242),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(pad, const Radius.circular(5)),
          Paint()
            ..color = active ? const Color(0xFFFFC857) : const Color(0xFF6C7A96)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        _drawBadge(
          canvas,
          plate.badge,
          rect.center,
          cellSize * 0.14,
          active ? const Color(0xFFFFC857) : const Color(0xFF9AA5BD),
        );
      case TileKind.emitter:
        final e = level.emitterAtIndex(idx)!;
        final col = e.color == LaserColor.red ? _redBeam : _blueBeam;
        final jammed = equilibrium.isJammed(e.id);
        canvas.drawCircle(
          rect.center,
          cellSize * 0.30,
          Paint()
            ..color =
                jammed ? const Color(0xFF3A3F4D) : col.withValues(alpha: 0.25),
        );
        canvas.drawCircle(
          rect.center,
          cellSize * 0.22,
          Paint()..color = jammed ? const Color(0xFF697082) : col,
        );
        _drawCenteredText(
          canvas,
          jammed ? '×' : 'E',
          rect.center,
          cellSize * 0.24,
          Colors.white,
        );
      case TileKind.receiver:
        final r = level.receiverAtIndex(idx)!;
        final col = r.color == LaserColor.red ? _redBeam : _blueBeam;
        final active = equilibrium.isReceiverActive(r.id);
        final faulted = equilibrium.faultedReceiverIds.contains(r.id);
        canvas.drawCircle(
          rect.center,
          cellSize * 0.28,
          Paint()
            ..color = active
                ? col
                : (faulted ? Colors.amber : col.withValues(alpha: 0.18)),
        );
        canvas.drawCircle(
          rect.center,
          cellSize * 0.28,
          Paint()
            ..color = faulted ? Colors.amberAccent : col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
        _drawBadge(
          canvas,
          r.badge,
          rect.center,
          cellSize * 0.13,
          active ? Colors.white : col,
        );
      case TileKind.gate:
        final g = level.gateAtIndex(idx)!;
        final isOpen = equilibrium.isGateOpen(g.id);
        final isJammed = equilibrium.isJammed(g.id);
        final isFaulted = equilibrium.faultedGateIds.contains(g.id);

        final gateColor = isFaulted
            ? Colors.amber
            : (isJammed
                ? _jamColor
                : (g.kind == GateKind.inverted
                    ? const Color(0xFFFF9F1C)
                    : const Color(0xFF56CFE1)));

        if (!isOpen) {
          canvas.drawRect(
            rect.deflate(2),
            Paint()..color = gateColor.withValues(alpha: 0.28),
          );
          final barPaint = Paint()
            ..color = gateColor
            ..strokeWidth = cellSize * 0.10
            ..strokeCap = StrokeCap.round;
          if (g.orientation == GateOrientation.vertical) {
            canvas.drawLine(
              Offset(rect.center.dx, rect.top + 4),
              Offset(rect.center.dx, rect.bottom - 4),
              barPaint,
            );
          } else {
            canvas.drawLine(
              Offset(rect.left + 4, rect.center.dy),
              Offset(rect.right - 4, rect.center.dy),
              barPaint,
            );
          }
        } else {
          // Open doorway frame markers.
          canvas.drawRect(
            rect.deflate(3),
            Paint()
              ..color = gateColor.withValues(alpha: 0.45)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5,
          );
        }

        // Draw Gate input shape badge pip(s) in the top corner.
        _drawGatePips(canvas, g, rect, cellSize);
    }
  }

  void _drawGatePips(Canvas canvas, GateDef g, Rect rect, double cellSize) {
    final sources = <String>[
      g.primarySourceId,
      if (g.secondarySourceId != null) g.secondarySourceId!,
    ];
    for (var i = 0; i < sources.length; i++) {
      final srcId = sources[i];
      final receiver = level.receiverById(srcId);
      final plate = level.plateById(srcId);
      final badge = receiver?.badge ?? plate?.badge ?? BadgeShape.circle;
      final col = receiver != null
          ? (receiver.color == LaserColor.red ? _redBeam : _blueBeam)
          : const Color(0xFFFFC857);
      final offset = sources.length == 1
          ? Offset(rect.right - cellSize * 0.20, rect.top + cellSize * 0.20)
          : Offset(
              rect.left + cellSize * (0.25 + i * 0.50),
              rect.top + cellSize * 0.20,
            );
      _drawBadge(
        canvas,
        badge,
        offset,
        cellSize * 0.10,
        col,
        hollow: g.kind == GateKind.inverted,
      );
    }
  }

  void _drawPlacedItem(Canvas canvas, PlacedItem item, double cellSize) {
    final center =
        Offset(item.pos.center.x * cellSize, item.pos.center.y * cellSize);
    final jammed = equilibrium.isJammed(item.id);

    switch (item.kind) {
      case ToolKind.crate:
        final box = Rect.fromCenter(
          center: center,
          width: cellSize * 0.72,
          height: cellSize * 0.72,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(5)),
          Paint()..color = const Color(0xFF5C4B3B),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(5)),
          Paint()
            ..color = const Color(0xFFDDA15E)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
        canvas.drawLine(
            box.topLeft + const Offset(5, 5),
            box.bottomRight - const Offset(5, 5),
            Paint()
              ..color = const Color(0xFFDDA15E).withValues(alpha: 0.6)
              ..strokeWidth = 1.6);
        canvas.drawLine(
            box.topRight + const Offset(-5, 5),
            box.bottomLeft + const Offset(5, -5),
            Paint()
              ..color = const Color(0xFFDDA15E).withValues(alpha: 0.6)
              ..strokeWidth = 1.6);

      case ToolKind.connector:
        final out =
            equilibrium.nodeOutputs[item.id] ?? const NodeLaserOutput.off();
        final fillCol = jammed
            ? const Color(0xFF495057)
            : switch (out.kind) {
                LaserOutputKind.active =>
                  out.color == LaserColor.red ? _redBeam : _blueBeam,
                LaserOutputKind.neutralized => Colors.white,
                LaserOutputKind.faulted => Colors.amber,
                LaserOutputKind.off => const Color(0xFF3A445C),
              };
        _drawDiamond(canvas, center, cellSize * 0.28, fillCol, Colors.white);
        if (out.isActive) {
          _drawCenteredText(
            canvas,
            '${out.hop}',
            center,
            cellSize * 0.22,
            Colors.white,
          );
        }

      case ToolKind.colorConverter:
        final out =
            equilibrium.nodeOutputs[item.id] ?? const NodeLaserOutput.off();
        final fillCol = jammed
            ? const Color(0xFF495057)
            : switch (out.kind) {
                LaserOutputKind.active =>
                  out.color == LaserColor.red ? _redBeam : _blueBeam,
                LaserOutputKind.neutralized => Colors.white,
                LaserOutputKind.faulted => Colors.amber,
                LaserOutputKind.off => const Color(0xFF5A2A78),
              };
        _drawDiamond(
            canvas, center, cellSize * 0.30, fillCol, const Color(0xFFFFD166));
        _drawCenteredText(
          canvas,
          out.isActive ? '⇄${out.hop}' : '⇄',
          center,
          cellSize * 0.20,
          Colors.white,
        );

      case ToolKind.jammer:
        final active = equilibrium.activeJammerRays.containsKey(item.id);
        final r = cellSize * 0.26;
        final tri = Path()
          ..moveTo(center.dx, center.dy - r)
          ..lineTo(center.dx + r, center.dy + r * 0.85)
          ..lineTo(center.dx - r, center.dy + r * 0.85)
          ..close();
        canvas.drawPath(
          tri,
          Paint()..color = active ? _jamColor : const Color(0xFF4F3B66),
        );
        canvas.drawPath(
          tri,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8,
        );
        _drawCenteredText(canvas, 'J', center + Offset(0, r * 0.2),
            cellSize * 0.20, Colors.white);
    }
  }

  void _drawPlayer(
      Canvas canvas, GridPos pos, HeldItem? held, double cellSize) {
    final center = Offset(pos.center.x * cellSize, pos.center.y * cellSize);
    canvas.drawCircle(
      center,
      cellSize * 0.26,
      Paint()..color = const Color(0xFFF8F9FA),
    );
    canvas.drawCircle(
      center,
      cellSize * 0.26,
      Paint()
        ..color = const Color(0xFF06D6A0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );
    // Eyes
    canvas.drawCircle(center + Offset(-cellSize * 0.08, -cellSize * 0.04),
        cellSize * 0.04, Paint()..color = _bgColor);
    canvas.drawCircle(center + Offset(cellSize * 0.08, -cellSize * 0.04),
        cellSize * 0.04, Paint()..color = _bgColor);

    if (held != null) {
      final badgePos = center + Offset(cellSize * 0.24, -cellSize * 0.24);
      canvas.drawCircle(
          badgePos, cellSize * 0.14, Paint()..color = Colors.amber);
      final letter = switch (held.kind) {
        ToolKind.crate => 'B',
        ToolKind.connector => 'C',
        ToolKind.colorConverter => 'V',
        ToolKind.jammer => 'J',
      };
      _drawCenteredText(canvas, letter, badgePos, cellSize * 0.17, _bgColor);
    }
  }

  void _drawBadge(
    Canvas canvas,
    BadgeShape shape,
    Offset center,
    double r,
    Color color, {
    bool hollow = false,
  }) {
    final paint = Paint()
      ..color = color
      ..style = hollow ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = 1.8;

    switch (shape) {
      case BadgeShape.circle:
        canvas.drawCircle(center, r, paint);
      case BadgeShape.square:
        canvas.drawRect(
            Rect.fromCenter(center: center, width: r * 1.8, height: r * 1.8),
            paint);
      case BadgeShape.diamond:
        final p = Path()
          ..moveTo(center.dx, center.dy - r)
          ..lineTo(center.dx + r, center.dy)
          ..lineTo(center.dx, center.dy + r)
          ..lineTo(center.dx - r, center.dy)
          ..close();
        canvas.drawPath(p, paint);
      case BadgeShape.triangle:
        final p = Path()
          ..moveTo(center.dx, center.dy - r)
          ..lineTo(center.dx + r, center.dy + r * 0.85)
          ..lineTo(center.dx - r, center.dy + r * 0.85)
          ..close();
        canvas.drawPath(p, paint);
    }
  }

  void _drawDiamond(
    Canvas canvas,
    Offset center,
    double r,
    Color fill,
    Color stroke,
  ) {
    final p = Path()
      ..moveTo(center.dx, center.dy - r)
      ..lineTo(center.dx + r, center.dy)
      ..lineTo(center.dx, center.dy + r)
      ..lineTo(center.dx - r, center.dy)
      ..close();
    canvas.drawPath(p, Paint()..color = fill);
    canvas.drawPath(
      p,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  void _drawSpark(Canvas canvas, Offset center, double r) {
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 2;
    canvas.drawCircle(center, r * 0.45, Paint()..color = Colors.amberAccent);
    canvas.drawLine(center + Offset(-r, 0), center + Offset(r, 0), p);
    canvas.drawLine(center + Offset(0, -r), center + Offset(0, r), p);
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset a,
    Offset b,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    final total = (b - a).distance;
    if (total < 1e-3) return;
    final dir = (b - a) / total;
    var dist = 0.0;
    while (dist < total) {
      final end = math.min(dist + dashLength, total);
      canvas.drawLine(a + dir * dist, a + dir * end, paint);
      dist += dashLength + gapLength;
    }
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    double fontSize,
    Color color,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  GridPos? _entityPos(String id) {
    final e = level.emitterById(id);
    if (e != null) return e.pos;
    final r = level.receiverById(id);
    if (r != null) return r.pos;
    final g = level.gateById(id);
    if (g != null) return g.pos;
    final it = boardState.itemById(id);
    if (it != null) return it.pos;
    return null;
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.boardState != boardState ||
      oldDelegate.equilibrium != equilibrium ||
      oldDelegate.hoverTile != hoverTile ||
      oldDelegate.previewEquilibrium != previewEquilibrium;
}
