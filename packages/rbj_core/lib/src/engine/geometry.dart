import 'dart:math' as math;

import '../model/entities.dart';
import '../model/enums.dart';
import '../model/grid_pos.dart';
import '../model/level_definition.dart';

/// Geometric intersection between two non-collinear line segments.
final class SegmentCrossing {
  const SegmentCrossing({
    required this.t1,
    required this.t2,
    required this.dist1,
    required this.dist2,
    required this.point,
  });

  final double t1;
  final double t2;
  final double dist1;
  final double dist2;
  final Vec2 point;
}

/// Exact 2D raycast and geometric visibility utilities matching DESIGN.md Section 3.
final class Geometry {
  const Geometry._();

  static const double crateRadius = 0.38;
  static const double pylonRadius = 0.18;
  static const double jammerDeviceOffset = 0.16;
  static const List<double> gateSampleParams = [0.50, 0.30, 0.70, 0.10, 0.90];
  static const double eps = 1e-9;

  /// Exact parametric grid-line sweep along open segment `start -> end` (`t in (0, 1)`).
  ///
  /// Returns the earliest `t in [0, 1]` where the segment either:
  /// 1. Enters the strict interior of a solid cell (`isSolid(x, y) == true`), or
  /// 2. Passes through a grid vertex `(vx, vy)` pinched by two diagonally opposite
  ///    flanking solid cells.
  ///
  /// Grazing a single solid cell's outer corner (e.g., a 45-degree diagonal beam
  /// passing cleanly through a 1-tile Window `# W #`) is NOT blocked.
  static double? segmentSolidGridHitT({
    required Vec2 start,
    required Vec2 end,
    required int width,
    required int height,
    required bool Function(int x, int y) isSolid,
  }) {
    final dx = end.x - start.x;
    final dy = end.y - start.y;
    if (dx.abs() < eps && dy.abs() < eps) return null;

    bool solidAt(int x, int y) {
      if (x < 0 || x >= width || y < 0 || y >= height) return true;
      return isSolid(x, y);
    }

    final events = <double>[];

    // Collect vertical grid-line crossings x = k strictly inside (0, 1).
    if (dx.abs() >= eps) {
      final minX = math.min(start.x, end.x);
      final maxX = math.max(start.x, end.x);
      final firstK = minX.floor() + 1;
      final lastK = maxX.ceil() - 1;
      for (var k = firstK; k <= lastK; k++) {
        final t = (k - start.x) / dx;
        if (t > eps && t < 1.0 - eps) {
          events.add(t);
        }
      }
    }

    // Collect horizontal grid-line crossings y = m strictly inside (0, 1).
    if (dy.abs() >= eps) {
      final minY = math.min(start.y, end.y);
      final maxY = math.max(start.y, end.y);
      final firstM = minY.floor() + 1;
      final lastM = maxY.ceil() - 1;
      for (var m = firstM; m <= lastM; m++) {
        final t = (m - start.y) / dy;
        if (t > eps && t < 1.0 - eps) {
          events.add(t);
        }
      }
    }

    events.sort();

    // Merge coincident crossing parameters (exact grid vertex crossings).
    final merged = <double>[];
    for (final t in events) {
      if (merged.isEmpty || (t - merged.last).abs() > 1e-8) {
        merged.add(t);
      }
    }

    bool cellIntervalSolid(double t0, double t1) {
      final tMid = 0.5 * (t0 + t1);
      final mx = start.x + dx * tMid;
      final my = start.y + dy * tMid;

      // Handle degenerate case of a ray running directly along an integer grid line.
      final onIntX = (mx - mx.round()).abs() < 1e-8;
      final onIntY = (my - my.round()).abs() < 1e-8;
      if (onIntX && !onIntY) {
        final ix = mx.round();
        final cy = my.floor();
        return solidAt(ix - 1, cy) && solidAt(ix, cy);
      }
      if (onIntY && !onIntX) {
        final cx = mx.floor();
        final iy = my.round();
        return solidAt(cx, iy - 1) && solidAt(cx, iy);
      }

      return solidAt(mx.floor(), my.floor());
    }

    var prevT = 0.0;
    for (final t in merged) {
      if (t - prevT > eps && cellIntervalSolid(prevT, t)) {
        return prevT;
      }

      // Check exact grid vertex corner pinch at t.
      final px = start.x + dx * t;
      final py = start.y + dy * t;
      final vx = px.round();
      final vy = py.round();
      if ((px - vx).abs() < 1e-7 && (py - vy).abs() < 1e-7) {
        if (dx * dy > 0) {
          // Traveling SE or NW through (vx, vy): flanking shoulders are NE & SW.
          if (solidAt(vx, vy - 1) && solidAt(vx - 1, vy)) {
            return t;
          }
        } else if (dx * dy < 0) {
          // Traveling NE or SW through (vx, vy): flanking shoulders are NW & SE.
          if (solidAt(vx - 1, vy - 1) && solidAt(vx, vy)) {
            return t;
          }
        }
      }

      prevT = t;
    }

    // Final interval [prevT, 1.0].
    if (1.0 - prevT > eps && cellIntervalSolid(prevT, 1.0)) {
      return prevT;
    }

    return null;
  }

