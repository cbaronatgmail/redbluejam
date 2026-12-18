import 'dart:convert';
import 'dart:io';

import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen_core.dart';
import 'package:test/test.dart';

Directory _findRepoRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 6; i++) {
    final marker = File('${dir.path}${Platform.pathSeparator}PLAN.md');
    if (marker.existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Could not locate RedBlueJam repository root');
}

void main() {
  final root = _findRepoRoot();
  final campaignDir = Directory(
    '${root.path}${Platform.pathSeparator}levels'
    '${Platform.pathSeparator}campaign'
    '${Platform.pathSeparator}vertical_slice',
  );
  final assetDir = Directory(
    '${root.path}${Platform.pathSeparator}apps'
    '${Platform.pathSeparator}rbj_inspector'
    '${Platform.pathSeparator}assets'
    '${Platform.pathSeparator}vertical_slice',
  );

  group('Phase 4 Vertical Slice integrity', () {
    test(
        'manifest matches between levels/ and inspector assets/ and covers all 4 worlds',
        () {
      final campaignManifest = File(
        '${campaignDir.path}${Platform.pathSeparator}manifest.json',
      );
      final assetManifest = File(
        '${assetDir.path}${Platform.pathSeparator}manifest.json',
      );
      expect(campaignManifest.existsSync(), isTrue);
      expect(assetManifest.existsSync(), isTrue);
      expect(
        assetManifest.readAsStringSync(),
        equals(campaignManifest.readAsStringSync()),
      );

      final parsed = jsonDecode(campaignManifest.readAsStringSync())
          as Map<String, Object?>;
      final levels = parsed['levels'] as List<Object?>;
      expect(levels.length, equals(15));

      final worlds = {
        for (final raw in levels)
          ((raw as Map<String, Object?>)['world'] as num).toInt(),
      };
      expect(worlds, equals({1, 2, 3, 4}));
    });

    test(
        'all 15 vertical-slice levels pass Two-Pass Verification and square-by-square replay',
        () {
      final manifestFile = File(
        '${campaignDir.path}${Platform.pathSeparator}manifest.json',
      );
      final parsed =
          jsonDecode(manifestFile.readAsStringSync()) as Map<String, Object?>;
      final entries = parsed['levels'] as List<Object?>;

      for (final raw in entries) {
        final item = raw as Map<String, Object?>;
        final fileName = item['file'] as String;
        final expectedOptimal = (item['optimalSteps'] as num).toInt();
        final spec = LevelSpec.fromJson(item['spec'] as Map<String, Object?>);

        final campaignFile =
            File('${campaignDir.path}${Platform.pathSeparator}$fileName');
        final assetFile =
            File('${assetDir.path}${Platform.pathSeparator}$fileName');

        expect(campaignFile.existsSync(), isTrue, reason: '$fileName missing');
        expect(assetFile.existsSync(), isTrue,
            reason: '$fileName asset missing');
        final rawJson = campaignFile.readAsStringSync();
        expect(assetFile.readAsStringSync(), equals(rawJson));

        final level = LevelCodec.decode(rawJson);
        expect(
          level.width > level.height,
          isTrue,
          reason: '$fileName must be landscape (width > height)',
        );

        final report = NecessityVerifier.verify(level, spec);
        expect(
          report.passed,
          isTrue,
          reason: '$fileName failed verification: ${report.failures}',
        );
        expect(
          report.optimalSteps,
          equals(expectedOptimal),
          reason: '$fileName optimalSteps mismatch',
        );

        // Replay every single micro step through GameRules to guarantee zero
        // solver-to-gameplay rule drift.
        final micro = MacroSolver.reconstructMicroSteps(
          level,
          report.pass1Result.actions,
        );
        expect(micro, isNotEmpty, reason: '$fileName empty micro trace');

        var state = BoardState.initial(level);
        for (final step in micro) {
          final outcome = switch (step) {
            WalkMicroStep() =>
              GameRules.stepCardinal(level, state, step.direction),
            PickUpMicroStep() => GameRules.pickUp(level, state, step.targetPos),
            PlaceMicroStep() => GameRules.place(
                level,
                state,
                step.targetPos,
                overrideLinks: step.links,
                overrideJamTarget: step.jamTargetId,
                useOverrideJamTarget: true,
              ),
          };
          expect(
            outcome.isOk,
            isTrue,
            reason:
                '$fileName micro step $step rejected: ${outcome.rejectionReason}',
          );
          state = outcome.state!;
        }
        expect(
          GameRules.isSolved(level, state),
          isTrue,
          reason: '$fileName did not finish on Exit',
        );
      }
    });

    test('web-safe EvolutionSearch worker synthesizes verified World 1 puzzle',
        () {
      final spec = LevelSpec(
        id: 'test_w1',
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
        requirements: NecessityRequirements(allEntitiesMandatory: true),
      );
      final results = EvolutionSearch.runWorker(
        specJson: spec.toJson(),
        targetCount: 1,
        maxIterations: 150,
        populationSize: 8,
        seed: 77,
        maxSolverStates: 15000,
        pruneDeadFloorAlcoves: true,
        workerIndex: 0,
      );
      expect(results, isNotEmpty);
      expect(results.first.report.passed, isTrue);
    });
  });
}
