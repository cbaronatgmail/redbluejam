import 'dart:math' as math;

/// Cardinal movement directions on the 2D grid.
enum Direction {
  north(0, -1),
  south(0, 1),
  east(1, 0),
  west(-1, 0);

  const Direction(this.dx, this.dy);

  final int dx;
  final int dy;

  Direction get opposite => switch (this) {
        Direction.north => Direction.south,
        Direction.south => Direction.north,
        Direction.east => Direction.west,
        Direction.west => Direction.east,
      };
}

/// Integer grid coordinate (x = column east, y = row south).
final class GridPos implements Comparable<GridPos> {
  const GridPos(this.x, this.y);

  final int x;
  final int y;

  /// Continuous center of this grid cell: `(x + 0.5, y + 0.5)`.
  Vec2 get center => Vec2(x + 0.5, y + 0.5);

  GridPos step(Direction dir) => GridPos(x + dir.dx, y + dir.dy);

  List<GridPos> get cardinalNeighbors => [
        GridPos(x, y - 1),
        GridPos(x, y + 1),
        GridPos(x + 1, y),
        GridPos(x - 1, y),
      ];

  int manhattanTo(GridPos other) => (x - other.x).abs() + (y - other.y).abs();

  bool isCardinallyAdjacentTo(GridPos other) => manhattanTo(other) == 1;

  int toIndex(int width) => y * width + x;

  static GridPos fromIndex(int index, int width) =>
      GridPos(index % width, index ~/ width);

  Map<String, Object> toJson() => {'x': x, 'y': y};

  factory GridPos.fromJson(Map<String, Object?> json) =>
      GridPos((json['x'] as num).toInt(), (json['y'] as num).toInt());

  @override
  int compareTo(GridPos other) {
    final cy = y.compareTo(other.y);
    return cy != 0 ? cy : x.compareTo(other.x);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GridPos && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

/// Immutable 2D continuous vector used for raycasting and laser segments.
final class Vec2 {
  const Vec2(this.x, this.y);

  final double x;
  final double y;

  Vec2 operator +(Vec2 other) => Vec2(x + other.x, y + other.y);
  Vec2 operator -(Vec2 other) => Vec2(x - other.x, y - other.y);
  Vec2 operator *(double scalar) => Vec2(x * scalar, y * scalar);

  double dot(Vec2 other) => x * other.x + y * other.y;
  double cross(Vec2 other) => x * other.y - y * other.x;

  double get lengthSquared => x * x + y * y;
  double get length => math.sqrt(lengthSquared);

  double distanceTo(Vec2 other) => (this - other).length;

  Vec2 lerp(Vec2 other, double t) =>
      Vec2(x + (other.x - x) * t, y + (other.y - y) * t);

  Vec2 normalized() {
    final len = length;
    if (len < 1e-12) return const Vec2(0, 0);
    return Vec2(x / len, y / len);
  }

  /// Unit vector rotated 90 degrees counterclockwise.
  Vec2 perpNormalized() {
    final n = normalized();
    return Vec2(-n.y, n.x);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Vec2 && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '(${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)})';
}