  /// Earliest `t in [0, 1)` where segment `start -> end` strictly enters the circle
  /// `(center, radius)`, or `null` if it misses or only grazes tangentially.
  static double? segmentCircleHitT({
    required Vec2 start,
    required Vec2 end,
    required Vec2 center,
    required double radius,
  }) {
    if (radius <= 0) return null;
    final d = end - start;
    final a = d.lengthSquared;
    if (a < 1e-12) return null;

    final f = start - center;
    final b = 2.0 * f.dot(d);
    final c = f.lengthSquared - radius * radius;
    final disc = b * b - 4.0 * a * c;
    if (disc <= 1e-10) return null;

    final sqrtDisc = math.sqrt(disc);
    final t1 = (-b - sqrtDisc) / (2.0 * a);
    final t2 = (-b + sqrtDisc) / (2.0 * a);

    if (t2 <= eps || t1 >= 1.0 - eps) return null;
    return t1 <= 0.0 ? 0.0 : t1;
  }

  /// Interior intersection between two non-collinear segments `a1..b1` and `a2..b2`.
  ///
  /// Shared endpoints (`t == 0` or `t == 1`) are excluded.
  static SegmentCrossing? segmentIntersection(
    Vec2 a1,
    Vec2 b1,
    Vec2 a2,
    Vec2 b2,
  ) {
    final d1 = b1 - a1;
    final d2 = b2 - a2;
    final denom = d1.cross(d2);
    if (denom.abs() < 1e-10) return null;

    final q = a2 - a1;
    final t1 = q.cross(d2) / denom;
    final t2 = q.cross(d1) / denom;
    const endMargin = 1e-6;
    if (t1 <= endMargin ||
        t1 >= 1.0 - endMargin ||
        t2 <= endMargin ||
        t2 >= 1.0 - endMargin) {
      return null;
    }

    final point = Vec2(a1.x + d1.x * t1, a1.y + d1.y * t1);
    return SegmentCrossing(
      t1: t1,
      t2: t2,
      dist1: t1 * d1.length,
      dist2: t2 * d2.length,
      point: point,
    );
  }

  /// Static Architectural Sightline between two optical nodes (DESIGN.md Section 3.3).
  ///
  /// Blocked ONLY by permanent `Wall` squares (including diagonal corner pinches)
  /// and unrelated permanent static housings (`Emitter`/`Receiver` pylons, `r = 0.18`).
  static bool hasStaticArchitecturalSightline({
    required LevelDefinition level,
    required GridPos posA,
    required GridPos posB,
    String? excludeIdA,
    String? excludeIdB,
  }) {
    if (posA == posB) return false;
    final idxA = level.indexOf(posA);
    final idxB = level.indexOf(posB);
    final cached = level.cachedArchSightline(idxA, idxB);
    if (cached != null) return cached;

    final a = posA.center;
    final b = posB.center;

    final wallHit = segmentSolidGridHitT(
      start: a,
      end: b,
      width: level.width,
      height: level.height,
      isSolid: (x, y) => level.tileAtXY(x, y) == TileKind.wall,
    );
    if (wallHit != null) {
      level.storeArchSightline(idxA, idxB, false);
      return false;
    }

    for (final e in level.emitters) {
      if (e.pos == posA || e.pos == posB) {
        continue;
      }
      if (segmentCircleHitT(
            start: a,
            end: b,
            center: e.pos.center,
            radius: pylonRadius,
          ) !=
          null) {
        level.storeArchSightline(idxA, idxB, false);
        return false;
      }
    }

    for (final r in level.receivers) {
      if (r.pos == posA || r.pos == posB) {
        continue;
      }
      if (segmentCircleHitT(
            start: a,
            end: b,
            center: r.pos.center,
            radius: pylonRadius,
          ) !=
          null) {
        level.storeArchSightline(idxA, idxB, false);
        return false;
      }
    }

    level.storeArchSightline(idxA, idxB, true);
    return true;
  }

