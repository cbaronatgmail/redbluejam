import 'package:rbj_core/rbj_core.dart';

import '../spec/level_spec.dart';
import 'history_bfs.dart';
import 'level_transforms.dart';

/// Individual counterfactual verification outcome produced in Pass 2.
final class CheckResult {
  const CheckResult({
    required this.name,
    required this.passed,
    required this.detail,
  });

  final String name;
  final bool passed;
  final String detail;

  @override
  String toString() => '[${passed ? 'PASS' : 'FAIL'}] $name: $detail';
}

/// Complete Two-Pass Necessity Verification report.
final class VerificationReport {
  VerificationReport({
    required this.passed,
    required this.solvable,
    required this.optimalSteps,
    required this.pass1Result,
    required List<CheckResult> checks,
  }) : checks = List.unmodifiable(checks);

  final bool passed;
  final bool solvable;
  final int optimalSteps;
  final SolveResult pass1Result;
  final List<CheckResult> checks;

  int get passedCount => checks.where((c) => c.passed).length;
  int get totalChecks => checks.length;

  List<CheckResult> get failures =>
      checks.where((c) => !c.passed).toList(growable: false);
}

/// Implements the Two-Pass Necessity Verifier from PLAN.md Phase 3:
/// - **Pass 1:** Unrestricted Macro-Action BFS verifying solvability and `L*` bounds.
/// - **Pass 2:** Counterfactual BFS suite proving every required maneuver and
///   mandatory entity/obstacle cannot be bypassed or cheesed.
final class NecessityVerifier {
  const NecessityVerifier._();

