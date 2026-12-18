import 'dart:collection';

import '../engine/board_evaluator.dart';
import '../engine/game_actions.dart';
import '../engine/geometry.dart';
import '../model/board_state.dart';
import '../model/entities.dart';
import '../model/enums.dart';
import '../model/grid_pos.dart';
import '../model/level_definition.dart';
import 'macro_action.dart';
import 'reachability.dart';

/// Stateless uniform-cost FIFO Queue Macro-Action BFS solver with Placement
/// Equivalence Pruning and A* / BFS micro-path replay reconstruction.
final class MacroSolver {
  const MacroSolver._();

  /// Solves [level] (starting from [initialState] or [BoardState.initial]) and
  /// returns the exact shortest macro-action trace.
  static SolveResult solve(
    LevelDefinition level, {
    BoardState? initialState,
    SolverOptions options = const SolverOptions(),
  }) {
    final stopwatch = Stopwatch()..start();
    final startState = initialState ?? BoardState.initial(level);
    final startEq = BoardEvaluator.evaluate(level, startState);

    final exitIdx = level.indexOf(level.exitPos);
    final totalRelays = _countTotalOpticalRelays(startState);
    final staticSightlineProfiles = options.usePlacementEquivalencePruning
        ? _precomputeFloorSightlineSignatures(level)
        : null;

    final startOccupied = _occupiedSet(level, startState);
    final startZone = Reachability.computeZone(
      level: level,
      equilibrium: startEq,
      occupiedCells: startOccupied,
      holdingItem: startState.isHoldingItem,
      startPos: startState.playerPos,
    );

    if (startZone.containsIndex(exitIdx)) {
      final exitAction = ReachExitMacroAction(exitPos: level.exitPos);
      final afterState = startState.copyWith(playerPos: level.exitPos);
      final allowed = options.transitionFilter == null ||
          options.transitionFilter!(
            startState,
            startEq,
            exitAction,
            afterState,
            startEq,
          );
      if (allowed) {
        stopwatch.stop();
        return SolveResult(
          solvable: true,
          hitStateLimit: false,
          optimalSteps: 1,
          actions: [exitAction],
          exploredStates: 1,
          elapsedMicros: stopwatch.elapsedMicroseconds,
        );
      }
    }

    if (_isProvablyUnsolvableByStaticGates(level, startState)) {
      stopwatch.stop();
      return SolveResult(
        solvable: false,
        hitStateLimit: false,
        optimalSteps: -1,
        actions: const [],
        exploredStates: 0,
        elapsedMicros: stopwatch.elapsedMicroseconds,
      );
    }

    final visited = <String>{};
    final startKey = _canonicalKey(
      level: level,
      state: startState,
      zoneId: startZone.canonicalId,
      preserveItemIds: options.preserveItemIdsInStateKey,
    );
    visited.add(startKey);

    final queue = Queue<_SearchNode>()
      ..add(_SearchNode(
        state: startState,
        equilibrium: startEq,
        zone: startZone,
        depth: 0,
        parent: null,
        viaAction: null,
      ));

    var explored = 0;

    while (queue.isNotEmpty) {
      if (explored >= options.maxExploredStates) {
        stopwatch.stop();
        return SolveResult(
          solvable: false,
          hitStateLimit: true,
          optimalSteps: -1,
          actions: const [],
          exploredStates: explored,
          elapsedMicros: stopwatch.elapsedMicroseconds,
        );
      }

      final node = queue.removeFirst();
      explored++;

      if (options.maxMacroSteps != null &&
          node.depth + 1 > options.maxMacroSteps!) {
        continue;
      }

      final transitions = _generateTransitions(
        level: level,
        node: node,
        totalRelays: totalRelays,
        staticSightlineProfiles: staticSightlineProfiles,
        options: options,
      );

      for (final tr in transitions) {
        if (options.transitionFilter != null &&
            !options.transitionFilter!(
              node.state,
              node.equilibrium,
              tr.action,
              tr.nextState,
              tr.nextEq,
            )) {
          continue;
        }

        // Check immediate win on REACH_EXIT from newly reached zone.
        if (tr.nextZone.containsIndex(exitIdx)) {
          final exitAction = ReachExitMacroAction(exitPos: level.exitPos);
          final winState = tr.nextState.copyWith(playerPos: level.exitPos);
          final winAllowed = options.transitionFilter == null ||
              options.transitionFilter!(
                tr.nextState,
                tr.nextEq,
                exitAction,
                winState,
                tr.nextEq,
              );
          if (winAllowed &&
              (options.maxMacroSteps == null ||
                  node.depth + 2 <= options.maxMacroSteps!)) {
            final trace = _reconstructActions(node, tr.action, exitAction);
            stopwatch.stop();
            return SolveResult(
              solvable: true,
              hitStateLimit: false,
              optimalSteps: trace.length,
              actions: trace,
              exploredStates: explored,
              elapsedMicros: stopwatch.elapsedMicroseconds,
            );
          }
        }

        final nextKey = _canonicalKey(
          level: level,
          state: tr.nextState,
          zoneId: tr.nextZone.canonicalId,
          preserveItemIds: options.preserveItemIdsInStateKey,
        );
        if (visited.add(nextKey)) {
          queue.add(_SearchNode(
            state: tr.nextState,
            equilibrium: tr.nextEq,
            zone: tr.nextZone,
            depth: node.depth + 1,
            parent: node,
            viaAction: tr.action,
          ));
        }
      }
    }

    stopwatch.stop();
    return SolveResult(
      solvable: false,
      hitStateLimit: false,
      optimalSteps: -1,
      actions: const [],
      exploredStates: explored,
      elapsedMicros: stopwatch.elapsedMicroseconds,
    );
  }

