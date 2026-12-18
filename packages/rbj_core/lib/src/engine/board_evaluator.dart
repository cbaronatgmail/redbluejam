import 'dart:math' as math;

import '../model/board_state.dart';
import '../model/entities.dart';
import '../model/enums.dart';
import '../model/grid_pos.dart';
import '../model/level_definition.dart';
import 'geometry.dart';

/// Stateless deterministic board evaluator matching DESIGN.md Section 4.
///
/// Every placement configuration resolves from a canonical boot state `M_0` to
/// one unique [BoardEquilibrium] independent of move history or entity ordering.
final class BoardEvaluator {
  const BoardEvaluator._();

  static const int maxMicroTicks = 64;
  static const int maxFaultPasses = 8;

  /// Evaluates [state] on [level].
  ///
  /// Set [includePlayerPlatePress] to `true` during live gameplay/UI so standing
  /// on an empty Pressure Plate depresses it for real-time feedback and preview.
  /// Leave `false` (default) for the Macro-Action BFS solver.
  static BoardEquilibrium evaluate(
    LevelDefinition level,
    BoardState state, {
    bool includePlayerPlatePress = false,
  }) {
    final placedItems = state.placedItems;
    final itemsById = <String, PlacedItem>{
      for (final item in placedItems) item.id: item,
    };
    final itemsByCell = <int, PlacedItem>{
      for (final item in placedItems) level.indexOf(item.pos): item,
    };

    // Step 0: Pressure Plates (static across micro-ticks for this evaluation).
    final plateActive = <String, bool>{};
    for (final p in level.pressurePlates) {
      final idx = level.indexOf(p.pos);
      final occupied = itemsByCell.containsKey(idx);
      final playerStanding =
          includePlayerPlatePress && state.playerPos == p.pos;
      plateActive[p.id] = occupied || playerStanding;
    }

    // Collect all laser-capable nodes (Emitters + placed Connectors/Converters)
    // and Receivers for coordinate lookup.
    final nodePositions = <String, GridPos>{};
    final relayIds = <String>[];
    for (final e in level.emitters) {
      nodePositions[e.id] = e.pos;
    }
    for (final r in level.receivers) {
      nodePositions[r.id] = r.pos;
    }
    for (final item in placedItems) {
      if (item.kind.isOpticalRelay) {
        nodePositions[item.id] = item.pos;
        relayIds.add(item.id);
      }
    }
    relayIds.sort();

    final numLaserNodes = level.emitters.length + relayIds.length;

    // Normalize all valid Static Architectural optical links into canonical pairs.
    final opticalLinks = _collectOpticalLinks(
      level: level,
      placedItems: placedItems,
      nodePositions: nodePositions,
    );

    final lockedFaultedGates = <String>{};
    final lockedFaultedReceivers = <String>{};
    final lockedFaultedNodes = <String>{};
    var hadCycleFault = false;

    for (var faultPass = 0; faultPass < maxFaultPasses; faultPass++) {
      final run = _runMicroTicks(
        level: level,
        placedItems: placedItems,
        itemsById: itemsById,
        plateActive: plateActive,
        nodePositions: nodePositions,
        relayIds: relayIds,
        numLaserNodes: numLaserNodes,
        opticalLinks: opticalLinks,
        lockedFaultedGates: lockedFaultedGates,
        lockedFaultedReceivers: lockedFaultedReceivers,
        lockedFaultedNodes: lockedFaultedNodes,
      );

      if (!run.detectedCycle) {
        return BoardEquilibrium(
          plateActive: plateActive,
          jammedIds: run.lastStep.jammedIds,
          activeJammerRays: run.lastStep.jammerRays,
          nodeOutputs: run.lastStep.nodeOut,
          laserSegments: run.lastStep.laserSegments,
          receiverActive: run.lastStep.receiverActive,
          gateOpen: run.lastStep.gateOpen,
          faultedGateIds: lockedFaultedGates,
          faultedReceiverIds: lockedFaultedReceivers,
          faultedNodeIds: lockedFaultedNodes,
          convergedTicks: run.ticks,
          hadCycleFault: hadCycleFault,
        );
      }

      hadCycleFault = true;
      final cycle = run.cycleSnapshots!;
      final prevTotalFaults = lockedFaultedGates.length +
          lockedFaultedReceivers.length +
          lockedFaultedNodes.length;

      for (final g in level.gates) {
        final first = cycle.first.gateOpen[g.id]!;
        if (cycle.any((s) => s.gateOpen[g.id] != first)) {
          lockedFaultedGates.add(g.id);
        }
      }
      for (final r in level.receivers) {
        final first = cycle.first.receiverActive[r.id]!;
        if (cycle.any((s) => s.receiverActive[r.id] != first)) {
          lockedFaultedReceivers.add(r.id);
        }
      }
      for (final relayId in relayIds) {
        final first = cycle.first.nodeOut[relayId]!;
        if (cycle.any((s) => s.nodeOut[relayId] != first)) {
          lockedFaultedNodes.add(relayId);
        }
      }

      final newTotalFaults = lockedFaultedGates.length +
          lockedFaultedReceivers.length +
          lockedFaultedNodes.length;
      if (newTotalFaults == prevTotalFaults) {
        // Fallback safety guard: should never happen, return current state cleanly.
        return BoardEquilibrium(
          plateActive: plateActive,
          jammedIds: run.lastStep.jammedIds,
          activeJammerRays: run.lastStep.jammerRays,
          nodeOutputs: run.lastStep.nodeOut,
          laserSegments: run.lastStep.laserSegments,
          receiverActive: run.lastStep.receiverActive,
          gateOpen: run.lastStep.gateOpen,
          faultedGateIds: lockedFaultedGates,
          faultedReceiverIds: lockedFaultedReceivers,
          faultedNodeIds: lockedFaultedNodes,
          convergedTicks: run.ticks,
          hadCycleFault: true,
        );
      }
    }

    throw StateError('Board evaluation exceeded maximum fault passes');
  }

