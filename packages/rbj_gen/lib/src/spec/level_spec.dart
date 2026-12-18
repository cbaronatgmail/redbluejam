import 'dart:convert';

import 'package:rbj_core/rbj_core.dart';

/// Requirement forcing a carryable tool (specific ID, tool kind, or `'any'`)
/// to be placed at least [minTimes] times in every valid solution.
final class ReuseRequirement {
  const ReuseRequirement({
    this.target = 'any',
    required this.minTimes,
  });

  /// `'any'`, a [ToolKind.name] (`connector`, `jammer`, `crate`, `colorConverter`),
  /// or a specific item ID (e.g., `'c1'`).
  final String target;
  final int minTimes;

  bool matches(String itemId, ToolKind kind) =>
      target == 'any' || target == itemId || target == kind.name;

  Map<String, Object?> toJson() => {
        'target': target,
        'min_times': minTimes,
      };

  factory ReuseRequirement.fromJson(Map<String, Object?> json) =>
      ReuseRequirement(
        target: (json['target'] as String?) ?? 'any',
        minTimes: (json['min_times'] as num).toInt(),
      );
}

/// Requirement forcing an active optical link or jammer connection
/// `(source -> target)` to be established and later intentionally severed.
final class DisconnectRequirement {
  const DisconnectRequirement({
    this.source = 'any',
    this.target = 'any',
  });

  /// `'any'`, a [ToolKind.name], or a specific entity ID.
  final String source;

  /// `'any'`, or a specific entity ID (Emitter, Receiver, Gate, Relay).
  final String target;

  bool matches(String srcId, ToolKind? srcKind, String tgtId) {
    final srcOk = source == 'any' ||
        source == srcId ||
        (srcKind != null && source == srcKind.name);
    final tgtOk = target == 'any' || target == tgtId;
    return srcOk && tgtOk;
  }

  Map<String, Object?> toJson() => {
        'source': source,
        'target': target,
      };

  factory DisconnectRequirement.fromJson(Map<String, Object?> json) =>
      DisconnectRequirement(
        source: (json['source'] as String?) ?? 'any',
        target: (json['target'] as String?) ?? 'any',
      );
}

/// Palette & structural budget used by the evolutionary level generator.
final class LevelPalette {
  LevelPalette({
    this.connectors = 1,
    this.jammers = 0,
    this.crates = 0,
    this.colorConverters = 0,
    this.redEmitters = 1,
    this.blueEmitters = 0,
    this.redReceivers = 1,
    this.blueReceivers = 0,
    this.pressurePlates = 0,
    List<GateKind> gateKinds = const [GateKind.standard],
    this.allowWindows = true,
    this.allowItemBarriers = false,
    this.allowFixedEmitterBeams = false,
    this.chambers = 2,
  }) : gateKinds = List<GateKind>.unmodifiable(gateKinds);

  final int connectors;
  final int jammers;
  final int crates;
  final int colorConverters;
  final int redEmitters;
  final int blueEmitters;
  final int redReceivers;
  final int blueReceivers;
  final int pressurePlates;
  final List<GateKind> gateKinds;
  final bool allowWindows;
  final bool allowItemBarriers;
  final bool allowFixedEmitterBeams;
  final int chambers;

  Map<String, Object?> toJson() => {
        'connectors': connectors,
        'jammers': jammers,
        'crates': crates,
        'color_converters': colorConverters,
        'red_emitters': redEmitters,
        'blue_emitters': blueEmitters,
        'red_receivers': redReceivers,
        'blue_receivers': blueReceivers,
        'pressure_plates': pressurePlates,
        'gates': [for (final g in gateKinds) g.name],
        'allow_windows': allowWindows,
        'allow_item_barriers': allowItemBarriers,
        'allow_fixed_emitter_beams': allowFixedEmitterBeams,
        'chambers': chambers,
      };

  factory LevelPalette.fromJson(Map<String, Object?> json) => LevelPalette(
        connectors: (json['connectors'] as num?)?.toInt() ?? 1,
        jammers: (json['jammers'] as num?)?.toInt() ?? 0,
        crates: (json['crates'] as num?)?.toInt() ?? 0,
        colorConverters: (json['color_converters'] as num?)?.toInt() ?? 0,
        redEmitters: (json['red_emitters'] as num?)?.toInt() ?? 1,
        blueEmitters: (json['blue_emitters'] as num?)?.toInt() ?? 0,
        redReceivers: (json['red_receivers'] as num?)?.toInt() ?? 1,
        blueReceivers: (json['blue_receivers'] as num?)?.toInt() ?? 0,
        pressurePlates: (json['pressure_plates'] as num?)?.toInt() ?? 0,
        gateKinds: [
          for (final g
              in (json['gates'] as List<Object?>? ?? const ['standard']))
            GateKind.values.byName(g as String),
        ],
        allowWindows: (json['allow_windows'] as bool?) ?? true,
        allowItemBarriers: (json['allow_item_barriers'] as bool?) ?? false,
        allowFixedEmitterBeams:
            (json['allow_fixed_emitter_beams'] as bool?) ?? false,
        chambers: (json['chambers'] as num?)?.toInt() ?? 2,
      );
}

