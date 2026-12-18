import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:io/io.dart';
import 'package:rbj_core/rbj_core.dart';
import 'package:stack_trace/stack_trace.dart';

import '../mutator/level_generator.dart';
import '../pruner/clutter_pruner.dart';
import '../spec/level_spec.dart';
import '../verifier/necessity_verifier.dart';

/// Builds an ASCII summary of [level] for terminal inspection.
String formatLevelAscii(LevelDefinition level) {
  final itemByIdx = <int, PlacedItem>{
    for (final it in level.initialItems) level.indexOf(it.pos): it,
  };
  final playerIdx = level.indexOf(level.initialPlayerPos);
  final buf = StringBuffer();
  for (var y = 0; y < level.height; y++) {
    for (var x = 0; x < level.width; x++) {
      final idx = level.indexOfXY(x, y);
      if (idx == playerIdx) {
        buf.write('@');
        continue;
      }
      final item = itemByIdx[idx];
      if (item != null) {
        buf.write(switch (item.kind) {
          ToolKind.connector => 'c',
          ToolKind.jammer => 'j',
          ToolKind.crate => 'b',
          ToolKind.colorConverter => 'v',
        });
        continue;
      }
      buf.write(switch (level.tileAtIndex(idx)) {
        TileKind.floor => '.',
        TileKind.wall => '#',
        TileKind.window => 'W',
        TileKind.itemBarrier => 'I',
        TileKind.exit => 'X',
        TileKind.pressurePlate => 'P',
        TileKind.emitter =>
          level.emitterAtIndex(idx)!.color == LaserColor.red ? 'E' : 'e',
        TileKind.receiver =>
          level.receiverAtIndex(idx)!.color == LaserColor.red ? 'R' : 'r',
        TileKind.gate => switch (level.gateAtIndex(idx)!.kind) {
            GateKind.standard => 'G',
            GateKind.inverted => 'N',
            GateKind.dualColor => 'D',
          },
      });
    }
    buf.writeln();
  }
  return buf.toString();
}

/// Runs the `rbj_gen` CLI and returns a POSIX exit code.
Future<int> runRbjGenCli(List<String> args) async {
  var exitCodeResult = ExitCode.success.code;
  await Chain.capture(
    () async {
      final runner = CommandRunner<int>(
        'rbj_gen',
        'Red Blue Jam declarative level generator, Two-Pass Necessity Verifier, and Clutter Pruner.',
      )
        ..addCommand(GenerateCommand())
        ..addCommand(VerifyCommand())
        ..addCommand(PruneCommand());

      exitCodeResult = (await runner.run(args)) ?? ExitCode.success.code;
    },
    onError: (error, chain) {
      if (error is UsageException) {
        stderr.writeln(error.message);
        stderr.writeln(error.usage);
        exitCodeResult = ExitCode.usage.code;
      } else {
        stderr.writeln('Fatal error: $error');
        stderr.writeln(chain.terse);
        exitCodeResult = ExitCode.software.code;
      }
    },
  );
  return exitCodeResult;
}

final class GenerateCommand extends Command<int> {
  GenerateCommand() {
    argParser
      ..addOption('spec',
          abbr: 's', mandatory: true, help: 'Path to LevelSpec JSON file.')
      ..addOption('out',
          abbr: 'o',
          help: 'Optional output directory to write generated JSON levels.')
      ..addOption('count',
          abbr: 'n',
          defaultsTo: '1',
          help: 'Number of verified levels to generate.')
      ..addOption('workers',
          abbr: 'w', defaultsTo: '2', help: 'Number of parallel Dart isolates.')
      ..addOption('iterations',
          abbr: 'i',
          defaultsTo: '400',
          help: 'Max evolutionary iterations per worker.')
      ..addOption('seed', defaultsTo: '42', help: 'Base RNG seed.')
      ..addFlag('floor-prune',
          defaultsTo: true,
          help: 'Fill dead peripheral floor alcoves into walls.');
  }

  @override
  final String name = 'generate';

  @override
  final String description =
      'Synthesize, Two-Pass verify, and clutter-prune levels from a declarative JSON spec.';