  static List<_OpticalLink> _collectOpticalLinks({
    required LevelDefinition level,
    required List<PlacedItem> placedItems,
    required Map<String, GridPos> nodePositions,
  }) {
    final seen = <String>{};
    final links = <_OpticalLink>[];

    void tryAdd(String a, String b) {
      if (a == b) return;
      final posA = nodePositions[a];
      final posB = nodePositions[b];
      if (posA == null || posB == null) return;
      final first = a.compareTo(b) < 0 ? a : b;
      final second = a.compareTo(b) < 0 ? b : a;
      final key = '$first|$second';
      if (!seen.add(key)) return;

      if (!Geometry.hasStaticArchitecturalSightline(
        level: level,
        posA: nodePositions[first]!,
        posB: nodePositions[second]!,
        excludeIdA: first,
        excludeIdB: second,
      )) {
        return;
      }

      links.add(_OpticalLink(
        idA: first,
        idB: second,
        posA: nodePositions[first]!,
        posB: nodePositions[second]!,
      ));
    }

    for (final e in level.emitters) {
      for (final targetId in e.fixedTargetIds) {
        tryAdd(e.id, targetId);
      }
    }

    for (final item in placedItems) {
      if (!item.kind.isOpticalRelay) continue;
      for (final targetId in item.linkedTargetIds) {
        tryAdd(item.id, targetId);
      }
    }

    links.sort((a, b) {
      final c1 = a.idA.compareTo(b.idA);
      return c1 != 0 ? c1 : a.idB.compareTo(b.idB);
    });
    return links;
  }