/// Anti-cheese & behavioral necessity requirements verified via Two-Pass BFS.
final class NecessityRequirements {
  NecessityRequirements({
    this.allEntitiesMandatory = true,
    List<ReuseRequirement> mustReuse = const [],
    List<DisconnectRequirement> mustDisconnect = const [],
    this.mustSwitchColor = false,
    this.mustCrossBeamBlock = false,
    this.mustTraverseBarrierEmpty = false,
    this.mustOccludeBeamWithCrate = false,
    this.mustWinHopPriority = false,
    this.mustUseJammer = false,
    this.mustUseConverter = false,
  })  : mustReuse = List<ReuseRequirement>.unmodifiable(mustReuse),
        mustDisconnect =
            List<DisconnectRequirement>.unmodifiable(mustDisconnect);

  final bool allEntitiesMandatory;
  final List<ReuseRequirement> mustReuse;
  final List<DisconnectRequirement> mustDisconnect;
  final bool mustSwitchColor;
  final bool mustCrossBeamBlock;
  final bool mustTraverseBarrierEmpty;
  final bool mustOccludeBeamWithCrate;
  final bool mustWinHopPriority;
  final bool mustUseJammer;
  final bool mustUseConverter;

  Map<String, Object?> toJson() => {
        'all_entities_mandatory': allEntitiesMandatory,
        if (mustReuse.isNotEmpty)
          'must_reuse': [for (final r in mustReuse) r.toJson()],
        if (mustDisconnect.isNotEmpty)
          'must_disconnect': [for (final d in mustDisconnect) d.toJson()],
        if (mustSwitchColor) 'must_switch_color': true,
        if (mustCrossBeamBlock) 'must_cross_beam_block': true,
        if (mustTraverseBarrierEmpty) 'must_traverse_barrier_empty': true,
        if (mustOccludeBeamWithCrate) 'must_occlude_beam_with_crate': true,
        if (mustWinHopPriority) 'must_win_hop_priority': true,
        if (mustUseJammer) 'must_use_jammer': true,
        if (mustUseConverter) 'must_use_converter': true,
      };

  factory NecessityRequirements.fromJson(Map<String, Object?> json) =>
      NecessityRequirements(
        allEntitiesMandatory: (json['all_entities_mandatory'] as bool?) ?? true,
        mustReuse: [
          for (final raw in (json['must_reuse'] as List<Object?>? ?? const []))
            ReuseRequirement.fromJson(raw as Map<String, Object?>),
        ],
        mustDisconnect: [
          for (final raw
              in (json['must_disconnect'] as List<Object?>? ?? const []))
            DisconnectRequirement.fromJson(raw as Map<String, Object?>),
        ],
        mustSwitchColor: (json['must_switch_color'] as bool?) ?? false,
        mustCrossBeamBlock: (json['must_cross_beam_block'] as bool?) ?? false,
        mustTraverseBarrierEmpty:
            (json['must_traverse_barrier_empty'] as bool?) ?? false,
        mustOccludeBeamWithCrate:
            (json['must_occlude_beam_with_crate'] as bool?) ?? false,
        mustWinHopPriority: (json['must_win_hop_priority'] as bool?) ?? false,
        mustUseJammer: (json['must_use_jammer'] as bool?) ?? false,
        mustUseConverter: (json['must_use_converter'] as bool?) ?? false,
      );
}

/// Complete declarative JSON recipe for level generation and verification.
final class LevelSpec {
  LevelSpec({
    required this.id,
    this.world = 1,
    this.width = 11,
    this.height = 7,
    this.minMacroSteps = 3,
    this.maxMacroSteps = 12,
    LevelPalette? palette,
    NecessityRequirements? requirements,
  })  : palette = palette ?? LevelPalette(),
        requirements = requirements ?? NecessityRequirements() {
    if (width < 5 || height < 4) {
      throw ArgumentError('Spec grid too small: ${width}x$height');
    }
    if (minMacroSteps < 1 || maxMacroSteps < minMacroSteps) {
      throw ArgumentError(
        'Invalid macro step bounds: [$minMacroSteps, $maxMacroSteps]',
      );
    }
  }

  final String id;
  final int world;
  final int width;
  final int height;
  final int minMacroSteps;
  final int maxMacroSteps;
  final LevelPalette palette;
  final NecessityRequirements requirements;

  Map<String, Object?> toJson() => {
        'id': id,
        'world': world,
        'width': width,
        'height': height,
        'min_macro_steps': minMacroSteps,
        'max_macro_steps': maxMacroSteps,
        'palette': palette.toJson(),
        'requirements': requirements.toJson(),
      };

  String encodePretty() => const JsonEncoder.withIndent('  ').convert(toJson());

  static LevelSpec decode(String source) =>
      LevelSpec.fromJson(jsonDecode(source) as Map<String, Object?>);

  factory LevelSpec.fromJson(Map<String, Object?> json) => LevelSpec(
        id: json['id'] as String,
        world: (json['world'] as num?)?.toInt() ?? 1,
        width: (json['width'] as num?)?.toInt() ?? 11,
        height: (json['height'] as num?)?.toInt() ?? 7,
        minMacroSteps: (json['min_macro_steps'] as num?)?.toInt() ?? 3,
        maxMacroSteps: (json['max_macro_steps'] as num?)?.toInt() ?? 12,
        palette: json['palette'] != null
            ? LevelPalette.fromJson(json['palette'] as Map<String, Object?>)
            : null,
        requirements: json['requirements'] != null
            ? NecessityRequirements.fromJson(
                json['requirements'] as Map<String, Object?>,
              )
            : null,
      );
}
