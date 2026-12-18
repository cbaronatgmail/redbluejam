import 'dart:io';

import 'package:rbj_core/rbj_core.dart';
import 'package:rbj_gen/rbj_gen.dart';
import 'package:test/test.dart';

void main() {
  group('LevelGenerator — Unattended Generation Across All 4 Worlds', () {
    final specFiles = [
      'world_1_red_blue.json',
      'world_2_the_jam.json',
      'world_3_barriers_weight.json',
      'world_4_inversion.json',
    ];

    for (final fileName in specFiles) {
      test('generates verified, zero-clutter, replayable level for $fileName',
          () async {
        final specFile = File('../../levels/specs/$fileName');
        expect(specFile.existsSync(), isTrue,
            reason: 'Missing ${specFile.path}');
        final spec = LevelSpec.decode(specFile.readAsStringSync());

        final generated = await LevelGenerator.generate(
          spec,
          options: const GeneratorOptions(
            count: 1,
            workers: 2,
            maxIterationsPerWorker: 250,
            baseSeed: 101,
            maxSolverStates: 20000,
          ),
        );

        expect(
          generated,
          isNotEmpty,
          reason: 'Generator failed to produce a verified level for $fileName',
        );

        final winner = generated.first;
        expect(winner.report.passed, isTrue,
            reason: '${winner.report.failures}');
        expect(winner.report.optimalSteps,
            greaterThanOrEqualTo(spec.minMacroSteps));
        expect(
            winner.report.optimalSteps, lessThanOrEqualTo(spec.maxMacroSteps));

        // Verify square-by-square micro-path replay succeeds against GameRules!
        final micro = MacroSolver.reconstructMicroSteps(
          winner.level,
          winner.report.pass1Result.actions,
        );
        expect(micro.last, isA<WalkMicroStep>());
        expect(
            (micro.last as WalkMicroStep).toPos, equals(winner.level.exitPos));

        // Verify JSON round-trip preserves identical verification outcome.
        final roundTripped =
            LevelCodec.decode(LevelCodec.encodePretty(winner.level));
        final recheck = NecessityVerifier.verify(roundTripped, spec);
        expect(recheck.passed, isTrue);
        expect(recheck.optimalSteps, equals(winner.report.optimalSteps));
      });
    }
  });

  group('CLI — generate / verify / prune commands', () {
    test('end-to-end CLI generate -> verify -> prune succeeds with exit code 0',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('rbj_gen_cli_test_');
      try {
        final genExit = await runRbjGenCli([
          'generate',
          '--spec',
          '../../levels/specs/world_1_red_blue.json',
          '--out',
          tempDir.path,
          '--count',
          '1',
          '--workers',
          '1',
          '--iterations',
          '200',
          '--seed',
          '77',
        ]);
        expect(genExit, equals(0));

        final levelFile = File(
            '${tempDir.path}${Platform.pathSeparator}world_1_red_blue_1.json');
        expect(levelFile.existsSync(), isTrue);

        final verifyExit = await runRbjGenCli([
          'verify',
          '--level',
          levelFile.path,
          '--spec',
          '../../levels/specs/world_1_red_blue.json',
        ]);
        expect(verifyExit, equals(0));

        final pruneExit = await runRbjGenCli([
          'prune',
          '--level',
          levelFile.path,
          '--spec',
          '../../levels/specs/world_1_red_blue.json',
        ]);
        expect(pruneExit, equals(0));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