  /// Reconstructs a concrete square-by-square sequence of [MicroStep]s
  /// (walking 1 cardinal square at a time + `PICK_UP` / `PLACE`) from a macro
  /// solution trace, validating every single step against [GameRules].
  static List<MicroStep> reconstructMicroSteps(
    LevelDefinition level,
    List<MacroAction> actions, {
    BoardState? initialState,
  }) {
    final steps = <MicroStep>[];
    var state = initialState ?? BoardState.initial(level);

    void appendWalkTo(GridPos goal) {
      if (state.playerPos == goal) return;
      final eq = BoardEvaluator.evaluate(level, state);
      final path = Reachability.findShortestPath(
        level: level,
        equilibrium: eq,
        occupiedCells: _occupiedSet(level, state),
        holdingItem: state.isHoldingItem,
        start: state.playerPos,
        goal: goal,
      );
      if (path == null) {
        throw StateError('No cardinal path from ${state.playerPos} to $goal');
      }
      for (var i = 1; i < path.length; i++) {
        final prev = path[i - 1];
        final next = path[i];
        final dir = _directionBetween(prev, next);
        final res = GameRules.stepCardinal(level, state, dir);
        if (!res.isOk) {
          throw StateError(
            'Micro-step walk $prev -> $next rejected: ${res.rejectionReason}',
          );
        }
        steps.add(WalkMicroStep(dir, next));
        state = res.state!;
      }
    }

    for (final action in actions) {
      switch (action) {
        case PickUpMacroAction():
          appendWalkTo(action.standPos);
          final res = GameRules.pickUp(level, state, action.itemPos);
          if (!res.isOk) {
            throw StateError(
              'Micro-step pickUp at ${action.itemPos} rejected: ${res.rejectionReason}',
            );
          }
          steps.add(PickUpMicroStep(action.itemPos));
          state = res.state!;

        case PlaceMacroAction():
          appendWalkTo(action.standPos);
          final res = GameRules.place(
            level,
            state,
            action.targetPos,
            overrideLinks: action.links,
            overrideJamTarget: action.jamTargetId,
            useOverrideJamTarget: true,
          );
          if (!res.isOk) {
            throw StateError(
              'Micro-step place at ${action.targetPos} rejected: ${res.rejectionReason}',
            );
          }
          steps.add(PlaceMicroStep(
            targetPos: action.targetPos,
            links: action.links,
            jamTargetId: action.jamTargetId,
          ));
          state = res.state!;

        case ReachExitMacroAction():
          appendWalkTo(action.exitPos);
      }
    }

    return steps;
  }

  static List<_MacroTransition> _generateTransitions({
    required LevelDefinition level,
    required _SearchNode node,
    required int totalRelays,
    required Map<int, String>? staticSightlineProfiles,
    required SolverOptions options,
  }) {
    if (!node.state.isHoldingItem) {
      return _generatePickUpTransitions(level, node);
    }
    return _generatePlaceTransitions(
      level: level,
      node: node,
      totalRelays: totalRelays,
      staticSightlineProfiles: staticSightlineProfiles,
      options: options,
    );
  }