  static _MicroTickRun _runMicroTicks({
    required LevelDefinition level,
    required List<PlacedItem> placedItems,
    required Map<String, PlacedItem> itemsById,
    required Map<String, bool> plateActive,
    required Map<String, GridPos> nodePositions,
    required List<String> relayIds,
    required int numLaserNodes,
    required List<_OpticalLink> opticalLinks,
    required Set<String> lockedFaultedGates,
    required Set<String> lockedFaultedReceivers,
    required Set<String> lockedFaultedNodes,
  }) {
    // Boot state M_0 (Section 4.1).
    var currentNodeOut = <String, NodeLaserOutput>{
      for (final e in level.emitters) e.id: NodeLaserOutput.active(e.color, 0),
      for (final id in relayIds)
        id: lockedFaultedNodes.contains(id)
            ? const NodeLaserOutput.faulted()
            : const NodeLaserOutput.off(),
    };
    var currentReceiverActive = <String, bool>{
      for (final r in level.receivers) r.id: false,
    };
    var currentGateOpen = <String, bool>{};
    for (final g in level.gates) {
      if (lockedFaultedGates.contains(g.id)) {
        currentGateOpen[g.id] = false;
      } else {
        currentGateOpen[g.id] = _evalGateFromSources(
          gate: g,
          plateActive: plateActive,
          receiverActive: currentReceiverActive,
        );
      }
    }

    final history = <_TickSnapshot>[];
    final seenAt = <String, int>{};

    _TickResult? lastStep;

    for (var tick = 0; tick < maxMicroTicks; tick++) {
      final step = _stepOnce(
        level: level,
        placedItems: placedItems,
        itemsById: itemsById,
        plateActive: plateActive,
        nodePositions: nodePositions,
        relayIds: relayIds,
        numLaserNodes: numLaserNodes,
        opticalLinks: opticalLinks,
        prevNodeOut: currentNodeOut,
        prevGateOpen: currentGateOpen,
        lockedFaultedGates: lockedFaultedGates,
        lockedFaultedReceivers: lockedFaultedReceivers,
        lockedFaultedNodes: lockedFaultedNodes,
      );
      lastStep = step;

      final snapshot = _TickSnapshot(
        nodeOut: step.nodeOut,
        receiverActive: step.receiverActive,
        gateOpen: step.gateOpen,
      );
      final sig = snapshot.signature(level, relayIds);

      final prevIndex = seenAt[sig];
      if (prevIndex != null) {
        if (prevIndex == history.length - 1) {
          // Exact fixed point (M_{k+1} == M_k).
          return _MicroTickRun(
            detectedCycle: false,
            ticks: tick + 1,
            lastStep: step,
          );
        }
        // Periodic cycle detected: M_prevIndex .. M_{history.length - 1}.
        return _MicroTickRun(
          detectedCycle: true,
          ticks: tick + 1,
          lastStep: step,
          cycleSnapshots: history.sublist(prevIndex),
        );
      }

      seenAt[sig] = history.length;
      history.add(snapshot);
      currentNodeOut = step.nodeOut;
      currentReceiverActive = step.receiverActive;
      currentGateOpen = step.gateOpen;
    }

    // Safety fallback if maxMicroTicks reached without repeat (treat recent tail as cycle).
    return _MicroTickRun(
      detectedCycle: true,
      ticks: maxMicroTicks,
      lastStep: lastStep!,
      cycleSnapshots:
          history.length >= 2 ? history.sublist(history.length - 2) : history,
    );
  }

  static _TickResult _stepOnce({
    required LevelDefinition level,
    required List<PlacedItem> placedItems,
    required Map<String, PlacedItem> itemsById,
    required Map<String, bool> plateActive,
    required Map<String, GridPos> nodePositions,
    required List<String> relayIds,
    required int numLaserNodes,
    required List<_OpticalLink> opticalLinks,
    required Map<String, NodeLaserOutput> prevNodeOut,
    required Map<String, bool> prevGateOpen,
    required Set<String> lockedFaultedGates,
    required Set<String> lockedFaultedReceivers,
    required Set<String> lockedFaultedNodes,
  }) {
    // Step A — Jammer resolution against prevGateOpen.
    final jammedIds = <String>{};
    final jammerRays = <String, JammerRay>{};

    for (final item in placedItems) {
      if (item.kind != ToolKind.jammer) continue;
      final targetId = item.jamTargetId;
      if (targetId == null) continue;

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
          final targetItem = itemsById[targetId];
          if (targetItem != null && targetItem.kind.isOpticalRelay) {
            targetPos = targetItem.pos;
          }
        }
      }
      if (targetPos == null) continue;

