import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen_core.dart';

/// Designer triage status assigned while playtesting levels in the Inspector.
enum TriageTag {
  unreviewed,
  keep,
  polish,
  discard,
}

/// Metadata + loaded blueprint for one curated or freshly generated level.
final class InspectorLevelEntry {
  InspectorLevelEntry({
    required this.fileName,
    required this.world,
    required this.subtitle,
    required this.level,
    required this.spec,
    this.triage = TriageTag.unreviewed,
    this.isGenerated = false,
  });

  final String fileName;
  final int world;
  final String subtitle;
  final LevelDefinition level;
  final LevelSpec spec;
  final TriageTag triage;
  final bool isGenerated;

  InspectorLevelEntry copyWith({
    LevelDefinition? level,
    TriageTag? triage,
    String? subtitle,
  }) =>
      InspectorLevelEntry(
        fileName: fileName,
        world: world,
        subtitle: subtitle ?? this.subtitle,
        level: level ?? this.level,
        spec: spec,
        triage: triage ?? this.triage,
        isGenerated: isGenerated,
      );
}

/// Loads the curated 15-level Vertical Slice bundled as Flutter assets.
class VerticalSliceRepository {
  const VerticalSliceRepository({this.bundle});

  final AssetBundle? bundle;

  Future<List<InspectorLevelEntry>> loadVerticalSlice() async {
    final assetBundle = bundle ?? rootBundle;
    final manifestRaw = await assetBundle.loadString(
      'assets/vertical_slice/manifest.json',
    );
    final manifestMap = jsonDecode(manifestRaw) as Map<String, Object?>;
    final list = manifestMap['levels'] as List<Object?>;

    final entries = <InspectorLevelEntry>[];
    for (final raw in list) {
      final item = raw as Map<String, Object?>;
      final file = item['file'] as String;
      final world = (item['world'] as num).toInt();
      final subtitle = (item['subtitle'] as String?) ?? '';
      final spec = LevelSpec.fromJson(item['spec'] as Map<String, Object?>);
      final levelRaw = await assetBundle.loadString(
        'assets/vertical_slice/$file',
      );
      final level = LevelCodec.decode(levelRaw);
      entries.add(
        InspectorLevelEntry(
          fileName: file,
          world: world,
          subtitle: subtitle,
          level: level,
          spec: spec,
        ),
      );
    }
    return entries;
  }
}