  static List<_MacroTransition> _generatePickUpTransitions(
    LevelDefinition level,
    _SearchNode node,
  ) {
    final state = node.state;
    final zone = node.zone;
    final out = <_MacroTransition>[];

    for (final item in state.placedItems) {
      final adjStands = _adjacentCellsInZone(level, item.pos, zone);
      if (adjStands.isEmpty) continue;

      // Remove item and strip inbound links from other relays (symmetric cleanup).
      final remaining = <PlacedItem>[];
      for (final other in state.placedItems) {
        if (other.id == item.id) continue;
        if (other.linkedTargetIds.contains(item.id)) {
          final cleaned = Set<String>.of(other.linkedTargetIds)
            ..remove(item.id);
          remaining.add(other.copyWith(linkedTargetIds: cleaned));
        } else {
          remaining.add(other);
        }
      }

      final held = HeldItem(id: item.id, kind: item.kind);
      final probeState = BoardState(
        playerPos: adjStands.first,
        heldItem: held,
        placedItems: remaining,
      );
      final postEq = BoardEvaluator.evaluate(level, probeState);
      final postOccupied = _occupiedSet(level, probeState);

      final seenPostZones = <int>{};
      for (final standPos in adjStands) {
        // Gate self-trap check.
        final standIdx = level.indexOf(standPos);
        if (level.tileAtIndex(standIdx) == TileKind.gate &&
            !postEq.isGateOpen(level.gateAtIndex(standIdx)!.id)) {
          continue;
        }
        final postZone = Reachability.computeZone(
          level: level,
          equilibrium: postEq,
          occupiedCells: postOccupied,
          holdingItem: true,
          startPos: standPos,
        );
        if (!seenPostZones.add(postZone.canonicalId)) continue;

        final nextState = probeState.copyWith(playerPos: standPos);
        out.add(_MacroTransition(
          action: PickUpMacroAction(
            itemId: item.id,
            itemKind: item.kind,
            itemPos: item.pos,
            standPos: standPos,
          ),
          nextState: nextState,
          nextEq: postEq,
          nextZone: postZone,
        ));
      }
    }

    return out;
  }