      final hitPoint = Geometry.findJammerHitPoint(
        level: level,
        jammerPos: item.pos,
        targetId: targetId,
        targetPos: targetPos,
        gateTarget: gateTarget,
        gateOpen: prevGateOpen,
        placedItems: placedItems,
      );
      if (hitPoint != null) {
        jammedIds.add(targetId);
        jammerRays[item.id] = JammerRay(
          jammerId: item.id,
          targetId: targetId,
          start: item.pos.center,
          end: hitPoint,
        );
      }
    }

    // Effective emitting output for this tick.
    final emittingOut = <String, NodeLaserOutput>{};
    for (final e in level.emitters) {
      emittingOut[e.id] = jammedIds.contains(e.id)
          ? const NodeLaserOutput.off()
          : NodeLaserOutput.active(e.color, 0);
    }
    for (final id in relayIds) {
      if (jammedIds.contains(id) || lockedFaultedNodes.contains(id)) {
        emittingOut[id] = lockedFaultedNodes.contains(id)
            ? const NodeLaserOutput.faulted()
            : const NodeLaserOutput.off();
      } else {
        emittingOut[id] = prevNodeOut[id] ?? const NodeLaserOutput.off();
      }
    }

    // Step B — Candidate laser ray emission.
    final candidates = <_CandidateRay>[];

    for (final link in opticalLinks) {
      final outA = emittingOut[link.idA];
      final outB = emittingOut[link.idB];
      final activeA = outA != null && outA.isActive;
      final activeB = outB != null && outB.isActive;
      if (!activeA && !activeB) continue;

      final pA = link.posA.center;
      final pB = link.posB.center;

      if (activeA && !activeB) {
        candidates.add(_CandidateRay(
          fromId: link.idA,
          toId: link.idB,
          start: pA,
          end: pB,
          color: outA.color!,
          hop: outA.hop!,
          canDeliver: true,
        ));
      } else if (!activeA && activeB) {
        candidates.add(_CandidateRay(
          fromId: link.idB,
          toId: link.idA,
          start: pB,
          end: pA,
          color: outB.color!,
          hop: outB.hop!,
          canDeliver: true,
        ));
      } else {
        // Both endpoints are active.
        final colorA = outA!.color!;
        final colorB = outB!.color!;
        final hopA = outA.hop!;
        final hopB = outB.hop!;

        if (colorA == colorB) {
          if (hopA < hopB) {
            candidates.add(_CandidateRay(
              fromId: link.idA,
              toId: link.idB,
              start: pA,
              end: pB,
              color: colorA,
              hop: hopA,
              canDeliver: true,
            ));
          } else if (hopB < hopA) {
            candidates.add(_CandidateRay(
              fromId: link.idB,
              toId: link.idA,
              start: pB,
              end: pA,
              color: colorB,
              hop: hopB,
              canDeliver: true,
            ));
          } else {
            // Equal-hop same-color link: emit paired non-colliding rays.
            candidates.add(_CandidateRay(
              fromId: link.idA,
              toId: link.idB,
              start: pA,
              end: pB,
              color: colorA,
              hop: hopA,
              canDeliver: true,
            ));
            candidates.add(_CandidateRay(
              fromId: link.idB,
              toId: link.idA,
              start: pB,
              end: pA,
              color: colorB,
              hop: hopB,
              canDeliver: true,
            ));
          }
        } else {
          // Opposite colors on a direct link.
          if (hopA < hopB) {
            candidates.add(_CandidateRay(
              fromId: link.idA,
              toId: link.idB,
              start: pA,
              end: pB,
              color: colorA,
              hop: hopA,
              canDeliver: true,
            ));
          } else if (hopB < hopA) {
            candidates.add(_CandidateRay(
              fromId: link.idB,
              toId: link.idA,
              start: pB,
              end: pA,
              color: colorB,
              hop: hopB,
              canDeliver: true,
            ));
          } else {
            // Equal-hop head-on clash: stop symmetrically at exact midpoint.
            final mid = pA.lerp(pB, 0.5);
            candidates.add(_CandidateRay(
              fromId: link.idA,
              toId: link.idB,
              start: pA,
              end: mid,
              color: colorA,
              hop: hopA,
              canDeliver: false,
              preCutByHeadOn: true,
            ));
            candidates.add(_CandidateRay(
              fromId: link.idB,
              toId: link.idA,
              start: pB,
              end: mid,
              color: colorB,
              hop: hopB,
              canDeliver: false,
              preCutByHeadOn: true,
            ));
          }
        }
      }
    }

    // Physical obstacle clipping for each candidate ray.
    // Because every link in `opticalLinks` already passed Static Architectural Sightline,
    // no Walls or unrelated static Emitter/Receiver housings intersect these rays;
    // only currently Closed Gates, Crates, and unrelated placed relays can clip them.
    final closedGates = <GateDef>[
      for (final g in level.gates)
        if (!(prevGateOpen[g.id] ?? false)) g,
    ];

    bool isLaserSolidCell(int x, int y) {
      final idx = level.indexOfXY(x, y);
      final tile = level.tileAtIndex(idx);
      if (tile == TileKind.wall) return true;
      if (tile == TileKind.gate) {
        final gate = level.gateAtIndex(idx)!;
        return !(prevGateOpen[gate.id] ?? false);
      }
      return false;
    }

    final fullLen = List<double>.filled(candidates.length, 0.0);
    final currentLen = List<double>.filled(candidates.length, 0.0);
    final cutByCrossing = List<bool>.filled(candidates.length, false);

    for (var i = 0; i < candidates.length; i++) {
      final ray = candidates[i];
      final segLen = ray.start.distanceTo(ray.end);
      fullLen[i] = segLen;
      var bestT = 1.0;

      // Only run grid-line sweep if a Closed Gate lies within the ray's cell bounding box.
      if (closedGates.isNotEmpty) {
        final minX = math.min(ray.start.x, ray.end.x).floor();
        final maxX = math.max(ray.start.x, ray.end.x).floor();
        final minY = math.min(ray.start.y, ray.end.y).floor();
        final maxY = math.max(ray.start.y, ray.end.y).floor();
        var gateInBbox = false;
        for (final g in closedGates) {
          if (g.pos.x >= minX &&
              g.pos.x <= maxX &&
              g.pos.y >= minY &&
              g.pos.y <= maxY) {
            gateInBbox = true;
            break;
          }
        }
        if (gateInBbox) {
          final gridHit = Geometry.segmentSolidGridHitT(
            start: ray.start,
            end: ray.end,
            width: level.width,
            height: level.height,
            isSolid: isLaserSolidCell,
          );
          if (gridHit != null && gridHit < bestT) {
            bestT = gridHit;
          }
        }
      }

      // Crates (`r = 0.38`) and unrelated placed Connector/Converter pylons (`r = 0.18`).
      for (final item in placedItems) {
        if (item.id == ray.fromId || item.id == ray.toId) continue;
        final double radius;
        if (item.kind == ToolKind.crate) {
          radius = Geometry.crateRadius;
        } else if (item.kind.isOpticalRelay) {
          radius = Geometry.pylonRadius;
        } else {
          // Jammers (`r = 0.0`) do not block lasers.
          continue;
        }
        final hit = Geometry.segmentCircleHitT(
          start: ray.start,
          end: ray.end,
          center: item.pos.center,
          radius: radius,
        );
        if (hit != null && hit < bestT) {
          bestT = hit;
        }
      }

      currentLen[i] = bestT * segLen;
      if (ray.preCutByHeadOn && bestT >= 1.0 - 1e-7) {
        cutByCrossing[i] = true;
      }
    }

    // Step C — Universal beam-vs-beam crossing resolution.
    // First compute all geometric pairwise crossings within physical obstacle bounds.
    final events = <_CrossingEvent>[];
    for (var i = 0; i < candidates.length; i++) {
      final r1 = candidates[i];
      if (currentLen[i] <= 1e-9) continue;
      final end1 = r1.start.lerp(r1.end, currentLen[i] / fullLen[i]);

      for (var j = i + 1; j < candidates.length; j++) {
        final r2 = candidates[j];
        if (currentLen[j] <= 1e-9) continue;
        final end2 = r2.start.lerp(r2.end, currentLen[j] / fullLen[j]);

        final cross =
            Geometry.segmentIntersection(r1.start, end1, r2.start, end2);
        if (cross == null) continue;

        final maxDist = math.max(cross.dist1, cross.dist2);
        final minDist = math.min(cross.dist1, cross.dist2);
        events.add(_CrossingEvent(
          i: i,
          j: j,
          distI: cross.dist1,
          distJ: cross.dist2,
          wavefrontT: maxDist,
          minDist: minDist,
        ));
      }
    }

    if (events.isNotEmpty) {
      final physLen = List<double>.of(currentLen);
      var relaxLen = List<double>.of(physLen);
      var converged = false;

      // Exact fixed-point relaxation: guarantees no ray is left cut by an
      // upstream-severed beam (even when the upstream cutter came from farther away).
      final maxRelaxIters = candidates.length + 4;
      for (var iter = 0; iter < maxRelaxIters; iter++) {
        final nextLen = List<double>.of(physLen);
        for (final ev in events) {
          if (relaxLen[ev.j] >= ev.distJ - 1e-9 && ev.distI < nextLen[ev.i]) {
            nextLen[ev.i] = ev.distI;
          }
          if (relaxLen[ev.i] >= ev.distI - 1e-9 && ev.distJ < nextLen[ev.j]) {
            nextLen[ev.j] = ev.distJ;
          }
        }
        var same = true;
        for (var i = 0; i < candidates.length; i++) {
          if ((nextLen[i] - relaxLen[i]).abs() > 1e-7) {
            same = false;
            break;
          }
        }
        relaxLen = nextLen;
        if (same) {
          converged = true;
          break;
        }
      }

      if (converged) {
        for (var i = 0; i < candidates.length; i++) {
          if (relaxLen[i] < physLen[i] - 1e-7) {
            currentLen[i] = relaxLen[i];
            cutByCrossing[i] = true;
          }
        }
      } else {
        // Symmetric cyclic pinwheel fallback: deterministic wavefront batch sweep.
        events.sort((a, b) {
          final ct = a.wavefrontT.compareTo(b.wavefrontT);
          if (ct != 0) return ct;
          return a.minDist.compareTo(b.minDist);
        });

        var eventIdx = 0;
        while (eventIdx < events.length) {
          final batchT = events[eventIdx].wavefrontT;
          var batchEnd = eventIdx + 1;
          while (batchEnd < events.length &&
              (events[batchEnd].wavefrontT - batchT).abs() <= 1e-7) {
            batchEnd++;
          }

          final activeInBatch = <_CrossingEvent>[];
          for (var k = eventIdx; k < batchEnd; k++) {
            final ev = events[k];
            if (currentLen[ev.i] >= ev.distI - 1e-9 &&
                currentLen[ev.j] >= ev.distJ - 1e-9) {
              activeInBatch.add(ev);
            }
          }

          for (final ev in activeInBatch) {
            if (ev.distI < currentLen[ev.i] - 1e-9) {
              currentLen[ev.i] = ev.distI;
              cutByCrossing[ev.i] = true;
            }
            if (ev.distJ < currentLen[ev.j] - 1e-9) {
              currentLen[ev.j] = ev.distJ;
              cutByCrossing[ev.j] = true;
            }
          }

          eventIdx = batchEnd;
        }
      }
    }

    // Build final laser segments & collect delivered signals.
    final laserSegments = <LaserSegment>[];
    final deliveredRedHop = <String, int>{};
    final deliveredBlueHop = <String, int>{};

    for (var i = 0; i < candidates.length; i++) {
      final ray = candidates[i];
      final ratio = fullLen[i] > 1e-12 ? (currentLen[i] / fullLen[i]) : 0.0;
      final clampedRatio = ratio.clamp(0.0, 1.0);
      final actualEnd = ray.start.lerp(ray.end, clampedRatio);
      final reachedTarget =
          ray.canDeliver && currentLen[i] >= fullLen[i] - 1e-6;

      laserSegments.add(LaserSegment(
        fromId: ray.fromId,
        toId: ray.toId,
        start: ray.start,
        end: actualEnd,
        color: ray.color,
        hop: ray.hop,
        reachedTarget: reachedTarget,
        cutByCrossing: cutByCrossing[i],
      ));

      if (reachedTarget) {
        final map =
            ray.color == LaserColor.red ? deliveredRedHop : deliveredBlueHop;
        final existing = map[ray.toId];
        if (existing == null || ray.hop < existing) {
          map[ray.toId] = ray.hop;
        }
      }
    }

    // Step D — Next hop-count & color evaluation.
    final nextNodeOut = <String, NodeLaserOutput>{};
    for (final e in level.emitters) {
      nextNodeOut[e.id] = jammedIds.contains(e.id)
          ? const NodeLaserOutput.off()
          : NodeLaserOutput.active(e.color, 0);
    }

    for (final relayId in relayIds) {
      if (lockedFaultedNodes.contains(relayId)) {
        nextNodeOut[relayId] = const NodeLaserOutput.faulted();
        continue;
      }
      if (jammedIds.contains(relayId)) {
        nextNodeOut[relayId] = const NodeLaserOutput.off();
        continue;
      }

      final rawRed = deliveredRedHop[relayId];
      final rawBlue = deliveredBlueHop[relayId];
      final hRed = (rawRed != null && rawRed < numLaserNodes) ? rawRed : null;
      final hBlue =
          (rawBlue != null && rawBlue < numLaserNodes) ? rawBlue : null;

      if (hRed == null && hBlue == null) {
        nextNodeOut[relayId] = const NodeLaserOutput.off();
      } else if (hRed != null && hBlue != null && hRed == hBlue) {
        nextNodeOut[relayId] = const NodeLaserOutput.neutralized();
      } else {
        final LaserColor winColor;
        final int winHop;
        if (hBlue == null || (hRed != null && hRed < hBlue)) {
          winColor = LaserColor.red;
          winHop = hRed!;
        } else {
          winColor = LaserColor.blue;
          winHop = hBlue;
        }

        final item = itemsById[relayId]!;
        final outColor =
            item.kind == ToolKind.colorConverter ? winColor.opposite : winColor;
        nextNodeOut[relayId] = NodeLaserOutput.active(outColor, winHop + 1);
      }
    }

    final nextReceiverActive = <String, bool>{};
    for (final r in level.receivers) {
      if (lockedFaultedReceivers.contains(r.id)) {
        nextReceiverActive[r.id] = false;
        continue;
      }
      final map =
          r.color == LaserColor.red ? deliveredRedHop : deliveredBlueHop;
      final hop = map[r.id];
      nextReceiverActive[r.id] = hop != null && hop < numLaserNodes;
    }

    // Step E — Direct Gate evaluation.
    final nextGateOpen = <String, bool>{};
    for (final g in level.gates) {
      if (jammedIds.contains(g.id)) {
        nextGateOpen[g.id] = true;
      } else if (lockedFaultedGates.contains(g.id)) {
        nextGateOpen[g.id] = false;
      } else {
        nextGateOpen[g.id] = _evalGateFromSources(
          gate: g,
          plateActive: plateActive,
          receiverActive: nextReceiverActive,
        );
      }
    }

    return _TickResult(
      jammedIds: jammedIds,
      jammerRays: jammerRays,
      nodeOut: nextNodeOut,
      laserSegments: laserSegments,
      receiverActive: nextReceiverActive,
      gateOpen: nextGateOpen,
    );
  }

  static bool _evalGateFromSources({
    required GateDef gate,
    required Map<String, bool> plateActive,
    required Map<String, bool> receiverActive,
  }) {
    bool sourceActive(String id) =>
        (plateActive[id] ?? false) || (receiverActive[id] ?? false);

    return switch (gate.kind) {
      GateKind.standard => sourceActive(gate.primarySourceId),
      GateKind.inverted => !sourceActive(gate.primarySourceId),
      GateKind.dualColor => sourceActive(gate.primarySourceId) &&
          sourceActive(gate.secondarySourceId!),
    };
  }
}

