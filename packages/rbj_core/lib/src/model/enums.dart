/// Laser signal color.
enum LaserColor {
  red,
  blue;

  LaserColor get opposite => switch (this) {
        LaserColor.red => LaserColor.blue,
        LaserColor.blue => LaserColor.red,
      };
}

/// Base static tile type occupying each grid cell.
enum TileKind {
  floor,
  wall,
  window,
  itemBarrier,
  exit,
  pressurePlate,
  emitter,
  receiver,
  gate;

  /// Whether carryable tools/crates may be placed on this base tile when empty.
  bool get allowsItemPlacement =>
      this == TileKind.floor || this == TileKind.pressurePlate;
}

/// Logic behavior of a Gate tile.
enum GateKind {
  standard,
  inverted,
  dualColor,
}

/// Visual/sample-bar alignment of a Gate doorway.
enum GateOrientation {
  /// Spans West-to-East across a North-South doorway.
  horizontal,

  /// Spans North-to-South across an East-West doorway.
  vertical,
}

/// Shape badge linking Receivers and Pressure Plates directly to Gates.
enum BadgeShape {
  circle,
  triangle,
  square,
  diamond,
}

/// Carryable tool or crate types.
enum ToolKind {
  crate,
  connector,
  colorConverter,
  jammer;

  bool get isOpticalRelay =>
      this == ToolKind.connector || this == ToolKind.colorConverter;
}
