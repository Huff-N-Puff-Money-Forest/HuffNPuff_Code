import 'dart:io';

import 'hnp_evc_builder.dart' show compileHnpBundles;

Future<void> main(List<String> args) async {
  if (args.any((a) => !const <String>{'--sign'}.contains(a))) {
    stderr.writeln('Usage: dart run tool/hnp_ios_prepare.dart [--sign]');
    exitCode = 64;
    return;
  }
  final root = File.fromUri(Platform.script).parent.parent;
  try {
    await compileHnpBundles(
      root,
      syncFirst: true,
      signOutput: args.contains('--sign'),
    );
    stdout.writeln('Huff N Puff iOS plist and EVC bundles are ready.');
  } catch (error) {
    stderr.writeln('iOS preparation failed ($error)');
    exitCode = 1;
  }
}