final class _OpticalLink {
  const _OpticalLink({
    required this.idA,
    required this.idB,
    required this.posA,
    required this.posB,
  });

  final String idA;
  final String idB;
  final GridPos posA;
  final GridPos posB;
}

final class _CandidateRay {
  const _CandidateRay({
    required this.fromId,
    required this.toId,
    required this.start,
    required this.end,
    required this.color,
    required this.hop,
    required this.canDeliver,
    this.preCutByHeadOn = false,
  });

  final String fromId;
  final String toId;
  final Vec2 start;
  final Vec2 end;
  final LaserColor color;
  final int hop;
  final bool canDeliver;
  final bool preCutByHeadOn;
}

final class _CrossingEvent {
  const _CrossingEvent({
    required this.i,
    required this.j,
    required this.distI,
    required this.distJ,
    required this.wavefrontT,
    required this.minDist,
  });

  final int i;
  final int j;
  final double distI;
  final double distJ;
  final double wavefrontT;
  final double minDist;
}

final class _TickSnapshot {
  const _TickSnapshot({
    required this.nodeOut,
    required this.receiverActive,
    required this.gateOpen,
  });

  final Map<String, NodeLaserOutput> nodeOut;
  final Map<String, bool> receiverActive;
  final Map<String, bool> gateOpen;