  static List<_MacroTransition> _generatePlaceTransitions({
    required LevelDefinition level,
    required _SearchNode node,
    required int totalRelays,
    required Map<int, String>? staticSightlineProfiles,
    required SolverOptions options,
  }) {
    final state = node.state;
    final held = state.heldItem!;
    final zone = node.zone;
    final occupied = _occupiedSet(level, state);

    // Collect all candidate unoccupied Floor/PressurePlate tiles cardinally adjacent to zone.
    final candidateIndices = <int>{};
    for (final zIdx in zone.cellIndices) {
      final zx = zIdx % level.width;
      final zy = zIdx ~/ level.width;
      for (final (nx, ny) in [
        (zx, zy - 1),
        (zx, zy + 1),
        (zx + 1, zy),
        (zx - 1, zy),
      ]) {
        if (nx < 0 || nx >= level.width || ny < 0 || ny >= level.height) {
          continue;
        }
        final nIdx = ny * level.width + nx;
        if (occupied.contains(nIdx)) continue;
        if (!level.tileAtIndex(nIdx).allowsItemPlacement) continue;
        candidateIndices.add(nIdx);
      }
    }

    final sortedCandidates = candidateIndices.toList()..sort();
    final prune = options.usePlacementEquivalencePruning;

    // Precompute choke cells only when pruning is active.
    final chokeCache = <int, bool>{};
    bool isChoke(int idx) => chokeCache.putIfAbsent(
          idx,
          () => Reachability.isZoneChokeCell(
            level: level,
            zone: zone,
            cellIdx: idx,
          ),
        );

    final out = <_MacroTransition>[];
    final seenParkedForZone = <String>{};
    final seenJammerClass = <String>{};
    final seenRelayClass = <String>{};

    // For Crate pruning: collect active laser/jammer segments & static emitter beams.
    final crateInterestingRays = prune && held.kind == ToolKind.crate
        ? _collectCrateInterestingRays(level, state, node.equilibrium)
        : const <(Vec2, Vec2)>[];

    // Pre-collect valid Jammer targets on current board.
    final jamTargets = held.kind == ToolKind.jammer
        ? _allValidJamTargets(level, state.placedItems)
        : const <String>[];

    // Pre-collect optical nodes currently on board for Connectors / ColorConverters.
    final opticalNodeIds = held.kind.isOpticalRelay
        ? _allOpticalNodeIds(level, state.placedItems)
        : const <String>[];

    void emitPlacement({
      required int targetIdx,
      required GridPos targetPos,
      required List<GridPos> adjStands,
      required Set<String> links,
      required String? jamTargetId,
      required BoardEquilibrium postEq,
      required BoardState probeState,
      required Set<int> postOccupied,
    }) {
      final seenPostZones = <int>{};
      for (final standPos in adjStands) {
        final standIdx = level.indexOf(standPos);
        if (level.tileAtIndex(standIdx) == TileKind.gate &&
            !postEq.isGateOpen(level.gateAtIndex(standIdx)!.id)) {
          continue;
        }
        final postZone = Reachability.computeZone(
          level: level,
          equilibrium: postEq,
          occupiedCells: postOccupied,
          holdingItem: false,
          startPos: standPos,
        );
        if (!seenPostZones.add(postZone.canonicalId)) continue;

        out.add(_MacroTransition(
          action: PlaceMacroAction(
            itemId: held.id,
            itemKind: held.kind,
            targetPos: targetPos,
            standPos: standPos,
            links: links,
            jamTargetId: jamTargetId,
          ),
          nextState: probeState.copyWith(playerPos: standPos),
          nextEq: postEq,
          nextZone: postZone,
        ));
      }
    }

    for (final targetIdx in sortedCandidates) {
      final targetPos = level.posOf(targetIdx);
      final adjStands = _adjacentCellsInZone(level, targetPos, zone);
      if (adjStands.isEmpty) continue;

      final isPlate = level.tileAtIndex(targetIdx) == TileKind.pressurePlate;
      final choke = prune ? isChoke(targetIdx) : true;

      switch (held.kind) {
        case ToolKind.crate:
          final hitsAnyRay = !prune ||
              isPlate ||
              choke ||
              _crateIntersectsAnyRay(targetPos.center, crateInterestingRays);
          if (!hitsAnyRay) {
            // Collapse all boring non-plate, non-ray, non-choke parked drops into 1 tile.
            if (!seenParkedForZone.add('crate_park')) continue;
          }
          final placed = PlacedItem(
            id: held.id,
            kind: ToolKind.crate,
            pos: targetPos,
          );
          final probeState = BoardState(
            playerPos: adjStands.first,
            heldItem: null,
            placedItems: [...state.placedItems, placed],
          );
          final postEq = BoardEvaluator.evaluate(level, probeState);
          emitPlacement(
            targetIdx: targetIdx,
            targetPos: targetPos,
            adjStands: adjStands,
            links: const {},
            jamTargetId: null,
            postEq: postEq,
            probeState: probeState,
            postOccupied: {...occupied, targetIdx},
          );

        case ToolKind.jammer:
          // 1) Parked (untargeted) Jammer.
          final canEmitParked =
              !prune || isPlate || choke || seenParkedForZone.add('jam_park');
          if (canEmitParked) {
            final placed = PlacedItem(
              id: held.id,
              kind: ToolKind.jammer,
              pos: targetPos,
            );
            final probeState = BoardState(
              playerPos: adjStands.first,
              heldItem: null,
              placedItems: [...state.placedItems, placed],
            );
            final postEq = BoardEvaluator.evaluate(level, probeState);
            emitPlacement(
              targetIdx: targetIdx,
              targetPos: targetPos,
              adjStands: adjStands,
              links: const {},
              jamTargetId: null,
              postEq: postEq,
              probeState: probeState,
              postOccupied: {...occupied, targetIdx},
            );
          }

          // 2) Targeted Jammer (`targetId in jamTargets`).
          for (final targetId in jamTargets) {
            final placed = PlacedItem(
              id: held.id,
              kind: ToolKind.jammer,
              pos: targetPos,
              jamTargetId: targetId,
            );
            final probeState = BoardState(
              playerPos: adjStands.first,
              heldItem: null,
              placedItems: [...state.placedItems, placed],
            );
            final postEq = BoardEvaluator.evaluate(level, probeState);
            final currentlyJams = postEq.activeJammerRays.containsKey(held.id);

            if (prune && !isPlate && !choke) {
              // Check whether targetId is even statically reachable ignoring Gates/Crates.
              final staticReachable = _jammerStaticReachable(
                level: level,
                jammerPos: targetPos,
                targetId: targetId,
                placedItems: state.placedItems,
              );
              if (!currentlyJams && !staticReachable) continue;
              final eqSig = _equilibriumSig(level, postEq);
              final key = '$targetId|$currentlyJams|$staticReachable|$eqSig';
              if (!seenJammerClass.add(key)) continue;
            }

            emitPlacement(
              targetIdx: targetIdx,
              targetPos: targetPos,
              adjStands: adjStands,
              links: const {},
              jamTargetId: targetId,
              postEq: postEq,
              probeState: probeState,
              postOccupied: {...occupied, targetIdx},
            );
          }

        case ToolKind.connector:
        case ToolKind.colorConverter:
          // Determine architecturally visible optical nodes from targetPos.
          final visibleNodes = <String>[];
          for (final nodeId in opticalNodeIds) {
            final otherPos = _opticalNodePos(level, state.placedItems, nodeId)!;
            if (Geometry.hasStaticArchitecturalSightline(
              level: level,
              posA: targetPos,
              posB: otherPos,
              excludeIdA: held.id,
              excludeIdB: nodeId,
            )) {
              visibleNodes.add(nodeId);
            }
          }

          final pylonBlocksActiveBeam = _pylonIntersectsActiveBeams(
            targetPos.center,
            node.equilibrium.laserSegments,
          );

          // Enumerate link subsets of visibleNodes (including empty set = parked/plate weight).
          final subsetCount = 1 << visibleNodes.length;
          final seenPerTileEq = <String>{};

          for (var mask = 0; mask < subsetCount; mask++) {
            final links = <String>{};
            for (var bit = 0; bit < visibleNodes.length; bit++) {
              if ((mask & (1 << bit)) != 0) {
                links.add(visibleNodes[bit]);
              }
            }

            // Pruning: when only 1 relay exists in the entire level, an active link
            // subset without any Emitter cannot produce any laser output.
            if (prune && totalRelays == 1 && links.isNotEmpty) {
              final hasEmitter =
                  links.any((id) => level.emitterById(id) != null);
              if (!hasEmitter) continue;
            }

            if (links.isEmpty &&
                prune &&
                !isPlate &&
                !choke &&
                !pylonBlocksActiveBeam) {
              if (!seenParkedForZone.add('relay_park_${held.kind.name}')) {
                continue;
              }
            }

            final placed = PlacedItem(
              id: held.id,
              kind: held.kind,
              pos: targetPos,
              linkedTargetIds: links,
            );
            final probeState = BoardState(
              playerPos: adjStands.first,
              heldItem: null,
              placedItems: [...state.placedItems, placed],
            );
            final postEq = BoardEvaluator.evaluate(level, probeState);
            final eqSig = _equilibriumSig(level, postEq);

            if (prune) {
              // Within this tile, if single-relay level, deduplicate subsets yielding
              // identical settled equilibrium (e.g., adding a useless extra target).
              if (totalRelays == 1) {
                if (!seenPerTileEq.add(eqSig)) continue;
              }

              // Across plain non-plate, non-choke floor tiles, group by visibility
              // signature + equilibrium + linked targets.
              if (!isPlate && !choke && !pylonBlocksActiveBeam) {
                final archProfile = staticSightlineProfiles![targetIdx]!;
                final linkKey = (links.toList()..sort()).join(',');
                final classKey = totalRelays == 1
                    ? '${held.kind.name}|$eqSig'
                    : '${held.kind.name}|$archProfile|$linkKey|$eqSig';
                if (!seenRelayClass.add(classKey)) continue;
              }
            }

            emitPlacement(
              targetIdx: targetIdx,
              targetPos: targetPos,
              adjStands: adjStands,
              links: links,
              jamTargetId: null,
              postEq: postEq,
              probeState: probeState,
              postOccupied: {...occupied, targetIdx},
            );
          }
      }
    }

    return out;
  }

