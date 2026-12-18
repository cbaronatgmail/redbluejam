import '../model/board_state.dart';
import '../model/enums.dart';
import '../model/grid_pos.dart';

/// High-level puzzle transitions searched by the Macro-Action BFS solver.
sealed class MacroAction {
  const MacroAction();
}

/// Walk adjacent to [itemPos] (standing on [standPos]) and pick up [itemId].
final class PickUpMacroAction extends MacroAction {
  const PickUpMacroAction({
    required this.itemId,
    required this.itemKind,
    required this.itemPos,
    required this.standPos,
  });

  final String itemId;
  final ToolKind itemKind;
  final GridPos itemPos;
  final GridPos standPos;

  @override
  String toString() =>
      'PICK_UP($itemId:${itemKind.name} at $itemPos from $standPos)';
}

/// Walk adjacent to [targetPos] (standing on [standPos]) and place [itemId] with links/jamTarget.
final class PlaceMacroAction extends MacroAction {
  PlaceMacroAction({
    required this.itemId,
    required this.itemKind,
    required this.targetPos,
    required this.standPos,
    Set<String> links = const {},
    this.jamTargetId,
  }) : links = Set.unmodifiable(links);

  final String itemId;
  final ToolKind itemKind;
  final GridPos targetPos;
  final GridPos standPos;
  final Set<String> links;
  final String? jamTargetId;

  @override
  String toString() =>
      'PLACE($itemId:${itemKind.name} at $targetPos from $standPos, links=$links, jam=$jamTargetId)';
}

/// Walk from the current reachable zone directly onto the Exit tile.
final class ReachExitMacroAction extends MacroAction {
  const ReachExitMacroAction({required this.exitPos});

  final GridPos exitPos;

  @override
  String toString() => 'REACH_EXIT($exitPos)';
}

/// Concrete square-by-square step reconstructed from a macro solution trace.
sealed class MicroStep {
  const MicroStep();
}

final class WalkMicroStep extends MicroStep {
  const WalkMicroStep(this.direction, this.toPos);
  final Direction direction;
  final GridPos toPos;

  @override
  String toString() => 'WALK(${direction.name} -> $toPos)';
}

final class PickUpMicroStep extends MicroStep {
  const PickUpMicroStep(this.targetPos);
  final GridPos targetPos;

  @override
  String toString() => 'PICK_UP($targetPos)';
}

final class PlaceMicroStep extends MicroStep {
  PlaceMicroStep({
    required this.targetPos,
    Set<String> links = const {},
    this.jamTargetId,
  }) : links = Set.unmodifiable(links);

  final GridPos targetPos;
  final Set<String> links;
  final String? jamTargetId;

  @override
  String toString() => 'PLACE($targetPos, links=$links, jam=$jamTargetId)';
}

/// Optional transition predicate hook (used by Phase 3 Two-Pass Necessity Verifier
/// to forbid specific maneuvers or entity uses during Pass 2 counterfactual BFS).
typedef TransitionFilter = bool Function(
  BoardState beforeState,
  BoardEquilibrium beforeEquilibrium,
  MacroAction action,
  BoardState afterState,
  BoardEquilibrium afterEquilibrium,
);

/// Configuration options for [MacroSolver.solve].
final class SolverOptions {
  const SolverOptions({
    this.usePlacementEquivalencePruning = true,
    this.preserveItemIdsInStateKey = false,
    this.maxExploredStates = 250000,
    this.maxMacroSteps,
    this.transitionFilter,
  });

  /// Collapses functionally identical floor placements within each walkable zone.
  final bool usePlacementEquivalencePruning;

  /// When `true`, keeps distinct item IDs in the BFS visited key (useful when a
  /// counterfactual filter tracks a specific item ID rather than tool kind).
  final bool preserveItemIdsInStateKey;

  /// Hard upper bound on popped BFS states to prevent runaway searches.
  final int maxExploredStates;

  /// Optional depth cap on macro actions (`PICK_UP` + `PLACE` + `REACH_EXIT`).
  final int? maxMacroSteps;

  /// Optional filter returning `false` to forbid a specific transition.
  final TransitionFilter? transitionFilter;
}

/// Result returned by [MacroSolver.solve].
final class SolveResult {
  SolveResult({
    required this.solvable,
    required this.hitStateLimit,
    required this.optimalSteps,
    required List<MacroAction> actions,
    required this.exploredStates,
    required this.elapsedMicros,
  }) : actions = List.unmodifiable(actions);

  final bool solvable;
  final bool hitStateLimit;

  /// Number of macro actions (`PICK_UP` + `PLACE` + `REACH_EXIT`), or `-1` if unsolvable.
  final int optimalSteps;
  final List<MacroAction> actions;
  final int exploredStates;
  final int elapsedMicros;
}