  /// Sample target points `{S_i}` in center-first priority order for a Jammer raycast
  /// (DESIGN.md Section 3.4).
  static List<Vec2> jammerSamplePoints({
    required Vec2 jammerCenter,
    required GridPos targetPos,
    GateDef? gateTarget,
  }) {
    if (gateTarget != null) {
      return [
        for (final u in gateSampleParams)
          gateTarget.orientation == GateOrientation.horizontal
              ? Vec2(targetPos.x + u, targetPos.y + 0.50)
              : Vec2(targetPos.x + 0.50, targetPos.y + u),
      ];
    }

    final center = targetPos.center;
    final perp = (center - jammerCenter).perpNormalized();
    return [
      center,
      center + perp * jammerDeviceOffset,
      center - perp * jammerDeviceOffset,
    ];
  }

  /// Returns the first unobstructed Jammer sample point `S_hit` on [targetId],
  /// or `null` if all sample rays are blocked by Jammer Blockers.
  static Vec2? findJammerHitPoint({
    required LevelDefinition level,
    required GridPos jammerPos,
    required String targetId,
    required GridPos targetPos,
    required GateDef? gateTarget,
    required Map<String, bool> gateOpen,
    required List<PlacedItem> placedItems,
  }) {
    final start = jammerPos.center;
    final samples = jammerSamplePoints(
      jammerCenter: start,
      targetPos: targetPos,
      gateTarget: gateTarget,
    );

    bool isJammerSolidCell(int x, int y) {
      final idx = level.indexOfXY(x, y);
      final tile = level.tileAtIndex(idx);
      if (tile == TileKind.wall) return true;
      if (tile == TileKind.gate) {
        final gate = level.gateAtIndex(idx)!;
        if (gate.id == targetId) return false;
        return !(gateOpen[gate.id] ?? false);
      }
      return false;
    }

    for (final sample in samples) {
      final gridHit = segmentSolidGridHitT(
        start: start,
        end: sample,
        width: level.width,
        height: level.height,
        isSolid: isJammerSolidCell,
      );
      if (gridHit != null) continue;

      var blocked = false;

      // Crates block Jammers (`r = 0.38`).
      for (final item in placedItems) {
        if (item.kind != ToolKind.crate) continue;
        if (segmentCircleHitT(
              start: start,
              end: sample,
              center: item.pos.center,
              radius: crateRadius,
            ) !=
            null) {
          blocked = true;
          break;
        }
      }
      if (blocked) continue;

      // Unrelated permanent housings (`Emitter`, `Receiver`, `r = 0.18`) block Jammers.
      for (final e in level.emitters) {
        if (e.id == targetId) continue;
        if (segmentCircleHitT(
              start: start,
              end: sample,
              center: e.pos.center,
              radius: pylonRadius,
            ) !=
            null) {
          blocked = true;
          break;
        }
      }
      if (blocked) continue;

      for (final r in level.receivers) {
        if (r.id == targetId) continue;
        if (segmentCircleHitT(
              start: start,
              end: sample,
              center: r.pos.center,
              radius: pylonRadius,
            ) !=
            null) {
          blocked = true;
          break;
        }
      }
      if (blocked) continue;

      return sample;
    }

    return null;
  }
}