  /// Precomputes a static visibility & topological sidedness profile for each
  /// placeable floor tile:
  /// 1. Architectural visibility to every static Emitter, Receiver, Gate, and Window.
  /// 2. Half-plane sidedness (`+`, `-`, `0`) relative to pairs of static optical
  ///    nodes (preserving North-vs-South non-crossing beam routing in multi-relay rooms).
  static Map<int, String> _precomputeFloorSightlineSignatures(
    LevelDefinition level,
  ) {
    final landmarks = <GridPos>[
      for (final e in level.emitters) e.pos,
      for (final r in level.receivers) r.pos,
      for (final g in level.gates) g.pos,
      for (var i = 0; i < level.cellCount; i++)
        if (level.tileAtIndex(i) == TileKind.window) level.posOf(i),
    ];

    // Half-plane separator lines: only Emitter->Receiver pairs (the primary
    // beam-crossing corridors in open rooms) to avoid exponential quadrant splitting.
    final separatorLines = <(Vec2, Vec2)>[
      for (final e in level.emitters)
        for (final r in level.receivers)
          if (e.color == r.color) (e.pos.center, r.pos.center),
    ];

    final profiles = <int, String>{};
    for (var i = 0; i < level.cellCount; i++) {
      if (!level.tileAtIndex(i).allowsItemPlacement) continue;
      final pos = level.posOf(i);
      final center = pos.center;
      final buf = StringBuffer();
      for (final lm in landmarks) {
        final clear = Geometry.hasStaticArchitecturalSightline(
          level: level,
          posA: pos,
          posB: lm,
        );
        buf.write(clear ? '1' : '0');
      }
      buf.write(':');
      for (final (a, b) in separatorLines) {
        final cross = (b - a).cross(center - a);
        if (cross.abs() < 1e-6) {
          buf.write('0');
        } else {
          buf.write(cross > 0 ? '+' : '-');
        }
      }
      profiles[i] = buf.toString();
    }
    return profiles;
  }

