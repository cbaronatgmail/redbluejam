import 'dart:math' as math;

import 'package:rbj_core/rbj_core.dart';

import '../pruner/clutter_pruner.dart';
import '../spec/level_spec.dart';
import '../verifier/necessity_verifier.dart';
import 'level_mutator.dart';

/// A verified, clutter-pruned level emitted by the evolutionary generator.
final class GeneratedLevel {
  const GeneratedLevel({
    required this.level,
    required this.report,
    required this.pruneResult,
    required this.attempts,
    required this.seed,
  });

  final LevelDefinition level;
  final VerificationReport report;
  final PruneResult pruneResult;
  final int attempts;
  final int seed;
}

/// Configuration for the evolutionary search loop.
final class GeneratorOptions {
  const GeneratorOptions({
    this.count = 1,
    this.maxIterationsPerWorker = 400,
    this.populationSize = 10,
    this.workers = 1,
    this.baseSeed = 42,
    this.maxSolverStates = 25000,
    this.pruneDeadFloorAlcoves = true,
  });

  final int count;
  final int maxIterationsPerWorker;
  final int populationSize;
  final int workers;
  final int baseSeed;
  final int maxSolverStates;
  final bool pruneDeadFloorAlcoves;
}

/// Pure, cross-platform (no `dart:io` or `dart:isolate`) evolutionary level search.
final class EvolutionSearch {
  const EvolutionSearch._();

  static List<GeneratedLevel> runWorker({
    required Map<String, Object?> specJson,
    required int targetCount,
    required int maxIterations,
    required int populationSize,
    required int seed,
    required int maxSolverStates,
    required bool pruneDeadFloorAlcoves,
    required int workerIndex,
  }) {
    final spec = LevelSpec.fromJson(specJson);
    final rng = math.Random(seed);
    final results = <GeneratedLevel>[];
    final acceptedSignatures = <String>{};

    var population = <_ScoredCandidate>[];

    for (var iter = 0;
        iter < maxIterations && results.length < targetCount;
        iter++) {
      final LevelDefinition candidate;
      if (population.length < populationSize || rng.nextDouble() < 0.28) {
        candidate = LevelMutator.generateSeed(
          spec,
          rng,
          levelId: '${spec.id}_w${workerIndex}_$iter',
        );
      } else {
        final parentA = population[rng.nextInt(math.min(4, population.length))];
        final parentB = population[rng.nextInt(population.length)];
        final parent = parentA.fitness >= parentB.fitness ? parentA : parentB;
        candidate = LevelMutator.mutate(parent.level, spec, rng);
      }

      if (!exitStructurallyReachable(candidate)) continue;

      final scored = _evaluateCandidate(
        candidate,
        spec,
        maxSolverStates: maxSolverStates,
      );

      if (scored.fullyVerified) {
        final pruned = ClutterPruner.prune(
          candidate,
          spec,
          maxStatesPerPass: maxSolverStates * 2,
          pruneDeadFloorAlcoves: pruneDeadFloorAlcoves,
        );
        if (pruned.report.passed) {
          final sig = layoutSignature(pruned.level);
          if (acceptedSignatures.add(sig)) {
            results.add(
              GeneratedLevel(
                level: pruned.level,
                report: pruned.report,
                pruneResult: pruned,
                attempts: iter + 1,
                seed: seed,
              ),
            );
            population.clear();
            continue;
          }
        }
      }

      population.add(scored);
      if (population.length > populationSize * 2) {
        population.sort((a, b) => b.fitness.compareTo(a.fitness));
        population = population.sublist(0, populationSize);
      }
    }

    return results;
  }

  static _ScoredCandidate _evaluateCandidate(
    LevelDefinition level,
    LevelSpec spec, {
    required int maxSolverStates,
  }) {
    final pass1 = MacroSolver.solve(
      level,
      options: SolverOptions(
        maxExploredStates: maxSolverStates,
        maxMacroSteps: spec.maxMacroSteps,
      ),
    );

    if (!pass1.solvable) {
      return _ScoredCandidate(
        level: level,
        fitness: pass1.hitStateLimit ? -500.0 : -1000.0,
        fullyVerified: false,
      );
    }

    final lStar = pass1.optimalSteps;
    if (lStar < spec.minMacroSteps) {
      return _ScoredCandidate(
        level: level,
        fitness: 20.0 + lStar * 25.0,
        fullyVerified: false,
      );
    }

    final report = NecessityVerifier.verify(
      level,
      spec,
      maxStatesPerPass: maxSolverStates,
      stopOnFirstFailure: false,
    );

    final passRatio =
        report.totalChecks == 0 ? 1.0 : report.passedCount / report.totalChecks;
    final fitness = 200.0 + passRatio * 300.0 + lStar * 3.0;
    return _ScoredCandidate(
      level: level,
      fitness: fitness,
      fullyVerified: report.passed,
    );
  }

  static bool exitStructurallyReachable(LevelDefinition level) {
    final allOpen = BoardEquilibrium(
      plateActive: const {},
      jammedIds: const {},
      activeJammerRays: const {},
      nodeOutputs: const {},
      laserSegments: const [],
      receiverActive: const {},
      gateOpen: {for (final g in level.gates) g.id: true},
      faultedGateIds: const {},
      faultedReceiverIds: const {},
      faultedNodeIds: const {},
      convergedTicks: 0,
      hadCycleFault: false,
    );
    final zone = Reachability.computeZone(
      level: level,
      equilibrium: allOpen,
      occupiedCells: const {},
      holdingItem: false,
      startPos: level.initialPlayerPos,
    );
    return zone.containsIndex(level.indexOf(level.exitPos));
  }

  static String layoutSignature(LevelDefinition level) {
    final json = LevelCodec.toJson(level);
    json.remove('id');
    json.remove('name');
    return json.toString();
  }
}

final class _ScoredCandidate {
  const _ScoredCandidate({
    required this.level,
    required this.fitness,
    required this.fullyVerified,
  });

  final LevelDefinition level;
  final double fitness;
  final bool fullyVerified;
}
