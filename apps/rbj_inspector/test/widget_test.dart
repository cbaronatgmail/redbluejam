import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rbj_inspector/main.dart';

/// Pumps the Inspector app and lets real async `rootBundle` asset loads finish
/// before settling UI frames (avoiding FakeAsync spin on `CircularProgressIndicator`).
Future<void> _pumpLoadedInspector(WidgetTester tester) async {
  await tester.pumpWidget(const RedBlueJamInspectorApp());
  for (var attempt = 0; attempt < 30; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
    if (find.text('RED BLUE JAM').evaluate().isNotEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  setUp(rootBundle.clear);

  group('Red Blue Jam Inspector widget tests', () {
    testWidgets('loads 15-level vertical slice and verifies Level 01', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _pumpLoadedInspector(tester);

      expect(find.text('RED BLUE JAM'), findsOneWidget);
      expect(find.text('01 · First Beam'), findsWidgets);
      expect(find.byKey(const Key('verifier_status_label')), findsOneWidget);
      expect(find.text('PASSED'), findsOneWidget);
      expect(find.textContaining('Optimal L* = 3'), findsOneWidget);
      expect(find.byKey(const Key('solved_badge')), findsNothing);
    });

    testWidgets('Step Optimal solves Level 01, Undo reverts, Reset restores', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _pumpLoadedInspector(tester);

      // Level 01 has L* = 3 (PickUp, Place, ReachExit).
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('step_optimal_btn')));
        await tester.pump();
      }
      expect(find.byKey(const Key('solved_badge')), findsOneWidget);

      // Undo steps back off Exit.
      await tester.tap(find.byKey(const Key('undo_btn')));
      await tester.pump();
      expect(find.byKey(const Key('solved_badge')), findsNothing);

      // Reset returns to Macro 0.
      await tester.tap(find.byKey(const Key('reset_btn')));
      await tester.pump();
      expect(find.text('Macro 0 / L*=3'), findsOneWidget);

      // Solve again and verify Next button jumps directly to Level 02.
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('step_optimal_btn')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('next_level_btn')));
      await tester.pumpAndSettle();
      expect(find.text('02 · Around the Corner'), findsWidgets);
    });

    testWidgets(
        'switching to Levels 03 and 13 is instant via pre-verified cache',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _pumpLoadedInspector(tester);

      await tester.tap(find.text('03 · Split Lanes'));
      await tester.pumpAndSettle();
      expect(find.text('PASSED'), findsOneWidget);
      expect(find.textContaining('Optimal L* = 5'), findsOneWidget);

      final lvl13 = find.text('13 · Split Spectrum');
      await tester.ensureVisible(lvl13);
      await tester.tap(lvl13);
      await tester.pumpAndSettle();
      expect(find.text('PASSED'), findsOneWidget);
      expect(find.textContaining('Optimal L* = 5'), findsOneWidget);
    });

    testWidgets('level switching, triage tagging, live edit mode, and pruner', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _pumpLoadedInspector(tester);

      // Switch to World 2 Level 05.
      await tester.tap(find.text('05 · Signal Jam'));
      await tester.pumpAndSettle();
      expect(find.text('PASSED'), findsOneWidget);

      // Mark triage Keep.
      final keepBtn = find.byKey(const Key('triage_keep'));
      await tester.ensureVisible(keepBtn);
      await tester.tap(keepBtn);
      await tester.pump();
      expect(find.text('Keep 1'), findsOneWidget);

      // Toggle Live Edit brush to Wall and back to Play.
      await tester.tap(find.byKey(const Key('brush_wall')));
      await tester.pump();
      expect(find.text('EDIT: WALL'), findsOneWidget);

      await tester.tap(find.byKey(const Key('brush_play')));
      await tester.pump();
      expect(find.text('EDIT: WALL'), findsNothing);

      // Run Prune Clutter cleanly.
      final pruneBtn = find.byKey(const Key('prune_btn'));
      await tester.ensureVisible(pruneBtn);
      await tester.tap(pruneBtn);
      await tester.pump();
      expect(find.text('PASSED'), findsOneWidget);
    });

    testWidgets('renders cleanly at compact 800x600 viewport without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _pumpLoadedInspector(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('01 · First Beam'), findsWidgets);
    });
  });
}