  static List<(Vec2, Vec2)> _collectCrateInterestingRays(
    LevelDefinition level,
    BoardState state,
    BoardEquilibrium eq,
  ) {
    final rays = <(Vec2, Vec2)>[
      for (final seg in eq.laserSegments) (seg.start, seg.end),
      for (final jRay in eq.activeJammerRays.values) (jRay.start, jRay.end),
    ];

    // Also include all configured optical links (even if currently cut) & fixed Emitter beams
    // so a Crate can proactively block an optical path.
    for (final e in level.emitters) {
      for (final targetId in e.fixedTargetIds) {
        final pos = _opticalNodePos(level, state.placedItems, targetId);
        if (pos != null) rays.add((e.pos.center, pos.center));
      }
    }
    for (final item in state.placedItems) {
      if (!item.kind.isOpticalRelay) continue;
      for (final targetId in item.linkedTargetIds) {
        final pos = _opticalNodePos(level, state.placedItems, targetId);
        if (pos != null) rays.add((item.pos.center, pos.center));
      }
    }

    return rays;
  }

  static bool _crateIntersectsAnyRay(Vec2 center, List<(Vec2, Vec2)> rays) {
    for (final (a, b) in rays) {
      if (Geometry.segmentCircleHitT(
            start: a,
            end: b,
            center: center,
            radius: Geometry.crateRadius,
          ) !=
          null) {
        return true;
      }
    }
    return false;
  }

  static bool _pylonIntersectsActiveBeams(
    Vec2 center,
    List<LaserSegment> segments,
  ) {
    for (final seg in segments) {
      if (Geometry.segmentCircleHitT(
            start: seg.start,
            end: seg.end,
            center: center,
            radius: Geometry.pylonRadius,
          ) !=
          null) {
        return true;
      }
    }
    return false;
  }

  static bool _jammerStaticReachable({
    required LevelDefinition level,
    required GridPos jammerPos,
    required String targetId,
    required List<PlacedItem> placedItems,
  }) {
    GridPos? targetPos;
    GateDef? gateTarget;
    final gate = level.gateById(targetId);
    if (gate != null) {
      targetPos = gate.pos;
      gateTarget = gate;
    } else {
      final emitter = level.emitterById(targetId);
      if (emitter != null) {
        targetPos = emitter.pos;
      } else {
        for (final item in placedItems) {
          if (item.id == targetId && item.kind.isOpticalRelay) {
            targetPos = item.pos;
            break;
          }
        }
      }
    }
    if (targetPos == null) return false;

    final allOpenGates = <String, bool>{
      for (final g in level.gates) g.id: true,
    };
    return Geometry.findJammerHitPoint(
          level: level,
          jammerPos: jammerPos,
          targetId: targetId,
          targetPos: targetPos,
          gateTarget: gateTarget,
          gateOpen: allOpenGates,
          placedItems: const [],
        ) !=
        null;
  }

  static String _equilibriumSig(LevelDefinition level, BoardEquilibrium eq) {
    final buf = StringBuffer();
    for (final g in level.gates) {
      buf.write(eq.isGateOpen(g.id) ? '1' : '0');
    }
    buf.write('|');
    for (final r in level.receivers) {
      buf.write(eq.isReceiverActive(r.id) ? '1' : '0');
    }
    buf.write('|');
    final nodeIds = eq.nodeOutputs.keys.toList()..sort();
    for (final id in nodeIds) {
      buf.write('$id:${eq.nodeOutputs[id]};');
    }
    return buf.toString();
  }

