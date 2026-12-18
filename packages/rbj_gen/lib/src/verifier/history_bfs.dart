import 'dart:collection';

import 'package:rbj_core/rbj_core.dart';

import '../spec/level_spec.dart';

/// Result of a history-augmented counterfactual BFS pass.
final class CounterfactualBfsResult {
  const CounterfactualBfsResult({
    required this.solvable,
    required this.hitStateLimit,
    required this.exploredStates,
  });

  final bool solvable;
  final bool hitStateLimit;
  final int exploredStates;
}

/// History-aware counterfactual BFS used by Pass 2 of [NecessityVerifier] to prove
/// multi-step temporal constraints (`must_reuse`, `must_disconnect`, `must_switch_color`)
/// cannot be bypassed by any path in the state space.
final class HistoryCounterfactualBfs {
  const HistoryCounterfactualBfs._();

  /// Returns `solvable: false` iff NO valid solution exists without placing a tool
  /// matching [req] at least `req.minTimes` times.
  static CounterfactualBfsResult forbidReuse(
    LevelDefinition level,
    ReuseRequirement req, {
    int maxExploredStates = 120000,
    int? maxMacroSteps,
  }) {
    final matchingIds = <String>[
      for (final item in level.initialItems)
        if (req.matches(item.id, item.kind)) item.id,
      if (level.initialHeldItem != null &&
          req.matches(level.initialHeldItem!.id, level.initialHeldItem!.kind))
        level.initialHeldItem!.id,
    ]..sort();

    if (matchingIds.isEmpty) {
      return const CounterfactualBfsResult(
        solvable: true,
        hitStateLimit: false,
        exploredStates: 0,
      );
    }

    return _runAugmentedBfs<List<int>>(
      level: level,
      initialHistory: List<int>.filled(matchingIds.length, 0),
      historyKey: (counts) => counts.join(','),
      stepHistory:
          (prevCounts, action, beforeState, beforeEq, afterState, afterEq) {
        if (action is PlaceMacroAction) {
          final idx = matchingIds.indexOf(action.itemId);
          if (idx != -1) {
            final nextCount = prevCounts[idx] + 1;
            if (nextCount >= req.minTimes) {
              // Forbidden! Would satisfy reuse >= minTimes.
              return null;
            }
            final updated = List<int>.of(prevCounts);
            updated[idx] = nextCount;
            return updated;
          }
        }
        return prevCounts;
      },
      maxExploredStates: maxExploredStates,
      maxMacroSteps: maxMacroSteps,
    );
  }

  /// Returns `solvable: false` iff NO valid solution exists without first activating
  /// a matching optical link or jammer connection `(source -> target)` and later
  /// severing/disconnecting it.
  static CounterfactualBfsResult forbidDisconnect(
    LevelDefinition level,
    DisconnectRequirement req, {
    int maxExploredStates = 120000,
    int? maxMacroSteps,
  }) {
    final startState = BoardState.initial(level);
    final startEq = BoardEvaluator.evaluate(level, startState);
    final initialActive = _matchingActiveEdges(level, startState, startEq, req);

    return _runAugmentedBfs<Set<String>>(
      level: level,
      initialHistory: initialActive,
      historyKey: (edges) {
        final sorted = edges.toList()..sort();
        return sorted.join(';');
      },
      stepHistory:
          (everActive, action, beforeState, beforeEq, afterState, afterEq) {
        final nowActive = _matchingActiveEdges(level, afterState, afterEq, req);
        // If ANY previously active matching edge is now disconnected -> FORBIDDEN!
        for (final edge in everActive) {
          if (!nowActive.contains(edge)) {
            return null;
          }
        }
        return {...everActive, ...nowActive};
      },
      maxExploredStates: maxExploredStates,
      maxMacroSteps: maxMacroSteps,
    );
  }

