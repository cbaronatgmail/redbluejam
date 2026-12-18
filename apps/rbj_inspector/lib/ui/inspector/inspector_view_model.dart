import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen_core.dart';

import '../../data/vertical_slice_repository.dart';

/// Active tile editing brush when Live Edit Mode is toggled on.
enum EditorBrush {
  play,
  floor,
  wall,
  window,
  itemBarrier,
  movePlayer,
}

/// Snapshot stored on the infinite Undo stack.
final class _HistoryFrame {
  const _HistoryFrame({
    required this.state,
    required this.macroSteps,
    required this.microSteps,
  });

  final BoardState state;
  final int macroSteps;
  final int microSteps;
}

/// ViewModel managing playtest state, infinite Undo, live dotted hover previews,
/// Two-Pass Necessity Verification, live editing, clutter pruning, and triage.
class InspectorViewModel extends ChangeNotifier {
  InspectorViewModel({required VerticalSliceRepository repository})
      : _repository = repository;

  final VerticalSliceRepository _repository;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _statusToast;
  String? get statusToast => _statusToast;

  final List<InspectorLevelEntry> _entries = [];
  List<InspectorLevelEntry> get entries => List.unmodifiable(_entries);

  int _selectedIndex = 0;
  int get selectedIndex => _selectedIndex;

  InspectorLevelEntry? get currentEntry =>
      _entries.isEmpty ? null : _entries[_selectedIndex];

  late BoardState _boardState;
  BoardState get boardState => _boardState;

  late BoardEquilibrium _equilibrium;
  BoardEquilibrium get equilibrium => _equilibrium;

  VerificationReport? _verificationReport;
  VerificationReport? get verificationReport => _verificationReport;

  final List<_HistoryFrame> _undoStack = [];
  bool get canUndo => _undoStack.isNotEmpty;

  int _macroSteps = 0;
  int get macroSteps => _macroSteps;

  int _microSteps = 0;
  int get microSteps => _microSteps;

  bool get isSolved =>
      currentEntry != null &&
      GameRules.isSolved(currentEntry!.level, _boardState);

  EditorBrush _brush = EditorBrush.play;
  EditorBrush get brush => _brush;
  bool get isEditing => _brush != EditorBrush.play;

  GridPos? _hoverTile;
  GridPos? get hoverTile => _hoverTile;

  BoardEquilibrium? _previewEquilibrium;
  BoardEquilibrium? get previewEquilibrium => _previewEquilibrium;

  bool _isGenerating = false;
  bool get isGenerating => _isGenerating;

  bool _isVerifying = false;
  bool get isVerifying => _isVerifying;

  bool get isTwoPassPending {
    final entry = currentEntry;
    if (entry == null) return false;
    return entry.isEdited && entry.cachedReport == null;
  }

  bool get hasNextLevel =>
      _entries.isNotEmpty && _selectedIndex < _entries.length - 1;

