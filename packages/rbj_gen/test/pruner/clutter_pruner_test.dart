import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen.dart';
import 'package:test/test.dart';

void main() {
  group('ClutterPruner — Automated Zero-Clutter Simplification', () {
    test(
        'strips decorative windows and dead floor alcoves while preserving L* and necessity',
        () {
      // Room with 2 extra useless Windows at (4, 1) and (4, 4) plus a dead corner floor alcove.
      // Only Window (4, 2) is actually needed for diagonal sightline to R(7, 1)!
      final cluttered = LevelCodec.fromJson({
        'id': 'cluttered_room',
        'width': 9,
        'height': 6,
        'rows': [
          '#########',
          '#E..W..R#',
          '#...W...#',
          '#...G..X#',
          '#...W...#',
          '#########',
        ],
        'player': {'x': 1, 'y': 2},
        'emitters': [
          {
            'id': 'e1',
            'pos': {'x': 1, 'y': 1},
            'color': 'red'
          },
        ],
        'receivers': [
          {
            'id': 'r1',
            'pos': {'x': 7, 'y': 1},
            'color': 'red',
            'badge': 'circle'
          },
        ],
        'gates': [
          {
            'id': 'g1',
            'pos': {'x': 4, 'y': 3},
            'kind': 'standard',
            'orientation': 'vertical',
            'primarySource': 'r1',
          },
        ],
        'items': [
          {
            'id': 'c1',
            'kind': 'connector',
            'pos': {'x': 1, 'y': 3}
          },
        ],
      });

      final relaxedSpec = LevelSpec(
        id: 'prune_spec',
        width: 9,
        height: 6,
        minMacroSteps: 3,
        maxMacroSteps: 6,
        requirements: NecessityRequirements(allEntitiesMandatory: false),
      );

      final result = ClutterPruner.prune(cluttered, relaxedSpec);
      expect(result.report.passed, isTrue);
      expect(result.report.optimalSteps, equals(3));
      expect(result.windowsPruned, greaterThanOrEqualTo(2));
      expect(result.floorsPruned, greaterThanOrEqualTo(1));

      // After pruning, the pruned level MUST now pass STRICT `allEntitiesMandatory: true`!
      final strictSpec = LevelSpec(
        id: 'strict_audit',
        width: 9,
        height: 6,
        minMacroSteps: 3,
        maxMacroSteps: 6,
        requirements: NecessityRequirements(allEntitiesMandatory: true),
      );
      final strictAudit = NecessityVerifier.verify(result.level, strictSpec);
      expect(strictAudit.passed, isTrue, reason: '${strictAudit.failures}');
    });
  });
}