  /// Returns `solvable: false` iff NO valid solution exists without either:
  /// - a Connector emitting both Red and Blue at different stages, or
  /// - a ColorConverter actively inverting Red <-> Blue.
  static CounterfactualBfsResult forbidColorSwitch(
    LevelDefinition level, {
    int maxExploredStates = 120000,
    int? maxMacroSteps,
  }) {
    final relayIds = <String>[
      for (final item in level.initialItems)
        if (item.kind.isOpticalRelay) item.id,
      if (level.initialHeldItem != null &&
          level.initialHeldItem!.kind.isOpticalRelay)
        level.initialHeldItem!.id,
    ]..sort();

    final startState = BoardState.initial(level);
    final startEq = BoardEvaluator.evaluate(level, startState);

    final initColors = <String, LaserColor>{};
    for (final item in startState.placedItems) {
      if (!item.kind.isOpticalRelay) continue;
      final out = startEq.nodeOutputs[item.id];
      if (out != null && out.isActive) {
        if (item.kind == ToolKind.colorConverter) {
          // Even initial state uses active color conversion; cannot forbid initial state
          // unless player breaks it, wait: if start already converts, return unsolvable!
          return const CounterfactualBfsResult(
            solvable: false,
            hitStateLimit: false,
            exploredStates: 1,
          );
        }
        initColors[item.id] = out.color!;
      }
    }

    return _runAugmentedBfs<Map<String, LaserColor>>(
      level: level,
      initialHistory: initColors,
      historyKey: (colors) {
        final buf = StringBuffer();
        for (final id in relayIds) {
          final c = colors[id];
          buf.write(c == null ? '-' : (c == LaserColor.red ? 'R' : 'B'));
        }
        return buf.toString();
      },
      stepHistory:
          (prevColors, action, beforeState, beforeEq, afterState, afterEq) {
        final nextColors = Map<String, LaserColor>.of(prevColors);
        for (final item in afterState.placedItems) {
          if (!item.kind.isOpticalRelay) continue;
          final out = afterEq.nodeOutputs[item.id];
          if (out == null || !out.isActive) continue;
          if (item.kind == ToolKind.colorConverter) {
            // ColorConverter actively inverted Red <-> Blue -> FORBIDDEN!
            return null;
          }
          final seen = nextColors[item.id];
          if (seen != null && seen != out.color!) {
            // Connector switched colors -> FORBIDDEN!
            return null;
          }
          nextColors[item.id] = out.color!;
        }
        return nextColors;
      },
      maxExploredStates: maxExploredStates,
      maxMacroSteps: maxMacroSteps,
    );
  }

  static Set<String> _matchingActiveEdges(
    LevelDefinition level,
    BoardState state,
    BoardEquilibrium eq,
    DisconnectRequirement req,
  ) {
    final itemKinds = <String, ToolKind>{
      for (final item in state.placedItems) item.id: item.kind,
    };
    final edges = <String>{};

    for (final seg in eq.laserSegments) {
      if (!seg.reachedTarget) continue;
      if (req.matches(seg.fromId, itemKinds[seg.fromId], seg.toId)) {
        edges.add('L:${seg.fromId}->${seg.toId}');
      }
    }
    for (final ray in eq.activeJammerRays.values) {
      if (req.matches(ray.jammerId, ToolKind.jammer, ray.targetId)) {
        edges.add('J:${ray.jammerId}->${ray.targetId}');
      }
    }
    return edges;
  }

