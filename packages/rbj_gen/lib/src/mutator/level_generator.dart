import 'dart:isolate';
import 'dart:math' as math;

import '../spec/level_spec.dart';
import 'evolution_search.dart';

export 'evolution_search.dart' show GeneratedLevel, GeneratorOptions;

/// Multi-isolate parallel evolutionary level generator (native VM / desktop CLI).
final class LevelGenerator {
  const LevelGenerator._();

  /// Generates up to `options.count` verified, pruned, unique levels satisfying [spec].
  static Future<List<GeneratedLevel>> generate(
    LevelSpec spec, {
    GeneratorOptions options = const GeneratorOptions(),
  }) async {
    final workerCount = options.workers.clamp(1, 16);
    if (workerCount == 1) {
      return generateSync(spec, options: options);
    }

    final perWorkerTarget = math.max(1, (options.count / workerCount).ceil());
    final specJson = spec.toJson();

    final futures = <Future<List<GeneratedLevel>>>[
      for (var w = 0; w < workerCount; w++)
        Isolate.run(
          () => EvolutionSearch.runWorker(
            specJson: specJson,
            targetCount: perWorkerTarget,
            maxIterations: options.maxIterationsPerWorker,
            populationSize: options.populationSize,
            seed: options.baseSeed + w * 7919,
            maxSolverStates: options.maxSolverStates,
            pruneDeadFloorAlcoves: options.pruneDeadFloorAlcoves,
            workerIndex: w,
          ),
        ),
    ];

    final batches = await Future.wait(futures);
    final unique = <String, GeneratedLevel>{};
    for (final batch in batches) {
      for (final item in batch) {
        final sig = EvolutionSearch.layoutSignature(item.level);
        unique.putIfAbsent(sig, () => item);
        if (unique.length >= options.count) {
          return unique.values.toList(growable: false);
        }
      }
    }
    return unique.values.toList(growable: false);
  }

  /// Synchronous single-worker generation (works identically on Web and VM).
  static List<GeneratedLevel> generateSync(
    LevelSpec spec, {
    GeneratorOptions options = const GeneratorOptions(),
  }) =>
      EvolutionSearch.runWorker(
        specJson: spec.toJson(),
        targetCount: options.count,
        maxIterations: options.maxIterationsPerWorker,
        populationSize: options.populationSize,
        seed: options.baseSeed,
        maxSolverStates: options.maxSolverStates,
        pruneDeadFloorAlcoves: options.pruneDeadFloorAlcoves,
        workerIndex: 0,
      );
}
