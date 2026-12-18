import 'package:rbj_core/rbj_core.dart';

import '../spec/level_spec.dart';
import '../verifier/level_transforms.dart';
import '../verifier/necessity_verifier.dart';

/// Outcome of running [ClutterPruner.prune] on a verified level.
final class PruneResult {
  const PruneResult({
    required this.level,
    required this.report,
    required this.windowsPruned,
    required this.barriersPruned,
    required this.floorsPruned,
    required this.entitiesPruned,
  });

  final LevelDefinition level;
  final VerificationReport report;
  final int windowsPruned;
  final int barriersPruned;
  final int floorsPruned;
  final int entitiesPruned;

  int get totalPruned =>
      windowsPruned + barriersPruned + floorsPruned + entitiesPruned;
}

/// Automated Clutter Pruner (PLAN.md Phase 3).
///
/// Iteratively converts unneeded Windows/ItemBarriers into Walls, fills dead
/// peripheral Floor alcoves into clean Walls, and strips unused entities—committing
/// a change IF AND ONLY IF `L*` and every Two-Pass Necessity check stay invariant.
final class ClutterPruner {
  const ClutterPruner._();

  static PruneResult prune(
    LevelDefinition level,
    LevelSpec spec, {
    int maxStatesPerPass = 120000,
    bool pruneDeadFloorAlcoves = true,
  }) {
    var curr = level;
    var report = NecessityVerifier.verify(
      curr,
      spec,
      maxStatesPerPass: maxStatesPerPass,
      stopOnFirstFailure: true,
    );
    if (!report.passed) {
      return PruneResult(
        level: curr,
        report: report,
        windowsPruned: 0,
        barriersPruned: 0,
        floorsPruned: 0,
        entitiesPruned: 0,
      );
    }

    final targetSteps = report.optimalSteps;
    var windowsPruned = 0;
    var barriersPruned = 0;
    var floorsPruned = 0;
    var entitiesPruned = 0;

    bool accept(LevelDefinition candidate) {
      final res = NecessityVerifier.verify(
        candidate,
        spec,
        maxStatesPerPass: maxStatesPerPass,
        stopOnFirstFailure: true,
      );
      if (res.passed && res.optimalSteps == targetSteps) {
        curr = candidate;
        report = res;
        return true;
      }
      return false;
    }

    var changed = true;
    while (changed) {
      changed = false;

      // Pass A: Convert unnecessary Windows -> Wall.
      for (var i = 0; i < curr.cellCount; i++) {
        if (curr.tileAtIndex(i) != TileKind.window) continue;
        final pos = curr.posOf(i);
        final candidate = LevelTransforms.replaceTile(curr, pos, TileKind.wall);
        if (accept(candidate)) {
          windowsPruned++;
          changed = true;
          break;
        }
      }
      if (changed) continue;

      // Pass B: Convert unnecessary ItemBarriers -> Wall or Window.
      for (var i = 0; i < curr.cellCount; i++) {
        if (curr.tileAtIndex(i) != TileKind.itemBarrier) continue;
        final pos = curr.posOf(i);
        final asWall = LevelTransforms.replaceTile(curr, pos, TileKind.wall);
        if (accept(asWall)) {
          barriersPruned++;
          changed = true;
          break;
        }
        final asWindow =
            LevelTransforms.replaceTile(curr, pos, TileKind.window);
        if (accept(asWindow)) {
          barriersPruned++;
          changed = true;
          break;
        }
      }
      if (changed) continue;

      // Pass C: Fill dead corner / alcove Floor cells (`>= 2` cardinal wall neighbors)
      // that aren't touched by initial setup or the optimal solution's micro-path.
      if (pruneDeadFloorAlcoves) {
        final protected =
            _protectedFloorCells(curr, report.pass1Result.actions);
        for (var y = 1; y < curr.height - 1; y++) {
          for (var x = 1; x < curr.width - 1; x++) {
            final pos = GridPos(x, y);
            final idx = curr.indexOf(pos);
            if (curr.tileAtIndex(idx) != TileKind.floor) continue;
            if (protected.contains(idx)) continue;
            if (_cardinalWallCount(curr, pos) < 2) continue;

            final candidate =
                LevelTransforms.replaceTile(curr, pos, TileKind.wall);
            if (accept(candidate)) {
              floorsPruned++;
              changed = true;
              break;
            }
          }
          if (changed) break;
        }
      }
      if (changed) continue;

      // Pass D: If `all_entities_mandatory` is false, strip unused items/gates/emitters.
      if (!spec.requirements.allEntitiesMandatory) {
        for (final item in curr.initialItems) {
          final candidate = LevelTransforms.withoutItem(curr, item.id);
          if (accept(candidate)) {
            entitiesPruned++;
            changed = true;
            break;
          }
        }
        if (changed) continue;

        for (final emitter in curr.emitters) {
          final candidate = LevelTransforms.withoutEmitter(curr, emitter.id);
          if (accept(candidate)) {
            entitiesPruned++;
            changed = true;
            break;
          }
        }
        if (changed) continue;

        for (final gate in curr.gates) {
          final candidate = LevelTransforms.withoutGate(curr, gate.id);
          if (accept(candidate)) {
            entitiesPruned++;
            changed = true;
            break;
          }
        }
      }
    }

    // Run final full (non-short-circuiting) verification report on pruned level.
    final finalReport = NecessityVerifier.verify(
      curr,
      spec,
      maxStatesPerPass: maxStatesPerPass,
      stopOnFirstFailure: false,
    );

    return PruneResult(
      level: curr,
      report: finalReport,
      windowsPruned: windowsPruned,
      barriersPruned: barriersPruned,
      floorsPruned: floorsPruned,
      entitiesPruned: entitiesPruned,
    );
  }

  static Set<int> _protectedFloorCells(
    LevelDefinition level,
    List<MacroAction> actions,
  ) {
    final protected = <int>{
      level.indexOf(level.initialPlayerPos),
      level.indexOf(level.exitPos),
      for (final item in level.initialItems) level.indexOf(item.pos),
    };

    try {
      final micro = MacroSolver.reconstructMicroSteps(level, actions);
      for (final step in micro) {
        switch (step) {
          case WalkMicroStep():
            protected.add(level.indexOf(step.toPos));
          case PickUpMicroStep():
            protected.add(level.indexOf(step.targetPos));
          case PlaceMicroStep():
            protected.add(level.indexOf(step.targetPos));
        }
      }
    } on StateError {
      // Fallback: protect all action coordinates directly if replay fails.
      for (final a in actions) {
        switch (a) {
          case PickUpMacroAction():
            protected.add(level.indexOf(a.itemPos));
            protected.add(level.indexOf(a.standPos));
          case PlaceMacroAction():
            protected.add(level.indexOf(a.targetPos));
            protected.add(level.indexOf(a.standPos));
          case ReachExitMacroAction():
            protected.add(level.indexOf(a.exitPos));
        }
      }
    }

    return protected;
  }

  static int _cardinalWallCount(LevelDefinition level, GridPos pos) {
    var count = 0;
    for (final n in pos.cardinalNeighbors) {
      if (!level.inBounds(n) || level.tileAt(n) == TileKind.wall) {
        count++;
      }
    }
    return count;
  }
}