  static CounterfactualBfsResult _runAugmentedBfs<H>({
    required LevelDefinition level,
    required H initialHistory,
    required String Function(H history) historyKey,
    required H? Function(
      H prevHistory,
      MacroAction action,
      BoardState beforeState,
      BoardEquilibrium beforeEq,
      BoardState afterState,
      BoardEquilibrium afterEq,
    ) stepHistory,
    required int maxExploredStates,
    required int? maxMacroSteps,
  }) {
    final startState = BoardState.initial(level);
    final startEq = BoardEvaluator.evaluate(level, startState);
    final exitIdx = level.indexOf(level.exitPos);

    final startOccupied = {
      for (final item in startState.placedItems) level.indexOf(item.pos),
    };
    final startZone = Reachability.computeZone(
      level: level,
      equilibrium: startEq,
      occupiedCells: startOccupied,
      holdingItem: startState.isHoldingItem,
      startPos: startState.playerPos,
    );

    if (startZone.containsIndex(exitIdx)) {
      return const CounterfactualBfsResult(
        solvable: true,
        hitStateLimit: false,
        exploredStates: 1,
      );
    }

    final visited = <String>{};
    String makeKey(BoardState s, int zoneId, H hist) {
      final sorted = List<PlacedItem>.of(s.placedItems)
        ..sort((a, b) => a.id.compareTo(b.id));
      final buf = StringBuffer()
        ..write('Z$zoneId|H:${s.heldItem?.id ?? '-'}|K:${historyKey(hist)}|P:');
      for (final item in sorted) {
        final idx = level.indexOf(item.pos);
        final links = item.linkedTargetIds.toList()..sort();
        buf.write(
            '${item.id}@$idx[${links.join(',')}|${item.jamTargetId ?? ''}],');
      }
      return buf.toString();
    }

    visited.add(makeKey(startState, startZone.canonicalId, initialHistory));
    final queue = Queue<
        ({
          BoardState state,
          BoardEquilibrium eq,
          WalkableZone zone,
          H hist,
          int depth
        })>()
      ..add((
        state: startState,
        eq: startEq,
        zone: startZone,
        hist: initialHistory,
        depth: 0,
      ));

    var explored = 0;

    while (queue.isNotEmpty) {
      if (explored >= maxExploredStates) {
        return CounterfactualBfsResult(
          solvable: false,
          hitStateLimit: true,
          exploredStates: explored,
        );
      }

      final curr = queue.removeFirst();
      explored++;

      if (maxMacroSteps != null && curr.depth + 1 > maxMacroSteps) continue;

      // Reuse single-step MacroSolver expansion by solving depth=1 with a capturing filter!
      final expanded =
          <({MacroAction action, BoardState state, BoardEquilibrium eq})>[];
      MacroSolver.solve(
        level,
        initialState: curr.state,
        options: SolverOptions(
          usePlacementEquivalencePruning: true,
          preserveItemIdsInStateKey: true,
          maxMacroSteps: 1,
          transitionFilter: (beforeS, beforeE, action, afterS, afterE) {
            if (action is! ReachExitMacroAction) {
              expanded.add((action: action, state: afterS, eq: afterE));
            }
            return false; // Capture all 1-step neighbors without enqueueing inside inner solver.
          },
        ),
      );

      for (final next in expanded) {
        final nextHist = stepHistory(
          curr.hist,
          next.action,
          curr.state,
          curr.eq,
          next.state,
          next.eq,
        );
        if (nextHist == null) continue;

        final nextOccupied = {
          for (final item in next.state.placedItems) level.indexOf(item.pos),
        };
        final nextZone = Reachability.computeZone(
          level: level,
          equilibrium: next.eq,
          occupiedCells: nextOccupied,
          holdingItem: next.state.isHoldingItem,
          startPos: next.state.playerPos,
        );

        if (nextZone.containsIndex(exitIdx)) {
          if (maxMacroSteps == null || curr.depth + 2 <= maxMacroSteps) {
            return CounterfactualBfsResult(
              solvable: true,
              hitStateLimit: false,
              exploredStates: explored,
            );
          }
        }

        final key = makeKey(next.state, nextZone.canonicalId, nextHist);
        if (visited.add(key)) {
          queue.add((
            state: next.state,
            eq: next.eq,
            zone: nextZone,
            hist: nextHist,
            depth: curr.depth + 1,
          ));
        }
      }
    }

    return CounterfactualBfsResult(
      solvable: false,
      hitStateLimit: false,
      exploredStates: explored,
    );
  }
}
