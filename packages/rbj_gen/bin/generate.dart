import 'dart:io';

import 'package:rbj_gen/rbj_gen.dart';

Future<void> main(List<String> args) async {
  exitCode = await runRbjGenCli(['generate', ...args]);
}