  String signature(LevelDefinition level, List<String> relayIds) {
    final buf = StringBuffer();
    for (final e in level.emitters) {
      buf.write('${nodeOut[e.id]};');
    }
    for (final id in relayIds) {
      buf.write('${nodeOut[id]};');
    }
    buf.write('|');
    for (final r in level.receivers) {
      buf.write(receiverActive[r.id]! ? '1' : '0');
    }
    buf.write('|');
    for (final g in level.gates) {
      buf.write(gateOpen[g.id]! ? '1' : '0');
    }
    return buf.toString();
  }
}

final class _TickResult {
  const _TickResult({
    required this.jammedIds,
    required this.jammerRays,
    required this.nodeOut,
    required this.laserSegments,
    required this.receiverActive,
    required this.gateOpen,
  });

  final Set<String> jammedIds;
  final Map<String, JammerRay> jammerRays;
  final Map<String, NodeLaserOutput> nodeOut;
  final List<LaserSegment> laserSegments;
  final Map<String, bool> receiverActive;
  final Map<String, bool> gateOpen;
}

final class _MicroTickRun {
  const _MicroTickRun({
    required this.detectedCycle,
    required this.ticks,
    required this.lastStep,
    this.cycleSnapshots,
  });

  final bool detectedCycle;
  final int ticks;
  final _TickResult lastStep;
  final List<_TickSnapshot>? cycleSnapshots;
}