  @override
  Future<int> run() async {
    final specPath = argResults!['spec'] as String;
    final outDir = argResults!['out'] as String?;
    final count = int.parse(argResults!['count'] as String);
    final workers = int.parse(argResults!['workers'] as String);
    final iterations = int.parse(argResults!['iterations'] as String);
    final seed = int.parse(argResults!['seed'] as String);
    final floorPrune = argResults!['floor-prune'] as bool;

    final specFile = File(specPath);
    if (!specFile.existsSync()) {
      stderr.writeln('Spec file not found: $specPath');
      return ExitCode.noInput.code;
    }

    final spec = LevelSpec.decode(specFile.readAsStringSync());
    stdout.writeln(
      'Generating $count level(s) for spec "${spec.id}" (${spec.width}x${spec.height}, '
      'steps [${spec.minMacroSteps}..${spec.maxMacroSteps}], workers=$workers)...',
    );

    final sw = Stopwatch()..start();
    final generated = await LevelGenerator.generate(
      spec,
      options: GeneratorOptions(
        count: count,
        workers: workers,
        maxIterationsPerWorker: iterations,
        baseSeed: seed,
        pruneDeadFloorAlcoves: floorPrune,
      ),
    );
    sw.stop();

    if (generated.isEmpty) {
      stderr.writeln(
        'No verified levels found within $iterations iterations x $workers worker(s) '
        '(${sw.elapsedMilliseconds} ms). Try increasing --iterations or --workers.',
      );
      return ExitCode.unavailable.code;
    }

    Directory? outDirectory;
    if (outDir != null) {
      outDirectory = Directory(outDir)..createSync(recursive: true);
    }

    for (var i = 0; i < generated.length; i++) {
      final item = generated[i];
      stdout.writeln('');
      stdout.writeln(
        '=== [${i + 1}/${generated.length}] ${item.level.id} | L*=${item.report.optimalSteps} '
        '| pruned=${item.pruneResult.totalPruned} '
        '(W:${item.pruneResult.windowsPruned}, I:${item.pruneResult.barriersPruned}, '
        'F:${item.pruneResult.floorsPruned}) | attempts=${item.attempts} ===',
      );
      stdout.write(formatLevelAscii(item.level));
      for (final action in item.report.pass1Result.actions) {
        stdout.writeln('  -> $action');
      }

      if (outDirectory != null) {
        final outFile = File(
          '${outDirectory.path}${Platform.pathSeparator}${spec.id}_${i + 1}.json',
        );
        outFile.writeAsStringSync(LevelCodec.encodePretty(item.level));
        stdout.writeln('Saved: ${outFile.path}');
      }
    }

    stdout.writeln(
      '\nDone: ${generated.length}/$count verified level(s) in ${sw.elapsedMilliseconds} ms.',
    );
    return ExitCode.success.code;
  }
}

final class VerifyCommand extends Command<int> {
  VerifyCommand() {
    argParser
      ..addOption('level',
          abbr: 'l', mandatory: true, help: 'Path to level JSON file.')
      ..addOption('spec',
          abbr: 's',
          help:
              'Optional LevelSpec JSON file (defaults to all_entities_mandatory).');
  }

  @override
  final String name = 'verify';

  @override
  final String description =
      'Run Pass 1 optimal BFS and Pass 2 Necessity Verification on a level JSON file.';

  @override
  Future<int> run() async {
    final levelPath = argResults!['level'] as String;
    final specPath = argResults!['spec'] as String?;

    final levelFile = File(levelPath);
    if (!levelFile.existsSync()) {
      stderr.writeln('Level file not found: $levelPath');
      return ExitCode.noInput.code;
    }

    final level = LevelCodec.decode(levelFile.readAsStringSync());
    final spec = specPath != null
        ? LevelSpec.decode(File(specPath).readAsStringSync())
        : LevelSpec(
            id: level.id,
            width: level.width,
            height: level.height,
            minMacroSteps: 2,
            maxMacroSteps: 20,
          );

    final report = NecessityVerifier.verify(level, spec);
    stdout.writeln('Level: ${level.id} (${level.width}x${level.height})');
    stdout.write(formatLevelAscii(level));
    stdout.writeln(
      'Result: ${report.passed ? 'PASSED' : 'FAILED'} '
      '(${report.passedCount}/${report.totalChecks} checks, L*=${report.optimalSteps})',
    );
    for (final c in report.checks) {
      stdout.writeln('  $c');
    }
    if (report.solvable) {
      stdout.writeln('Optimal Macro Trace:');
      for (final a in report.pass1Result.actions) {
        stdout.writeln('  -> $a');
      }
    }
    return report.passed ? ExitCode.success.code : 1;
  }
}

final class PruneCommand extends Command<int> {
  PruneCommand() {
    argParser
      ..addOption('level',
          abbr: 'l', mandatory: true, help: 'Path to level JSON file.')
      ..addOption('spec',
          abbr: 's', mandatory: true, help: 'Path to LevelSpec JSON file.')
      ..addOption('out',
          abbr: 'o',
          help:
              'Output path for pruned level JSON (defaults to overwriting --level).')
      ..addFlag('floor-prune',
          defaultsTo: true,
          help: 'Fill dead peripheral floor alcoves into walls.');
  }

  @override
  final String name = 'prune';

  @override
  final String description =
      'Strip redundant windows, barriers, and dead floor alcoves while preserving L* and necessity checks.';

  @override
  Future<int> run() async {
    final levelPath = argResults!['level'] as String;
    final specPath = argResults!['spec'] as String;
    final outPath = (argResults!['out'] as String?) ?? levelPath;
    final floorPrune = argResults!['floor-prune'] as bool;

    final level = LevelCodec.decode(File(levelPath).readAsStringSync());
    final spec = LevelSpec.decode(File(specPath).readAsStringSync());

    final result = ClutterPruner.prune(
      level,
      spec,
      pruneDeadFloorAlcoves: floorPrune,
    );
    if (!result.report.passed) {
      stderr.writeln('Level failed verification prior to pruning.');
      for (final f in result.report.failures) {
        stderr.writeln('  $f');
      }
      return 1;
    }

    File(outPath).writeAsStringSync(LevelCodec.encodePretty(result.level));
    stdout.writeln(
      'Pruned ${result.totalPruned} clutter items '
      '(W:${result.windowsPruned}, I:${result.barriersPruned}, '
      'F:${result.floorsPruned}, E:${result.entitiesPruned}); '
      'L*=${result.report.optimalSteps} preserved. Wrote: $outPath',
    );
    return ExitCode.success.code;
  }
}