  static String _canonicalKey({
    required LevelDefinition level,
    required BoardState state,
    required int zoneId,
    required bool preserveItemIds,
  }) {
    final buf = StringBuffer()
      ..write('Z$zoneId|H:')
      ..write(
        state.heldItem == null
            ? '-'
            : (preserveItemIds
                ? '${state.heldItem!.id}:${state.heldItem!.kind.index}'
                : '${state.heldItem!.kind.index}'),
      )
      ..write('|P:');

    if (preserveItemIds) {
      final sorted = List<PlacedItem>.of(state.placedItems)
        ..sort((a, b) => a.id.compareTo(b.id));
      for (final item in sorted) {
        final idx = level.indexOf(item.pos);
        final links = item.linkedTargetIds.toList()..sort();
        buf.write(
            '${item.id}@$idx:${item.kind.index}[${links.join(',')}|${item.jamTargetId ?? ''}],');
      }
      return buf.toString();
    }

    // Symmetric tool canonicalization: map placed item IDs in links/jamTarget to
    // their placement cell indices and sort placed items by cellIndex.
    final idToCell = <String, int>{
      for (final item in state.placedItems) item.id: level.indexOf(item.pos),
    };
    final sorted = List<PlacedItem>.of(state.placedItems)
      ..sort((a, b) => level.indexOf(a.pos).compareTo(level.indexOf(b.pos)));

    for (final item in sorted) {
      final idx = level.indexOf(item.pos);
      final mappedLinks = <String>[];
      for (final t in item.linkedTargetIds) {
        final otherCell = idToCell[t];
        mappedLinks.add(otherCell != null ? '@$otherCell' : t);
      }
      // Also normalize symmetric links from other items pointing to this item.
      for (final other in sorted) {
        if (other.id != item.id && other.linkedTargetIds.contains(item.id)) {
          final tag = '@${level.indexOf(other.pos)}';
          if (!mappedLinks.contains(tag)) mappedLinks.add(tag);
        }
      }
      mappedLinks.sort();

      String jamStr = '';
      if (item.jamTargetId != null) {
        final otherCell = idToCell[item.jamTargetId!];
        jamStr = otherCell != null ? '@$otherCell' : item.jamTargetId!;
      }

      buf.write('$idx:${item.kind.index}[${mappedLinks.join(',')}|$jamStr],');
    }

    return buf.toString();
  }

  static List<GridPos> _adjacentCellsInZone(
    LevelDefinition level,
    GridPos pos,
    WalkableZone zone,
  ) {
    final result = <GridPos>[];
    for (final n in pos.cardinalNeighbors) {
      if (!level.inBounds(n)) continue;
      if (zone.containsIndex(level.indexOf(n))) {
        result.add(n);
      }
    }
    return result;
  }

  static Set<int> _occupiedSet(LevelDefinition level, BoardState state) => {
        for (final item in state.placedItems) level.indexOf(item.pos),
      };

  static int _countTotalOpticalRelays(BoardState state) {
    var count = 0;
    if (state.heldItem != null && state.heldItem!.kind.isOpticalRelay) {
      count++;
    }
    for (final item in state.placedItems) {
      if (item.kind.isOpticalRelay) count++;
    }
    return count;
  }

  static List<String> _allValidJamTargets(
    LevelDefinition level,
    List<PlacedItem> placedItems,
  ) {
    final targets = <String>[
      for (final g in level.gates) g.id,
      for (final e in level.emitters) e.id,
      for (final item in placedItems)
        if (item.kind.isOpticalRelay) item.id,
    ];
    targets.sort();
    return targets;
  }

  static List<String> _allOpticalNodeIds(
    LevelDefinition level,
    List<PlacedItem> placedItems,
  ) {
    final ids = <String>[
      for (final e in level.emitters) e.id,
      for (final r in level.receivers) r.id,
      for (final item in placedItems)
        if (item.kind.isOpticalRelay) item.id,
    ];
    ids.sort();
    return ids;
  }

  static GridPos? _opticalNodePos(
    LevelDefinition level,
    List<PlacedItem> placedItems,
    String nodeId,
  ) {
    final e = level.emitterById(nodeId);
    if (e != null) return e.pos;
    final r = level.receiverById(nodeId);
    if (r != null) return r.pos;
    for (final item in placedItems) {
      if (item.id == nodeId && item.kind.isOpticalRelay) return item.pos;
    }
    return null;
  }

  static List<MacroAction> _reconstructActions(
    _SearchNode parentNode,
    MacroAction lastAction,
    ReachExitMacroAction exitAction,
  ) {
    final reversed = <MacroAction>[exitAction, lastAction];
    var curr = parentNode;
    while (curr.viaAction != null) {
      reversed.add(curr.viaAction!);
      curr = curr.parent!;
    }
    return reversed.reversed.toList(growable: false);
  }