  static VerificationReport verify(
    LevelDefinition level,
    LevelSpec spec, {
    int maxStatesPerPass = 120000,
    bool stopOnFirstFailure = false,
  }) {
    final checks = <CheckResult>[];

    // Pass 1: Baseline optimal solve.
    final pass1 = MacroSolver.solve(
      level,
      options: SolverOptions(
        maxExploredStates: maxStatesPerPass,
        maxMacroSteps: spec.maxMacroSteps,
      ),
    );

    if (!pass1.solvable) {
      checks.add(
        CheckResult(
          name: 'pass1_solvable',
          passed: false,
          detail: pass1.hitStateLimit
              ? 'Exceeded state budget ($maxStatesPerPass)'
              : 'Unsolvable within <= ${spec.maxMacroSteps} macro steps',
        ),
      );
      return VerificationReport(
        passed: false,
        solvable: false,
        optimalSteps: -1,
        pass1Result: pass1,
        checks: checks,
      );
    }

    final lStar = pass1.optimalSteps;
    final inStepBounds =
        lStar >= spec.minMacroSteps && lStar <= spec.maxMacroSteps;
    checks.add(
      CheckResult(
        name: 'pass1_step_bounds',
        passed: inStepBounds,
        detail:
            'L*=$lStar (expected [${spec.minMacroSteps}, ${spec.maxMacroSteps}])',
      ),
    );
    if (!inStepBounds && stopOnFirstFailure) {
      return VerificationReport(
        passed: false,
        solvable: true,
        optimalSteps: lStar,
        pass1Result: pass1,
        checks: checks,
      );
    }

    // Pass 2 budget: allow slightly deeper counterfactual paths (+4 steps) to catch
    // longer non-optimal cheeses that avoid the required entity/maneuver.
    final pass2MaxSteps = spec.maxMacroSteps + 4;
    final req = spec.requirements;

    bool addCheck(CheckResult res) {
      checks.add(res);
      return !res.passed && stopOnFirstFailure;
    }

    // 1. All-entities-mandatory checks.
    if (req.allEntitiesMandatory) {
      // 1a. Carryable items: removing any item must make the level UNSOLVABLE.
      for (final item in level.initialItems) {
        final reduced = LevelTransforms.withoutItem(level, item.id);
        final res = MacroSolver.solve(
          reduced,
          options: SolverOptions(
            maxExploredStates: maxStatesPerPass,
            maxMacroSteps: pass2MaxSteps,
          ),
        );
        final ok = !res.solvable && !res.hitStateLimit;
        if (addCheck(
          CheckResult(
            name: 'mandatory_item:${item.id}',
            passed: ok,
            detail: ok
                ? 'Unsolvable without ${item.id} (${item.kind.name})'
                : 'Cheese found: still solvable in ${res.optimalSteps} steps without ${item.id}',
          ),
        )) {
          return _finish(pass1, checks);
        }
      }

      // 1b. Emitters: removing an emitter must either break solvability (power source)
      //     OR strictly shorten L* (interferer/obstacle forcing a jam/crate/detour).
      for (final emitter in level.emitters) {
        final reduced = LevelTransforms.withoutEmitter(level, emitter.id);
        final res = MacroSolver.solve(
          reduced,
          options: SolverOptions(
            maxExploredStates: maxStatesPerPass,
            maxMacroSteps: pass2MaxSteps,
          ),
        );
        final ok = (!res.solvable && !res.hitStateLimit) ||
            (res.solvable && res.optimalSteps < lStar);
        if (addCheck(
          CheckResult(
            name: 'mandatory_emitter:${emitter.id}',
            passed: ok,
            detail: !res.solvable
                ? 'Unsolvable without emitter ${emitter.id}'
                : (ok
                    ? 'Removing obstacle emitter ${emitter.id} collapses L* ($lStar -> ${res.optimalSteps})'
                    : 'Redundant emitter ${emitter.id}: removing keeps L*=${res.optimalSteps}'),
          ),
        )) {
          return _finish(pass1, checks);
        }
      }

      // 1c. Receivers: disabling a receiver must either break solvability or collapse L*.
      for (final receiver in level.receivers) {
        final res = _solveWithDisabledSource(
          level: level,
          sourceId: receiver.id,
          isReceiver: true,
          maxStates: maxStatesPerPass,
          maxSteps: pass2MaxSteps,
        );
        final ok = (!res.solvable && !res.hitStateLimit) ||
            (res.solvable && res.optimalSteps < lStar);
        if (addCheck(
          CheckResult(
            name: 'mandatory_receiver:${receiver.id}',
            passed: ok,
            detail: !res.solvable
                ? 'Unsolvable with receiver ${receiver.id} disabled'
                : (ok
                    ? 'Disabling receiver ${receiver.id} collapses L* ($lStar -> ${res.optimalSteps})'
                    : 'Unused receiver ${receiver.id}'),
          ),
        )) {
          return _finish(pass1, checks);
        }
      }

      // 1d. Pressure Plates: forbidding a plate from activating must break solvability or collapse L*.
      for (final plate in level.pressurePlates) {
        final res = _solveWithDisabledSource(
          level: level,
          sourceId: plate.id,
          isReceiver: false,
          maxStates: maxStatesPerPass,
          maxSteps: pass2MaxSteps,
        );
        final ok = (!res.solvable && !res.hitStateLimit) ||
            (res.solvable && res.optimalSteps < lStar);
        if (addCheck(
          CheckResult(
            name: 'mandatory_plate:${plate.id}',
            passed: ok,
            detail: !res.solvable
                ? 'Unsolvable without plate ${plate.id}'
                : (ok
                    ? 'Disabling plate ${plate.id} collapses L* ($lStar -> ${res.optimalSteps})'
                    : 'Unused pressure plate ${plate.id}'),
          ),
        )) {
          return _finish(pass1, checks);
        }
      }

      // 1e. Gates (obstacle check): bypassing Gate G -> Floor must strictly shorten L*.
      for (final gate in level.gates) {
        final bypassed = LevelTransforms.withoutGate(level, gate.id);
        final res = MacroSolver.solve(
          bypassed,
          options: SolverOptions(
            maxExploredStates: maxStatesPerPass,
            maxMacroSteps: lStar,
          ),
        );
        final ok = res.solvable && res.optimalSteps < lStar;
        if (addCheck(
          CheckResult(
            name: 'mandatory_gate:${gate.id}',
            passed: ok,
            detail: ok
                ? 'Bypassing gate ${gate.id} collapses L* ($lStar -> ${res.optimalSteps})'
                : 'Redundant gate ${gate.id}: bypassing leaves L*=${res.optimalSteps}',
          ),
        )) {
          return _finish(pass1, checks);
        }
      }

      // 1f. Windows (per-tile optical + barrier check):
      //     Window -> Wall must hurt solvability/L*; Window -> Floor must collapse L*.
      for (var i = 0; i < level.cellCount; i++) {
        if (level.tileAtIndex(i) != TileKind.window) continue;
        final pos = level.posOf(i);
        final asWall = LevelTransforms.replaceTile(level, pos, TileKind.wall);
        final wallRes = MacroSolver.solve(
          asWall,
          options: SolverOptions(
            maxExploredStates: maxStatesPerPass,
            maxMacroSteps: lStar,
          ),
        );
        final opticsNeeded = !wallRes.solvable || wallRes.optimalSteps > lStar;
        final asFloor = LevelTransforms.replaceTile(level, pos, TileKind.floor);
        final floorRes = MacroSolver.solve(
          asFloor,
          options: SolverOptions(
            maxExploredStates: maxStatesPerPass,
            maxMacroSteps: lStar,
          ),
        );
        final barrierNeeded =
            floorRes.solvable && floorRes.optimalSteps < lStar;
        final ok = opticsNeeded && barrierNeeded;
        if (addCheck(
          CheckResult(
            name: 'mandatory_window:$pos',
            passed: ok,
            detail: ok
                ? 'Window $pos needed for sightline AND blocks shortcut (${floorRes.optimalSteps} < $lStar)'
                : 'Redundant window at $pos (opticsNeeded=$opticsNeeded, barrierNeeded=$barrierNeeded)',
          ),
        )) {
          return _finish(pass1, checks);
        }
      }

      // 1g. ItemBarriers (dual check: I -> Floor must collapse L* for at least one tile,
      //     and each I -> Window must hurt solvability/L* unless part of a needed multi-tile wall).
      final barrierPositions = <GridPos>[
        for (var i = 0; i < level.cellCount; i++)
          if (level.tileAtIndex(i) == TileKind.itemBarrier) level.posOf(i),
      ];
      if (barrierPositions.isNotEmpty) {
        final allFloor = LevelTransforms.replaceAllTiles(
          level,
          TileKind.itemBarrier,
          TileKind.floor,
        );
        final floorRes = MacroSolver.solve(
          allFloor,
          options: SolverOptions(
            maxExploredStates: maxStatesPerPass,
            maxMacroSteps: lStar,
          ),
        );
        final allWindow = LevelTransforms.replaceAllTiles(
          level,
          TileKind.itemBarrier,
          TileKind.window,
        );
        final winRes = MacroSolver.solve(
          allWindow,
          options: SolverOptions(
            maxExploredStates: maxStatesPerPass,
            maxMacroSteps: pass2MaxSteps,
          ),
        );
        final blocksCarry = floorRes.solvable &&
            (floorRes.optimalSteps < lStar ||
                _neutralizingBarrierBreaksMandatoryEntity(
                  allFloorLevel: allFloor,
                  baseOptimalSteps: floorRes.optimalSteps,
                  maxStates: maxStatesPerPass,
                  maxSteps: pass2MaxSteps,
                ));
        final needsEmptyWalk = !winRes.solvable || winRes.optimalSteps > lStar;
        final ok = blocksCarry && needsEmptyWalk;
        if (addCheck(
          CheckResult(
            name: 'mandatory_item_barriers',
            passed: ok,
            detail: ok
                ? 'ItemBarriers enforce empty-handed crossing AND block carrying shortcuts'
                : 'ItemBarriers not both carrying-blocking ($blocksCarry) and empty-walk-needed ($needsEmptyWalk)',
          ),
        )) {
          return _finish(pass1, checks);
        }
      }
    }

    // 2. Behavioral maneuver checks (Pass 2 must be strictly UNSOLVABLE).
    if (req.mustUseJammer) {
      final res = MacroSolver.solve(
        level,
        options: SolverOptions(
          maxExploredStates: maxStatesPerPass,
          maxMacroSteps: pass2MaxSteps,
          transitionFilter: (_, __, ___, ____, afterEq) =>
              afterEq.activeJammerRays.isEmpty,
        ),
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_use_jammer',
          passed: ok,
          detail: ok
              ? 'Unsolvable without active Jammer'
              : 'Cheese found: solvable in ${res.optimalSteps} steps without active Jammer',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    if (req.mustUseConverter) {
      final res = MacroSolver.solve(
        level,
        options: SolverOptions(
          maxExploredStates: maxStatesPerPass,
          maxMacroSteps: pass2MaxSteps,
          transitionFilter: (_, __, ___, afterState, afterEq) {
            for (final item in afterState.placedItems) {
              if (item.kind == ToolKind.colorConverter &&
                  (afterEq.nodeOutputs[item.id]?.isActive ?? false)) {
                return false;
              }
            }
            return true;
          },
        ),
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_use_converter',
          passed: ok,
          detail: ok
              ? 'Unsolvable without active ColorConverter'
              : 'Cheese found: solvable in ${res.optimalSteps} steps without ColorConverter',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    if (req.mustCrossBeamBlock) {
      final res = MacroSolver.solve(
        level,
        options: SolverOptions(
          maxExploredStates: maxStatesPerPass,
          maxMacroSteps: pass2MaxSteps,
          transitionFilter: (_, __, action, ___, afterEq) {
            if (action is PlaceMacroAction &&
                afterEq.laserSegments.any((s) => s.cutByCrossing)) {
              return false;
            }
            return true;
          },
        ),
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_cross_beam_block',
          passed: ok,
          detail: ok
              ? 'Unsolvable without creating a beam-crossing cut'
              : 'Cheese found: solvable without beam-crossing cut',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    if (req.mustTraverseBarrierEmpty) {
      final asWindow = LevelTransforms.replaceAllTiles(
        level,
        TileKind.itemBarrier,
        TileKind.window,
      );
      final res = MacroSolver.solve(
        asWindow,
        options: SolverOptions(
          maxExploredStates: maxStatesPerPass,
          maxMacroSteps: pass2MaxSteps,
        ),
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_traverse_barrier_empty',
          passed: ok,
          detail: ok
              ? 'Unsolvable without walking empty-handed through ItemBarrier'
              : 'Cheese found: solvable without traversing ItemBarrier',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    if (req.mustOccludeBeamWithCrate) {
      final res = MacroSolver.solve(
        level,
        options: SolverOptions(
          maxExploredStates: maxStatesPerPass,
          maxMacroSteps: pass2MaxSteps,
          transitionFilter: (_, __, action, afterState, ___) {
            if (action is PlaceMacroAction &&
                action.itemKind == ToolKind.crate) {
              if (_crateOccludesAnyConfiguredRay(
                level,
                afterState,
                action.targetPos,
              )) {
                return false;
              }
            }
            return true;
          },
        ),
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_occlude_beam_with_crate',
          passed: ok,
          detail: ok
              ? 'Unsolvable without occluding a ray using a Crate'
              : 'Cheese found: solvable without Crate beam occlusion',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    if (req.mustWinHopPriority) {
      final res = MacroSolver.solve(
        level,
        options: SolverOptions(
          maxExploredStates: maxStatesPerPass,
          maxMacroSteps: pass2MaxSteps,
          transitionFilter: (_, __, ___, afterState, afterEq) {
            return !_hasUnequalHopPriorityWin(afterState, afterEq);
          },
        ),
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_win_hop_priority',
          passed: ok,
          detail: ok
              ? 'Unsolvable without winning a Red-vs-Blue hop-count clash'
              : 'Cheese found: solvable without hop-count clash',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    // 3. History-dependent Pass 2 counterfactual checks.
    for (final reuse in req.mustReuse) {
      final res = HistoryCounterfactualBfs.forbidReuse(
        level,
        reuse,
        maxExploredStates: maxStatesPerPass,
        maxMacroSteps: pass2MaxSteps,
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_reuse:${reuse.target}>=${reuse.minTimes}',
          passed: ok,
          detail: ok
              ? 'Unsolvable without placing ${reuse.target} >= ${reuse.minTimes} times'
              : 'Cheese found: solvable with fewer than ${reuse.minTimes} placements',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    for (final disc in req.mustDisconnect) {
      final res = HistoryCounterfactualBfs.forbidDisconnect(
        level,
        disc,
        maxExploredStates: maxStatesPerPass,
        maxMacroSteps: pass2MaxSteps,
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_disconnect:${disc.source}->${disc.target}',
          passed: ok,
          detail: ok
              ? 'Unsolvable without disconnecting ${disc.source}->${disc.target}'
              : 'Cheese found: solvable without disconnecting ${disc.source}->${disc.target}',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    if (req.mustSwitchColor) {
      final res = HistoryCounterfactualBfs.forbidColorSwitch(
        level,
        maxExploredStates: maxStatesPerPass,
        maxMacroSteps: pass2MaxSteps,
      );
      final ok = !res.solvable && !res.hitStateLimit;
      if (addCheck(
        CheckResult(
          name: 'must_switch_color',
          passed: ok,
          detail: ok
              ? 'Unsolvable without switching laser color'
              : 'Cheese found: solvable without switching laser color',
        ),
      )) {
        return _finish(pass1, checks);
      }
    }

    return _finish(pass1, checks);
  }

  static VerificationReport _finish(
    SolveResult pass1,
    List<CheckResult> checks,
  ) {
    final allPassed = checks.every((c) => c.passed);
    return VerificationReport(
      passed: allPassed,
      solvable: pass1.solvable,
      optimalSteps: pass1.optimalSteps,
      pass1Result: pass1,
      checks: checks,
    );
  }

  /// Checks whether disabling [sourceId] (preventing it from ever being active,
  /// or bypassing any Inverted Gate it locks closed) leaves the level unsolvable
  /// or collapses `L*`.
  static SolveResult _solveWithDisabledSource({
    required LevelDefinition level,
    required String sourceId,
    required bool isReceiver,
    required int maxStates,
    required int maxSteps,
  }) {
    // Check if sourceId drives an Inverted Gate that starts CLOSED because sourceId starts active.
    final drivesInverted = level.gates.any(
      (g) => g.kind == GateKind.inverted && g.primarySourceId == sourceId,
    );
    if (drivesInverted) {
      // Simulating "this source never locks the inverted gate": bypass its inverted gates.
      var modified = level;
      for (final g in level.gates) {
        if (g.kind == GateKind.inverted && g.primarySourceId == sourceId) {
          modified = LevelTransforms.withoutGate(modified, g.id);
        }
      }
      return MacroSolver.solve(
        modified,
        options: SolverOptions(
          maxExploredStates: maxStates,
          maxMacroSteps: maxSteps,
        ),
      );
    }

    // Standard / DualColor source: forbid states where this source activates.
    return MacroSolver.solve(
      level,
      options: SolverOptions(
        maxExploredStates: maxStates,
        maxMacroSteps: maxSteps,
        transitionFilter: (_, __, ___, ____, afterEq) {
          return isReceiver
              ? !afterEq.isReceiverActive(sourceId)
              : !afterEq.isPlateActive(sourceId);
        },
      ),
    );
  }

  static bool _crateOccludesAnyConfiguredRay(
    LevelDefinition level,
    BoardState state,
    GridPos cratePos,
  ) {
    final center = cratePos.center;
    final nodePositions = <String, GridPos>{
      for (final e in level.emitters) e.id: e.pos,
      for (final r in level.receivers) r.id: r.pos,
      for (final item in state.placedItems)
        if (item.kind.isOpticalRelay) item.id: item.pos,
    };

    for (final e in level.emitters) {
      for (final targetId in e.fixedTargetIds) {
        final tPos = nodePositions[targetId];
        if (tPos == null) continue;
        if (Geometry.segmentCircleHitT(
              start: e.pos.center,
              end: tPos.center,
              center: center,
              radius: Geometry.crateRadius,
            ) !=
            null) {
          return true;
        }
      }
    }

    for (final item in state.placedItems) {
      if (!item.kind.isOpticalRelay) continue;
      for (final targetId in item.linkedTargetIds) {
        final tPos = nodePositions[targetId];
        if (tPos == null) continue;
        if (Geometry.segmentCircleHitT(
              start: item.pos.center,
              end: tPos.center,
              center: center,
              radius: Geometry.crateRadius,
            ) !=
            null) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _neutralizingBarrierBreaksMandatoryEntity({
    required LevelDefinition allFloorLevel,
    required int baseOptimalSteps,
    required int maxStates,
    required int maxSteps,
  }) {
    // Neutralizing ItemBarriers into Floor invalidates a mandatory item if any
    // item becomes skippable without barriers.
    for (final item in allFloorLevel.initialItems) {
      final res = MacroSolver.solve(
        LevelTransforms.withoutItem(allFloorLevel, item.id),
        options: SolverOptions(
          maxExploredStates: maxStates,
          maxMacroSteps: maxSteps,
        ),
      );
      if (res.solvable) return true;
    }
    // Or invalidates a mandatory pressure plate if removing the barrier lets
    // the player bypass pressing the plate.
    for (final plate in allFloorLevel.pressurePlates) {
      final res = MacroSolver.solve(
        allFloorLevel,
        options: SolverOptions(
          maxExploredStates: maxStates,
          maxMacroSteps: maxSteps,
          transitionFilter: (_, __, ___, ____, afterEq) =>
              !afterEq.isPlateActive(plate.id),
        ),
      );
      if (res.solvable) return true;
    }
    // Or invalidates a mandatory receiver if removing the barrier lets the
    // player bypass powering the receiver.
    for (final receiver in allFloorLevel.receivers) {
      final res = MacroSolver.solve(
        allFloorLevel,
        options: SolverOptions(
          maxExploredStates: maxStates,
          maxMacroSteps: maxSteps,
          transitionFilter: (_, __, ___, ____, afterEq) =>
              !afterEq.isReceiverActive(receiver.id),
        ),
      );
      if (res.solvable) return true;
    }
    // Or invalidates a mandatory gate if bypassing a gate no longer shortens L*.
    for (final gate in allFloorLevel.gates) {
      final res = MacroSolver.solve(
        LevelTransforms.withoutGate(allFloorLevel, gate.id),
        options: SolverOptions(
          maxExploredStates: maxStates,
          maxMacroSteps: baseOptimalSteps,
        ),
      );
      if (!res.solvable || res.optimalSteps >= baseOptimalSteps) return true;
    }
    return false;
  }

  static bool _hasUnequalHopPriorityWin(
    BoardState state,
    BoardEquilibrium eq,
  ) {
    final deliveredColorsByNode = <String, Set<LaserColor>>{};
    for (final seg in eq.laserSegments) {
      if (!seg.reachedTarget) continue;
      (deliveredColorsByNode[seg.toId] ??= <LaserColor>{}).add(seg.color);
    }
    for (final item in state.placedItems) {
      if (!item.kind.isOpticalRelay) continue;
      final out = eq.nodeOutputs[item.id];
      if (out == null) continue;
      // Case 1: Node directly receives both Red and Blue signals and resolves to one color.
      final colors = deliveredColorsByNode[item.id];
      if (colors != null && colors.length == 2 && out.isActive) {
        return true;
      }
      // Case 2: Equal-hop boundary neutralized crystal or head-on opposite-color clash on a chain.
      if (out.kind == LaserOutputKind.neutralized) {
        return true;
      }
    }
    // Case 3: Head-on opposite-color pressure clash on a direct link {A, B}.
    for (var i = 0; i < eq.laserSegments.length; i++) {
      final a = eq.laserSegments[i];
      if (!a.cutByCrossing) continue;
      for (var j = i + 1; j < eq.laserSegments.length; j++) {
        final b = eq.laserSegments[j];
        if (b.cutByCrossing &&
            a.fromId == b.toId &&
            a.toId == b.fromId &&
            a.color != b.color) {
          return true;
        }
      }
    }
    return false;
  }
}