  // Step-by-step walk animation timer for tap-to-walk cardinal movement.
  Timer? _walkTimer;
  Direction _facing = Direction.east;
  int _solverStepCursor = 0;
  List<MicroStep>? _cachedOptimalMicroSteps;
  int _genCounter = 0;

  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final loaded = await _repository.loadVerticalSlice();
      _entries
        ..clear()
        ..addAll(loaded);
      if (_entries.isNotEmpty) {
        selectLevel(0);
      }
    } catch (e) {
      _errorMessage = 'Failed to load vertical slice: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void selectLevel(int index) {
    if (index < 0 || index >= _entries.length) return;
    _cancelWalk();
    _selectedIndex = index;
    _brush = EditorBrush.play;
    _resetBoardForCurrentLevel(refreshSolver: true);
    _statusToast = null;
    notifyListeners();
  }

  void nextLevel() {
    if (!hasNextLevel) return;
    selectLevel(_selectedIndex + 1);
  }

  void setBrush(EditorBrush newBrush) {
    _cancelWalk();
    _brush = newBrush;
    _hoverTile = null;
    _previewEquilibrium = null;
    notifyListeners();
  }

  void resetLevel() {
    _cancelWalk();
    _resetBoardForCurrentLevel(refreshSolver: false);
    _statusToast = 'Level reset';
    notifyListeners();
  }

  void undo() {
    _cancelWalk();
    if (_undoStack.isEmpty || currentEntry == null) return;
    final prev = _undoStack.removeLast();
    _boardState = prev.state;
    _macroSteps = prev.macroSteps;
    _microSteps = prev.microSteps;
    _equilibrium = BoardEvaluator.evaluate(
      currentEntry!.level,
      _boardState,
      includePlayerPlatePress: true,
    );
    _solverStepCursor = 0;
    _recomputeHoverPreview();
    notifyListeners();
  }

  void clearHeldLinks() {
    if (!_boardState.isHoldingItem) return;
    _boardState = GameRules.clearHeldLinks(_boardState);
    _recomputeHoverPreview();
    _statusToast = 'Cleared held tool links';
    notifyListeners();
  }

  void setHoverTile(GridPos? pos) {
    if (_hoverTile == pos) return;
    _hoverTile = pos;
    _recomputeHoverPreview();
    notifyListeners();
  }

  /// Moves the player strictly 1 grid square in cardinal direction [dir].
  void moveDirection(Direction dir) {
    if (currentEntry == null || isEditing) return;
    _cancelWalk();
    _facing = dir;
    final level = currentEntry!.level;
    final outcome = GameRules.stepCardinal(level, _boardState, dir);
    if (!outcome.isOk) {
      _statusToast = outcome.rejectionReason;
      notifyListeners();
      return;
    }
    _pushUndo();
    _boardState = outcome.state!;
    _equilibrium = outcome.equilibrium!;
    _microSteps++;
    if (GameRules.isSolved(level, _boardState)) {
      _macroSteps++;
      _statusToast = 'Solved in $_macroSteps macro steps!';
    } else {
      _statusToast = null;
    }
    _recomputeHoverPreview();
    notifyListeners();
  }

  /// Keyboard interact (`E` / `Enter`): picks up an adjacent item when
  /// empty-handed, or places the held item onto the hovered / faced / first
  /// adjacent valid Floor or Pressure Plate.
  void interactAdjacent() {
    if (currentEntry == null || isEditing) return;
    _cancelWalk();
    final level = currentEntry!.level;
    final pos = _boardState.playerPos;

    if (!_boardState.isHoldingItem) {
      final preferred = pos.step(_facing);
      if (level.inBounds(preferred) && _boardState.itemAt(preferred) != null) {
        _commitPickUp(preferred);
        return;
      }
      for (final n in pos.cardinalNeighbors) {
        if (level.inBounds(n) && _boardState.itemAt(n) != null) {
          _commitPickUp(n);
          return;
        }
      }
      _statusToast =
          'No item adjacent to pick up — click an item or walk next to one';
      notifyListeners();
      return;
    }

    // Holding an item: try hovered adjacent tile, then faced tile, then any valid neighbor.
    final candidates = <GridPos>[
      if (_hoverTile != null && pos.isCardinallyAdjacentTo(_hoverTile!))
        _hoverTile!,
      pos.step(_facing),
      ...pos.cardinalNeighbors,
    ];
    for (final c in candidates) {
      if (!level.inBounds(c)) continue;
      if (level.tileAt(c).allowsItemPlacement &&
          _boardState.itemAt(c) == null) {
        _commitPlace(c);
        return;
      }
    }
    _statusToast = 'No empty adjacent Floor or Pressure Plate to place item';
    notifyListeners();
  }

  /// Handles clicking/tapping a grid tile in Play Mode or Live Edit Mode.
  void tapTile(GridPos pos) {
    if (currentEntry == null) return;
    if (isEditing) {
      _applyEditBrush(pos);
      return;
    }

    _cancelWalk();
    final level = currentEntry!.level;
    if (!level.inBounds(pos)) return;

    final tappedItem = _boardState.itemAt(pos);

    if (_boardState.isHoldingItem) {
      final held = _boardState.heldItem!;

      // 1) If tapping a valid optical/jam target while holding a relay or jammer,
      //    toggle the link/target directly (without walking).
      final targetId = _targetEntityIdAt(level, _boardState, pos, held.kind);
      if (targetId != null) {
        _boardState = GameRules.toggleHeldTarget(level, _boardState, targetId);
        _recomputeHoverPreview();
        _statusToast = 'Toggled target $targetId';
        notifyListeners();
        return;
      }

      // 2) If tapping an unoccupied Floor or PressurePlate -> walk adjacent & PLACE!
      if (tappedItem == null && level.tileAt(pos).allowsItemPlacement) {
        if (_boardState.playerPos.isCardinallyAdjacentTo(pos)) {
          _commitPlace(pos);
          return;
        }
        final walkPath = _findShortestPathToAdjacent(level, pos);
        if (walkPath != null) {
          _walkPathThen(walkPath, () => _commitPlace(pos));
          return;
        }
        _statusToast = 'Cannot reach adjacent tile to place at $pos';
        notifyListeners();
        return;
      }

      // 3) Otherwise if walkable (e.g. Exit, Open Gate), walk there square-by-square.
      _walkToTile(pos);
      return;
    }

    // Empty-handed:
    // 1) Tapping a placed item -> walk adjacent & PICK_UP!
    if (tappedItem != null) {
      if (_boardState.playerPos.isCardinallyAdjacentTo(pos)) {
        _commitPickUp(pos);
        return;
      }
      final walkPath = _findShortestPathToAdjacent(level, pos);
      if (walkPath != null) {
        _walkPathThen(walkPath, () => _commitPickUp(pos));
        return;
      }
      _statusToast = 'Cannot reach ${tappedItem.id} at $pos';
      notifyListeners();
      return;
    }

    // 2) Tapping a walkable floor / plate / gate / exit -> walk square-by-square!
    _walkToTile(pos);
  }

  /// Executes the next step of the solver's optimal solution trace (resets first if diverged).
  void stepOptimalSolution() {
    final report = _verificationReport;
    if (currentEntry == null || report == null || !report.solvable) {
      _statusToast = 'Level is not solvable';
      notifyListeners();
      return;
    }
    _cancelWalk();

    if (_cachedOptimalMicroSteps == null) {
      _cachedOptimalMicroSteps = MacroSolver.reconstructMicroSteps(
        currentEntry!.level,
        report.pass1Result.actions,
      );
      _solverStepCursor = 0;
    }

    // If user moved manually off the optimal trace, cleanly reset before stepping.
    if (_solverStepCursor == 0 && _microSteps > 0) {
      _resetBoardForCurrentLevel(refreshSolver: false);
    }

    final steps = _cachedOptimalMicroSteps!;
    if (_solverStepCursor >= steps.length) {
      _statusToast = 'Optimal solution complete!';
      notifyListeners();
      return;
    }

    // Advance one full macro chunk (walk steps until next PickUp/Place/Exit).
    while (_solverStepCursor < steps.length) {
      final step = steps[_solverStepCursor++];
      switch (step) {
        case WalkMicroStep():
          final res = GameRules.stepCardinal(
            currentEntry!.level,
            _boardState,
            step.direction,
          );
          if (res.isOk) {
            _pushUndo();
            _boardState = res.state!;
            _equilibrium = res.equilibrium!;
            _microSteps++;
            if (GameRules.isSolved(currentEntry!.level, _boardState)) {
              _macroSteps++;
              _statusToast =
                  'Optimal solution complete (L*=${report.optimalSteps})!';
              notifyListeners();
              return;
            }
          }
        case PickUpMicroStep():
          _commitPickUp(step.targetPos);
          return;
        case PlaceMicroStep():
          _commitPlace(
            step.targetPos,
            overrideLinks: step.links,
            overrideJamTarget: step.jamTargetId,
            useOverrideJam: true,
          );
          return;
      }
    }
    notifyListeners();
  }

  /// Runs full Pass 1 + Pass 2 counterfactual verification on demand (yields a
  /// frame first so the UI spinner renders smoothly on Web).
  Future<void> runFullVerification() async {
    final entry = currentEntry;
    if (entry == null || _isVerifying) return;
    _cancelWalk();
    _isVerifying = true;
    _statusToast = 'Running Two-Pass Necessity Verification...';
    notifyListeners();

    await Future<void>.delayed(const Duration(milliseconds: 20));
    try {
      final report = NecessityVerifier.verify(
        entry.level,
        entry.spec,
        maxStatesPerPass: 60000,
      );
      _entries[_selectedIndex] = entry.copyWith(cachedReport: report);
      _verificationReport = report;
      _cachedOptimalMicroSteps = null;
      _statusToast = report.passed
          ? 'Two-Pass PASSED (${report.passedCount}/${report.totalChecks} checks, L*=${report.optimalSteps})'
          : 'Two-Pass FAILED (${report.failures.length} issue(s) found)';
    } finally {
      _isVerifying = false;
      notifyListeners();
    }
  }

  /// Runs the automated Clutter Pruner on the currently selected level.
  void pruneCurrentLevel() {
    final entry = currentEntry;
    if (entry == null) return;
    _cancelWalk();
    final res = ClutterPruner.prune(entry.level, entry.spec);
    if (!res.report.passed) {
      _statusToast = 'Cannot prune: level currently fails verification';
      notifyListeners();
      return;
    }
    _entries[_selectedIndex] = entry.copyWith(
      level: res.level,
      cachedReport: res.report,
    );
    _resetBoardForCurrentLevel(refreshSolver: false);
    _verificationReport = res.report;
    _cachedOptimalMicroSteps = null;
    _statusToast = res.totalPruned == 0
        ? 'Already zero-clutter! (0 tiles stripped)'
        : 'Pruned ${res.totalPruned} clutter tile(s) '
            '(W:${res.windowsPruned}, I:${res.barriersPruned}, F:${res.floorsPruned})';
    notifyListeners();
  }

  /// Generates a brand-new Two-Pass verified candidate from the current level's world spec.
  Future<void> generateFreshCandidate() async {
    final entry = currentEntry;
    if (entry == null || _isGenerating) return;
    _cancelWalk();
    _isGenerating = true;
    _statusToast =
        'Synthesizing fresh verified World ${entry.world} candidate...';
    notifyListeners();

    // Yield one frame so the spinner renders before running synchronous search.
    await Future<void>.delayed(const Duration(milliseconds: 20));

    try {
      final seed = 1000 + (++_genCounter) * 137;
      final genSpec = _generationSpecForWorld(entry.world);
      final generated = EvolutionSearch.runWorker(
        specJson: genSpec.toJson(),
        targetCount: 1,
        maxIterations: 220,
        populationSize: 10,
        seed: seed,
        maxSolverStates: 18000,
        pruneDeadFloorAlcoves: true,
        workerIndex: _genCounter,
      );

      if (generated.isEmpty) {
        _statusToast =
            'No verified candidate found in 220 iterations — try again!';
      } else {
        final winner = generated.first;
        final newEntry = InspectorLevelEntry(
          fileName: '${winner.level.id}.json',
          world: entry.world,
          subtitle:
              'Freshly generated (seed $seed, L*=${winner.report.optimalSteps}, pruned=${winner.pruneResult.totalPruned})',
          level: winner.level,
          spec: genSpec,
          isGenerated: true,
          cachedReport: winner.report,
        );
        _entries.add(newEntry);
        selectLevel(_entries.length - 1);
        _statusToast =
            'Generated verified candidate (L*=${winner.report.optimalSteps})!';
      }
    } finally {
      _isGenerating = false;
      notifyListeners();
    }
  }

  /// Proven generative world specs matching `levels/specs/world_*.json` so
  /// clicking "Generate Fresh" converges quickly for any World 1–4.
  static LevelSpec _generationSpecForWorld(int world) => switch (world) {
        1 => LevelSpec(
            id: 'world_1_red_blue',
            world: 1,
            width: 11,
            height: 7,
            minMacroSteps: 3,
            maxMacroSteps: 9,
            palette: LevelPalette(
              connectors: 1,
              redEmitters: 1,
              redReceivers: 1,
              gateKinds: const [GateKind.standard],
              allowWindows: true,
              chambers: 2,
            ),
            requirements: NecessityRequirements(
              allEntitiesMandatory: true,
            ),
          ),
        2 => LevelSpec(
            id: 'world_2_the_jam',
            world: 2,
            width: 11,
            height: 7,
            minMacroSteps: 5,
            maxMacroSteps: 11,
            palette: LevelPalette(
              connectors: 1,
              jammers: 1,
              redEmitters: 1,
              redReceivers: 1,
              gateKinds: const [GateKind.standard],
              allowWindows: true,
              chambers: 3,
            ),
            requirements: NecessityRequirements(
              allEntitiesMandatory: true,
              mustUseJammer: true,
            ),
          ),
        3 => LevelSpec(
            id: 'world_3_barriers_weight',
            world: 3,
            width: 11,
            height: 7,
            minMacroSteps: 3,
            maxMacroSteps: 11,
            palette: LevelPalette(
              connectors: 0,
              jammers: 1,
              crates: 1,
              redEmitters: 0,
              redReceivers: 0,
              pressurePlates: 1,
              gateKinds: const [GateKind.standard],
              allowWindows: true,
              allowItemBarriers: true,
              chambers: 3,
            ),
            requirements: NecessityRequirements(
              allEntitiesMandatory: false,
              mustTraverseBarrierEmpty: true,
            ),
          ),
        _ => LevelSpec(
            id: 'world_4_inversion',
            world: 4,
            width: 11,
            height: 7,
            minMacroSteps: 3,
            maxMacroSteps: 11,
            palette: LevelPalette(
              connectors: 0,
              colorConverters: 1,
              redEmitters: 1,
              redReceivers: 0,
              blueReceivers: 1,
              gateKinds: const [GateKind.standard, GateKind.inverted],
              allowWindows: true,
              chambers: 2,
            ),
            requirements: NecessityRequirements(
              allEntitiesMandatory: true,
              mustUseConverter: true,
              mustSwitchColor: true,
            ),
          ),
      };

  void setTriage(TriageTag tag) {
    final entry = currentEntry;
    if (entry == null) return;
    _entries[_selectedIndex] = entry.copyWith(triage: tag);
    _statusToast = 'Marked "${entry.level.name}" as ${tag.name.toUpperCase()}';
    notifyListeners();
  }

  String exportCurrentLevelJson() =>
      currentEntry == null ? '' : LevelCodec.encodePretty(currentEntry!.level);

  void _applyEditBrush(GridPos pos) {
    final entry = currentEntry!;
    final level = entry.level;
    if (pos.x <= 0 ||
        pos.x >= level.width - 1 ||
        pos.y <= 0 ||
        pos.y >= level.height - 1) {
      _statusToast = 'Outer perimeter walls are locked';
      notifyListeners();
      return;
    }

    try {
      LevelDefinition updated;
      if (_brush == EditorBrush.movePlayer) {
        if (level.tileAt(pos) != TileKind.floor ||
            level.initialItems.any((it) => it.pos == pos)) {
          _statusToast = 'Player spawn must be on an empty Floor tile';
          notifyListeners();
          return;
        }
        updated = LevelDefinition(
          id: level.id,
          name: level.name,
          width: level.width,
          height: level.height,
          tiles: level.tiles,
          emitters: level.emitters,
          receivers: level.receivers,
          pressurePlates: level.pressurePlates,
          gates: level.gates,
          initialPlayerPos: pos,
          initialItems: level.initialItems,
          initialHeldItem: level.initialHeldItem,
        );
      } else {
        final currTile = level.tileAt(pos);
        if (currTile == TileKind.emitter ||
            currTile == TileKind.receiver ||
            currTile == TileKind.gate ||
            currTile == TileKind.pressurePlate ||
            currTile == TileKind.exit ||
            pos == level.initialPlayerPos ||
            level.initialItems.any((it) => it.pos == pos)) {
          _statusToast = 'Cannot paint over fixture, exit, player, or item';
          notifyListeners();
          return;
        }
        final targetKind = switch (_brush) {
          EditorBrush.floor => TileKind.floor,
          EditorBrush.wall => TileKind.wall,
          EditorBrush.window => TileKind.window,
          EditorBrush.itemBarrier => TileKind.itemBarrier,
          EditorBrush.play || EditorBrush.movePlayer => currTile,
        };
        updated = LevelTransforms.replaceTile(level, pos, targetKind);
      }

      _entries[_selectedIndex] = entry.copyWith(
        level: updated,
        isEdited: true,
        clearCachedReport: true,
      );
      _resetBoardForCurrentLevel(refreshSolver: true);
      _statusToast =
          'Edited $pos -> ${_brush.name} (Pass 1 updated — click Run Two-Pass for anti-cheese audit)';
      notifyListeners();
    } on ArgumentError catch (e) {
      _statusToast = 'Edit rejected: ${e.message}';
      notifyListeners();
    }
  }

  void _commitPickUp(GridPos pos) {
    final level = currentEntry!.level;
    final outcome = GameRules.pickUp(level, _boardState, pos);
    if (!outcome.isOk) {
      _statusToast = outcome.rejectionReason;
      notifyListeners();
      return;
    }
    _pushUndo();
    _boardState = outcome.state!;
    _equilibrium = outcome.equilibrium!;
    _macroSteps++;
    _microSteps++;
    _statusToast = 'Picked up ${_boardState.heldItem!.kind.name}';
    _recomputeHoverPreview();
    notifyListeners();
  }

  void _commitPlace(
    GridPos pos, {
    Set<String>? overrideLinks,
    String? overrideJamTarget,
    bool useOverrideJam = false,
  }) {
    final level = currentEntry!.level;
    final outcome = GameRules.place(
      level,
      _boardState,
      pos,
      overrideLinks: overrideLinks,
      overrideJamTarget: overrideJamTarget,
      useOverrideJamTarget: useOverrideJam,
    );
    if (!outcome.isOk) {
      _statusToast = outcome.rejectionReason;
      notifyListeners();
      return;
    }
    _pushUndo();
    _boardState = outcome.state!;
    _equilibrium = outcome.equilibrium!;
    _macroSteps++;
    _microSteps++;
    _statusToast = 'Placed item at $pos';
    _recomputeHoverPreview();
    notifyListeners();
  }

  void _walkToTile(GridPos goal) {
    final level = currentEntry!.level;
    if (goal == _boardState.playerPos) return;
    final occupied = {
      for (final item in _boardState.placedItems) level.indexOf(item.pos),
    };
    final baseEq = BoardEvaluator.evaluate(level, _boardState);
    final path = Reachability.findShortestPath(
      level: level,
      equilibrium: baseEq,
      occupiedCells: occupied,
      holdingItem: _boardState.isHoldingItem,
      start: _boardState.playerPos,
      goal: goal,
    );
    if (path == null) {
      _statusToast = 'Tile $goal is unreachable';
      notifyListeners();
      return;
    }
    _walkPathThen(path, null);
  }

  List<GridPos>? _findShortestPathToAdjacent(
    LevelDefinition level,
    GridPos target,
  ) {
    final occupied = {
      for (final item in _boardState.placedItems) level.indexOf(item.pos),
    };
    final baseEq = BoardEvaluator.evaluate(level, _boardState);
    List<GridPos>? best;
    for (final n in target.cardinalNeighbors) {
      if (!level.inBounds(n)) continue;
      final path = Reachability.findShortestPath(
        level: level,
        equilibrium: baseEq,
        occupiedCells: occupied,
        holdingItem: _boardState.isHoldingItem,
        start: _boardState.playerPos,
        goal: n,
      );
      if (path != null && (best == null || path.length < best.length)) {
        best = path;
      }
    }
    return best;
  }

  void _walkPathThen(List<GridPos> path, VoidCallback? onArrived) {
    if (path.length <= 1) {
      onArrived?.call();
      return;
    }
    var stepIndex = 1;
    _walkTimer = Timer.periodic(const Duration(milliseconds: 55), (timer) {
      if (currentEntry == null || stepIndex >= path.length) {
        timer.cancel();
        _walkTimer = null;
        onArrived?.call();
        return;
      }
      final prev = path[stepIndex - 1];
      final next = path[stepIndex];
      final dir = _dirBetween(prev, next);
      stepIndex++;

      final outcome = GameRules.stepCardinal(
        currentEntry!.level,
        _boardState,
        dir,
      );
      if (!outcome.isOk) {
        timer.cancel();
        _walkTimer = null;
        _statusToast = outcome.rejectionReason;
        notifyListeners();
        return;
      }
      _pushUndo();
      _boardState = outcome.state!;
      _equilibrium = outcome.equilibrium!;
      _microSteps++;
      if (GameRules.isSolved(currentEntry!.level, _boardState)) {
        _macroSteps++;
        _statusToast = 'Solved in $_macroSteps macro steps!';
      }
      _recomputeHoverPreview();
      notifyListeners();

      if (stepIndex >= path.length) {
        timer.cancel();
        _walkTimer = null;
        onArrived?.call();
      }
    });
  }

  void _recomputeHoverPreview() {
    _previewEquilibrium = null;
    final entry = currentEntry;
    final hover = _hoverTile;
    if (entry == null ||
        hover == null ||
        isEditing ||
        !_boardState.isHoldingItem) {
      return;
    }
    final level = entry.level;
    if (!level.inBounds(hover)) return;
    if (!level.tileAt(hover).allowsItemPlacement ||
        _boardState.itemAt(hover) != null) {
      return;
    }

    final held = _boardState.heldItem!;
    final filteredLinks = <String>{};
    if (held.kind.isOpticalRelay) {
      for (final targetId in held.retainedLinks) {
        final otherPos = _nodePosForPreview(level, _boardState, targetId);
        if (otherPos == null) continue;
        if (Geometry.hasStaticArchitecturalSightline(
          level: level,
          posA: hover,
          posB: otherPos,
        )) {
          filteredLinks.add(targetId);
        }
      }
    }

    final previewItem = PlacedItem(
      id: held.id,
      kind: held.kind,
      pos: hover,
      linkedTargetIds: filteredLinks,
      jamTargetId: held.kind == ToolKind.jammer ? held.retainedJamTarget : null,
    );
    final previewState = BoardState(
      playerPos: _boardState.playerPos,
      heldItem: null,
      placedItems: [..._boardState.placedItems, previewItem],
    );
    _previewEquilibrium = BoardEvaluator.evaluate(
      level,
      previewState,
      includePlayerPlatePress: true,
    );
  }

  void _resetBoardForCurrentLevel({required bool refreshSolver}) {
    final entry = currentEntry!;
    _boardState = BoardState.initial(entry.level);
    _equilibrium = BoardEvaluator.evaluate(
      entry.level,
      _boardState,
      includePlayerPlatePress: true,
    );
    _undoStack.clear();
    _macroSteps = 0;
    _microSteps = 0;
    _solverStepCursor = 0;
    _cachedOptimalMicroSteps = null;
    _hoverTile = null;
    _previewEquilibrium = null;
    if (refreshSolver) {
      if (entry.cachedReport != null) {
        _verificationReport = entry.cachedReport;
      } else {
        // Fast Pass 1 only (<30ms even on Flutter Web debug JS) so switching
        // levels or editing tiles never freezes the UI thread!
        final pass1 = MacroSolver.solve(
          entry.level,
          options: SolverOptions(
            maxExploredStates: 40000,
            maxMacroSteps: entry.spec.maxMacroSteps,
          ),
        );
        if (!entry.isEdited &&
            entry.preverifiedChecks != null &&
            pass1.solvable) {
          final report = VerificationReport(
            passed: entry.preverifiedChecks!.every((c) => c.passed),
            solvable: true,
            optimalSteps: pass1.optimalSteps,
            pass1Result: pass1,
            checks: entry.preverifiedChecks!,
          );
          _entries[_selectedIndex] = entry.copyWith(cachedReport: report);
          _verificationReport = report;
        } else {
          final inBounds = pass1.solvable &&
              pass1.optimalSteps >= entry.spec.minMacroSteps &&
              pass1.optimalSteps <= entry.spec.maxMacroSteps;
          _verificationReport = VerificationReport(
            passed: inBounds,
            solvable: pass1.solvable,
            optimalSteps: pass1.solvable ? pass1.optimalSteps : -1,
            pass1Result: pass1,
            checks: [
              if (!pass1.solvable)
                CheckResult(
                  name: 'pass1_solvable',
                  passed: false,
                  detail:
                      'Unsolvable within <= ${entry.spec.maxMacroSteps} macro steps',
                )
              else
                CheckResult(
                  name: 'pass1_step_bounds',
                  passed: inBounds,
                  detail:
                      'L*=${pass1.optimalSteps} (expected [${entry.spec.minMacroSteps}, ${entry.spec.maxMacroSteps}])',
                ),
            ],
          );
        }
      }
    }
  }

  void _pushUndo() {
    _undoStack.add(
      _HistoryFrame(
        state: _boardState,
        macroSteps: _macroSteps,
        microSteps: _microSteps,
      ),
    );
  }

  void _cancelWalk() {
    _walkTimer?.cancel();
    _walkTimer = null;
  }

  static String? _targetEntityIdAt(
    LevelDefinition level,
    BoardState state,
    GridPos pos,
    ToolKind heldKind,
  ) {
    final idx = level.indexOf(pos);
    if (heldKind.isOpticalRelay) {
      final e = level.emitterAtIndex(idx);
      if (e != null) return e.id;
      final r = level.receiverAtIndex(idx);
      if (r != null) return r.id;
      final item = state.itemAt(pos);
      if (item != null && item.kind.isOpticalRelay) return item.id;
      return null;
    }
    if (heldKind == ToolKind.jammer) {
      final g = level.gateAtIndex(idx);
      if (g != null) return g.id;
      final e = level.emitterAtIndex(idx);
      if (e != null) return e.id;
      final item = state.itemAt(pos);
      if (item != null && item.kind.isOpticalRelay) return item.id;
      return null;
    }
    return null;
  }

  static GridPos? _nodePosForPreview(
    LevelDefinition level,
    BoardState state,
    String id,
  ) {
    final e = level.emitterById(id);
    if (e != null) return e.pos;
    final r = level.receiverById(id);
    if (r != null) return r.pos;
    final item = state.itemById(id);
    if (item != null && item.kind.isOpticalRelay) return item.pos;
    return null;
  }

  static Direction _dirBetween(GridPos a, GridPos b) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    for (final d in Direction.values) {
      if (d.dx == dx && d.dy == dy) return d;
    }
    return Direction.east;
  }

  @override
  void dispose() {
    _cancelWalk();
    super.dispose();
  }
}