  static Direction _directionBetween(GridPos a, GridPos b) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    for (final d in Direction.values) {
      if (d.dx == dx && d.dy == dy) return d;
    }
    throw StateError('Non-cardinal step from $a to $b');
  }

  /// Sound static impossibility check: if a `standard` or `dualColor` Gate
  /// cannot possibly open (no Jammer exists AND one of its required Receivers
  /// needs a laser color that cannot be produced by any Emitter/Converter, or
  /// a required Pressure Plate exists with zero carryable items) and those
  /// permanently closed Gates disconnect the player from Exit, BFS can exit
  /// immediately with 0 states explored.
  static bool _isProvablyUnsolvableByStaticGates(
    LevelDefinition level,
    BoardState state,
  ) {
    if (level.gates.isEmpty) return false;
    final hasJammer = state.placedItems.any((i) => i.kind == ToolKind.jammer) ||
        state.heldItem?.kind == ToolKind.jammer;
    if (hasJammer) return false;

    final hasRedEmitter = level.emitters.any((e) => e.color == LaserColor.red);
    final hasBlueEmitter =
        level.emitters.any((e) => e.color == LaserColor.blue);
    final hasConverter =
        state.placedItems.any((i) => i.kind == ToolKind.colorConverter) ||
            state.heldItem?.kind == ToolKind.colorConverter;
    final hasAnyCarryable =
        state.placedItems.isNotEmpty || state.heldItem != null;

    final canProduceRed = hasRedEmitter || (hasBlueEmitter && hasConverter);
    final canProduceBlue = hasBlueEmitter || (hasRedEmitter && hasConverter);

    bool sourceImpossible(String sourceId) {
      final receiver = level.receiverById(sourceId);
      if (receiver != null) {
        return receiver.color == LaserColor.red
            ? !canProduceRed
            : !canProduceBlue;
      }
      final plate = level.plateById(sourceId);
      if (plate != null) {
        return !hasAnyCarryable;
      }
      return false;
    }

    final permanentlyClosedGateIndices = <int>{};
    for (final gate in level.gates) {
      if (gate.kind == GateKind.inverted) continue;
      final impossible = sourceImpossible(gate.primarySourceId) ||
          (gate.secondarySourceId != null &&
              sourceImpossible(gate.secondarySourceId!));
      if (impossible) {
        permanentlyClosedGateIndices.add(level.indexOf(gate.pos));
      }
    }
    if (permanentlyClosedGateIndices.isEmpty) return false;

    // Optimistically flood-fill treating all other gates & item barriers as passable.
    final startIdx = level.indexOf(state.playerPos);
    final exitIdx = level.indexOf(level.exitPos);
    final seen = <int>{startIdx};
    final q = Queue<int>()..add(startIdx);
    while (q.isNotEmpty) {
      final curr = q.removeFirst();
      if (curr == exitIdx) return false;
      final cx = curr % level.width;
      final cy = curr ~/ level.width;
      for (final dir in Direction.values) {
        final nx = cx + dir.dx;
        final ny = cy + dir.dy;
        if (nx < 0 || nx >= level.width || ny < 0 || ny >= level.height) {
          continue;
        }
        final nIdx = ny * level.width + nx;
        if (!seen.add(nIdx)) continue;
        final tile = level.tileAtIndex(nIdx);
        final passable = switch (tile) {
          TileKind.floor ||
          TileKind.pressurePlate ||
          TileKind.itemBarrier ||
          TileKind.exit =>
            true,
          TileKind.gate => !permanentlyClosedGateIndices.contains(nIdx),
          TileKind.wall ||
          TileKind.window ||
          TileKind.emitter ||
          TileKind.receiver =>
            false,
        };
        if (passable) q.add(nIdx);
      }
    }
    return true;
  }
}

final class _SearchNode {
  const _SearchNode({
    required this.state,
    required this.equilibrium,
    required this.zone,
    required this.depth,
    required this.parent,
    required this.viaAction,
  });

  final BoardState state;
  final BoardEquilibrium equilibrium;
  final WalkableZone zone;
  final int depth;
  final _SearchNode? parent;
  final MacroAction? viaAction;
}

final class _MacroTransition {
  const _MacroTransition({
    required this.action,
    required this.nextState,
    required this.nextEq,
    required this.nextZone,
  });

  final MacroAction action;
  final BoardState nextState;
  final BoardEquilibrium nextEq;
  final WalkableZone nextZone;
}
