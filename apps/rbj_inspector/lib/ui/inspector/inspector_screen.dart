import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen_core.dart';

import '../../data/vertical_slice_repository.dart';
import 'board_canvas.dart';
import 'inspector_view_model.dart';

/// Main Phase 4 Playtester & Live Designer Inspector workspace.
class InspectorScreen extends StatefulWidget {
  const InspectorScreen({super.key, required this.viewModel});

  final InspectorViewModel viewModel;

  @override
  State<InspectorScreen> createState() => _InspectorScreenState();
}

class _InspectorScreenState extends State<InspectorScreen> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'inspector_keyboard');

  InspectorViewModel get _vm => widget.viewModel;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        if (_vm.isLoading) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading & verifying vertical slice...'),
                ],
              ),
            ),
          );
        }

        if (_vm.errorMessage != null || _vm.currentEntry == null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _vm.errorMessage ?? 'No vertical-slice levels loaded.',
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            ),
          );
        }

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _vm.moveDirection(Direction.north),
            const SingleActivator(LogicalKeyboardKey.keyW): () =>
                _vm.moveDirection(Direction.north),
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _vm.moveDirection(Direction.south),
            const SingleActivator(LogicalKeyboardKey.keyS): () =>
                _vm.moveDirection(Direction.south),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _vm.moveDirection(Direction.west),
            const SingleActivator(LogicalKeyboardKey.keyA): () =>
                _vm.moveDirection(Direction.west),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _vm.moveDirection(Direction.east),
            const SingleActivator(LogicalKeyboardKey.keyD): () =>
                _vm.moveDirection(Direction.east),
            const SingleActivator(LogicalKeyboardKey.keyZ): _vm.undo,
            const SingleActivator(LogicalKeyboardKey.keyR): _vm.resetLevel,
            const SingleActivator(LogicalKeyboardKey.keyC): _vm.clearHeldLinks,
            const SingleActivator(LogicalKeyboardKey.keyE):
                _vm.interactAdjacent,
            const SingleActivator(LogicalKeyboardKey.enter):
                _vm.interactAdjacent,
            const SingleActivator(LogicalKeyboardKey.space):
                _vm.stepOptimalSolution,
            const SingleActivator(LogicalKeyboardKey.digit1): () =>
                _vm.setTriage(TriageTag.keep),
            const SingleActivator(LogicalKeyboardKey.digit2): () =>
                _vm.setTriage(TriageTag.polish),
            const SingleActivator(LogicalKeyboardKey.digit3): () =>
                _vm.setTriage(TriageTag.discard),
          },
          child: Focus(
            focusNode: _focusNode,
            autofocus: true,
            child: Scaffold(
              body: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 1040;
                    final leftWidth = compact ? 190.0 : 240.0;
                    final rightWidth = compact ? 250.0 : 310.0;

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: leftWidth,
                          child: _LevelBrowserRail(vm: _vm),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: _CenterPlayStage(
                            vm: _vm,
                            onRequestFocus: () => _focusNode.requestFocus(),
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        SizedBox(
                          width: rightWidth,
                          child: _DesignerHudRail(
                            vm: _vm,
                            onCopyJson: _copyJsonToClipboard,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _copyJsonToClipboard() async {
    final json = _vm.exportCurrentLevelJson();
    if (json.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied ${_vm.currentEntry!.fileName} JSON to clipboard'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _LevelBrowserRail extends StatelessWidget {
  const _LevelBrowserRail({required this.vm});

  final InspectorViewModel vm;

  static const Map<int, String> _worldTitles = {
    1: 'WORLD 1 · Red & Blue',
    2: 'WORLD 2 · The Jam',
    3: 'WORLD 3 · Barriers & Weight',
    4: 'WORLD 4 · Inversion',
  };

  @override
  Widget build(BuildContext context) {
    final entries = vm.entries;
    final keepCount = entries.where((e) => e.triage == TriageTag.keep).length;
    final polishCount =
        entries.where((e) => e.triage == TriageTag.polish).length;
    final discardCount =
        entries.where((e) => e.triage == TriageTag.discard).length;

    // Build flat list of world headers + level rows.
    final rows = <Widget>[];
    var lastWorld = -1;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (entry.world != lastWorld) {
        lastWorld = entry.world;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Text(
              _worldTitles[entry.world] ?? 'WORLD ${entry.world}',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: Color(0xFF7B89A6),
              ),
            ),
          ),
        );
      }
      final selected = i == vm.selectedIndex;
      rows.add(
        InkWell(
          onTap: () => vm.selectLevel(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFF1F2A40) : Colors.transparent,
              border: Border(
                left: BorderSide(
                  color:
                      selected ? const Color(0xFF38A1FF) : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              children: [
                _TriageDot(tag: entry.triage),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.level.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Colors.white : const Color(0xFFC5CEE0),
                    ),
                  ),
                ),
                if (entry.isGenerated)
                  Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7209B7).withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'GEN',
                      style: TextStyle(fontSize: 9, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: const Color(0xFF0F131C),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'RED BLUE JAM',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Playtest & Inspector',
                  style: TextStyle(fontSize: 11, color: Color(0xFF8C9AB8)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _MiniCountBadge(
                      label: 'Keep $keepCount',
                      color: const Color(0xFF2EE59D),
                    ),
                    _MiniCountBadge(
                      label: 'Polish $polishCount',
                      color: const Color(0xFFFFC857),
                    ),
                    _MiniCountBadge(
                      label: 'Drop $discardCount',
                      color: const Color(0xFFFF3860),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 12),
              children: rows,
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(10),
            child: FilledButton.tonalIcon(
              key: const Key('generate_fresh_btn'),
              onPressed: vm.isGenerating ? null : vm.generateFreshCandidate,
              icon: vm.isGenerating
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome, size: 16),
              label: Text(
                vm.isGenerating
                    ? 'Generating...'
                    : 'Generate W${vm.currentEntry!.world}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterPlayStage extends StatelessWidget {
  const _CenterPlayStage({
    required this.vm,
    required this.onRequestFocus,
  });

  final InspectorViewModel vm;
  final VoidCallback onRequestFocus;

  @override
  Widget build(BuildContext context) {
    final entry = vm.currentEntry!;
    final report = vm.verificationReport;
    final held = vm.boardState.heldItem;

    return Container(
      color: const Color(0xFF0B0E14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header bar.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: const Color(0xFF121722),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.level.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (entry.subtitle.isNotEmpty)
                        Text(
                          entry.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF9AA7C2),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  children: [
                    _StatusChip(
                      label:
                          'Macro ${vm.macroSteps} / L*=${report?.solvable == true ? report!.optimalSteps : '—'}',
                      color: const Color(0xFF38A1FF),
                    ),
                    _StatusChip(
                      label: 'Walk ${vm.microSteps}',
                      color: const Color(0xFF7B89A6),
                    ),
                    if (vm.isEditing)
                      _StatusChip(
                        label: 'EDIT: ${vm.brush.name.toUpperCase()}',
                        color: const Color(0xFFFF9F1C),
                      ),
                    if (vm.isSolved) ...[
                      const _StatusChip(
                        key: Key('solved_badge'),
                        label: 'SOLVED',
                        color: Color(0xFF2EE59D),
                        solid: true,
                      ),
                      if (vm.hasNextLevel)
                        FilledButton.icon(
                          key: const Key('next_level_btn'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2EE59D),
                            foregroundColor: const Color(0xFF0B0E14),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                          ),
                          onPressed: vm.nextLevel,
                          icon: const Icon(Icons.arrow_forward, size: 15),
                          label: const Text('Next'),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Main 2D Board Canvas.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: BoardCanvas(
                level: entry.level,
                boardState: vm.boardState,
                equilibrium: vm.equilibrium,
                hoverTile: vm.hoverTile,
                previewEquilibrium: vm.previewEquilibrium,
                onTapTile: (pos) {
                  onRequestFocus();
                  vm.tapTile(pos);
                },
                onHoverTile: vm.setHoverTile,
              ),
            ),
          ),

          // Live status toast bar.
          if (vm.statusToast != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              color: const Color(0xFF172033),
              child: Text(
                vm.statusToast!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFD6E2FF),
                ),
              ),
            ),

          const Divider(height: 1),

          // Bottom controls rail.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: const Color(0xFF121722),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _HeldStatusBadge(held: held),
                if (held != null &&
                    (held.kind.isOpticalRelay || held.kind == ToolKind.jammer))
                  OutlinedButton.icon(
                    key: const Key('clear_links_btn'),
                    onPressed: vm.clearHeldLinks,
                    icon: const Icon(Icons.link_off, size: 15),
                    label: const Text('Clear Links [C]'),
                  ),
                OutlinedButton.icon(
                  key: const Key('undo_btn'),
                  onPressed: vm.canUndo ? vm.undo : null,
                  icon: const Icon(Icons.undo, size: 15),
                  label: const Text('Undo [Z]'),
                ),
                OutlinedButton.icon(
                  key: const Key('reset_btn'),
                  onPressed: vm.resetLevel,
                  icon: const Icon(Icons.refresh, size: 15),
                  label: const Text('Reset [R]'),
                ),
                FilledButton.icon(
                  key: const Key('step_optimal_btn'),
                  onPressed:
                      report?.solvable == true ? vm.stepOptimalSolution : null,
                  icon: const Icon(Icons.skip_next, size: 16),
                  label: const Text('Step Optimal [Space]'),
                ),
                const Text(
                  'WASD/Arrows: walk · E: pick/place · Click: walk / pick / link / place',
                  style: TextStyle(fontSize: 11, color: Color(0xFF7B89A6)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DesignerHudRail extends StatelessWidget {
  const _DesignerHudRail({
    required this.vm,
    required this.onCopyJson,
  });

  final InspectorViewModel vm;
  final VoidCallback onCopyJson;

  @override
  Widget build(BuildContext context) {
    final entry = vm.currentEntry!;
    final report = vm.verificationReport;

    return Container(
      color: const Color(0xFF0F131C),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // 1. Live Edit Brushes.
          const _SectionTitle('MODE & LIVE TILE EDITOR'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final brush in EditorBrush.values)
                ChoiceChip(
                  key: Key('brush_${brush.name}'),
                  label: Text(
                    _brushLabel(brush),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  selected: vm.brush == brush,
                  onSelected: (_) => vm.setBrush(brush),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),

          // 2. Two-Pass Necessity Verification Report.
          const _SectionTitle('TWO-PASS NECESSITY VERIFIER'),
          const SizedBox(height: 8),
          if (report != null) ...[
            _VerificationSummaryCard(
              report: report,
              isTwoPassPending: vm.isTwoPassPending,
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('run_verify_btn'),
                onPressed: vm.isVerifying ? null : vm.runFullVerification,
                icon: vm.isVerifying
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.verified_user_outlined, size: 15),
                label: Text(
                  vm.isVerifying
                      ? 'Running Two-Pass...'
                      : (vm.isTwoPassPending
                          ? 'Run Full Two-Pass Check'
                          : 'Re-Run Two-Pass Check'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final check in report.checks) _CheckRow(check: check),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),

          // 3. Optimal Solution Macro Trace.
          const _SectionTitle('OPTIMAL MACRO TRACE'),
          const SizedBox(height: 6),
          if (report == null || !report.solvable)
            const Text(
              'No solution found within solver budget.',
              style: TextStyle(fontSize: 11.5, color: Colors.redAccent),
            )
          else
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF151B28),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF263147)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < report.pass1Result.actions.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${i + 1}. ${_formatAction(report.pass1Result.actions[i])}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: Color(0xFFC9D5ED),
                        ),
                      ),
                    ),
                ],
              ),
            ),

          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),

          // 4. Pruner & Export.
          const _SectionTitle('CLEANUP & EXPORT'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('prune_btn'),
                onPressed: vm.pruneCurrentLevel,
                icon: const Icon(Icons.cleaning_services, size: 15),
                label: const Text('Prune Clutter'),
              ),
              OutlinedButton.icon(
                key: const Key('copy_json_btn'),
                onPressed: onCopyJson,
                icon: const Icon(Icons.copy, size: 15),
                label: const Text('Copy JSON'),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),

          // 5. Playtest Curation Triage.
          const _SectionTitle('PLAYTEST TRIAGE (1 / 2 / 3)'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _TriageButton(
                key: const Key('triage_keep'),
                label: '[1] Keep',
                color: const Color(0xFF2EE59D),
                selected: entry.triage == TriageTag.keep,
                onTap: () => vm.setTriage(TriageTag.keep),
              ),
              _TriageButton(
                key: const Key('triage_polish'),
                label: '[2] Polish',
                color: const Color(0xFFFFC857),
                selected: entry.triage == TriageTag.polish,
                onTap: () => vm.setTriage(TriageTag.polish),
              ),
              _TriageButton(
                key: const Key('triage_discard'),
                label: '[3] Discard',
                color: const Color(0xFFFF3860),
                selected: entry.triage == TriageTag.discard,
                onTap: () => vm.setTriage(TriageTag.discard),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _brushLabel(EditorBrush brush) => switch (brush) {
        EditorBrush.play => 'Play',
        EditorBrush.floor => 'Floor',
        EditorBrush.wall => 'Wall',
        EditorBrush.window => 'Window',
        EditorBrush.itemBarrier => 'Barrier',
        EditorBrush.movePlayer => 'Move @',
      };

  static String _formatAction(MacroAction action) => switch (action) {
        PickUpMacroAction() =>
          'PICK ${action.itemId} @ (${action.itemPos.x},${action.itemPos.y})',
        PlaceMacroAction() =>
          'PLACE ${action.itemId} @ (${action.targetPos.x},${action.targetPos.y})'
              '${action.links.isNotEmpty ? ' links=${action.links}' : ''}'
              '${action.jamTargetId != null ? ' jam=${action.jamTargetId}' : ''}',
        ReachExitMacroAction() =>
          'EXIT (${action.exitPos.x},${action.exitPos.y})',
      };
}

class _VerificationSummaryCard extends StatelessWidget {
  const _VerificationSummaryCard({
    required this.report,
    this.isTwoPassPending = false,
  });

  final VerificationReport report;
  final bool isTwoPassPending;

  @override
  Widget build(BuildContext context) {
    final ok = report.passed;
    final accent = isTwoPassPending
        ? const Color(0xFFFFC857)
        : (ok ? const Color(0xFF2EE59D) : const Color(0xFFFF3860));

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isTwoPassPending
                    ? Icons.pending_outlined
                    : (ok ? Icons.verified : Icons.warning_amber_rounded),
                color: accent,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                isTwoPassPending
                    ? 'PASS 1 ONLY'
                    : (ok ? 'PASSED' : 'CHEESE / FAIL'),
                key: const Key('verifier_status_label'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const Spacer(),
              Text(
                '${report.passedCount}/${report.totalChecks}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            report.solvable
                ? 'Optimal L* = ${report.optimalSteps} · States = ${report.pass1Result.exploredStates}'
                : 'Unsolvable · States = ${report.pass1Result.exploredStates}',
            style: const TextStyle(fontSize: 11.5, color: Color(0xFFD5DFEF)),
          ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.check});

  final CheckResult check;

  @override
  Widget build(BuildContext context) {
    final col =
        check.passed ? const Color(0xFF2EE59D) : const Color(0xFFFF5C77);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            check.passed ? Icons.check_circle_outline : Icons.cancel_outlined,
            size: 14,
            color: col,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  check.name,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: col,
                  ),
                ),
                Text(
                  check.detail,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF9AA7C2),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: Color(0xFF8A99B8),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.solid = false,
  });

  final String label;
  final Color color;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: solid ? color : color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: solid ? const Color(0xFF0B0E14) : color,
        ),
      ),
    );
  }
}

class _HeldStatusBadge extends StatelessWidget {
  const _HeldStatusBadge({required this.held});

  final HeldItem? held;

  @override
  Widget build(BuildContext context) {
    if (held == null) {
      return const _StatusChip(
        label: 'Hands: Empty',
        color: Color(0xFF7B89A6),
      );
    }
    final detail = switch (held!.kind) {
      ToolKind.connector ||
      ToolKind.colorConverter =>
        '${held!.kind.name} (links: ${held!.retainedLinks.length})',
      ToolKind.jammer =>
        'jammer (target: ${held!.retainedJamTarget ?? 'none'})',
      ToolKind.crate => 'crate',
    };
    return _StatusChip(
      label: 'Holding: $detail',
      color: const Color(0xFFFFC857),
    );
  }
}

class _TriageDot extends StatelessWidget {
  const _TriageDot({required this.tag});

  final TriageTag tag;

  @override
  Widget build(BuildContext context) {
    final col = switch (tag) {
      TriageTag.unreviewed => const Color(0xFF475569),
      TriageTag.keep => const Color(0xFF2EE59D),
      TriageTag.polish => const Color(0xFFFFC857),
      TriageTag.discard => const Color(0xFFFF3860),
    };
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: col, shape: BoxShape.circle),
    );
  }
}

class _MiniCountBadge extends StatelessWidget {
  const _MiniCountBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _TriageButton extends StatelessWidget {
  const _TriageButton({
    super.key,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? const Color(0xFF0B0E14) : color,
          ),
        ),
      ),
    );
  }
}
