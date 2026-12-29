import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dart_eval/dart_eval.dart' show Compiler, Program;
import 'package:huff_n_puff/native_shell/ed25519_verifier.dart';
import 'package:huff_n_puff/native_shell/hnp_evc_spec.dart';

import 'hnp_atomic_fs.dart';
import 'hnp_config_sync.dart' show loadHnpSettings, stageHnpConfig;

enum HnpBundleTarget {
  stub('evc_stub', 'hnp_stub.evc'),
  remote('evc_remote', 'hnp_remote.evc');

  const HnpBundleTarget(this.sourceDir, this.outputName);
  final String sourceDir;
  final String outputName;
}

Future<void> main(List<String> args) async {
  if (args.any((a) => !const <String>{'--remote-only', '--sign'}.contains(a))) {
    stderr.writeln(
      'Usage: dart run tool/hnp_evc_builder.dart [--remote-only] [--sign]',
    );
    exitCode = 64;
    return;
  }
  try {
    await compileHnpBundles(
      File.fromUri(Platform.script).parent.parent,
      remoteOnly: args.contains('--remote-only'),
      signOutput: args.contains('--sign'),
    );
  } catch (error) {
    stderr.writeln('Huff N Puff EVC build failed ($error)');
    exitCode = 1;
  }
}

Future<void> compileHnpBundles(
  Directory root, {
  bool syncFirst = false,
  bool remoteOnly = false,
  bool signOutput = false,
}) => runWithHnpLock(root, () async {
  final base = root.absolute.uri;
  final settings = loadHnpSettings(root);
  final staged = syncFirst ? stageHnpConfig(root, settings) : null;
  final keyPair = signOutput || settings.patchBundleUri?.scheme == 'http'
      ? await _loadSigningKeyPair()
      : null;

  final pending = <File, List<int>>{};
  for (final target in HnpBundleTarget.values) {
    if (remoteOnly && target != HnpBundleTarget.remote) continue;
    final sources = collectDartSources(
      Directory.fromUri(base.resolve(target.sourceDir)),
    );
    if (target == HnpBundleTarget.remote && staged != null) {
      sources['entry.dart'] = staged.remoteEntrySource.replaceAll('\r\n', '\n');
    }
    final bytecode = compileHnpSources(sources);
    final program = Program.read(Uint8List.fromList(bytecode).buffer);
    final hasEntry = program.typedProgram.exports.any(
      (exp) => exp.library == hnpModuleLib && exp.name == hnpEntryFn,
    );
    if (!hasEntry) {
      throw FormatException(
        'Missing $hnpEntryFn export in ${target.sourceDir}/entry.dart',
      );
    }
    File outFile(String dir) =>
        File.fromUri(base.resolve('build/$dir/${target.outputName}'));
    pending[outFile('hnp_evc')] = bytecode;
    if (keyPair != null) {
      pending[outFile('hnp_signed')] = await signHnpBytecode(bytecode, keyPair);
    }
  }
  commitAtomicFileSet(<File, List<int>>{...?staged?.files, ...pending});
  if (staged != null) {
    stdout.writeln('Updated ios/Runner/Info.plist and evc_remote/entry.dart');
  }
  for (final file in pending.keys) {
    stdout.writeln('Emitted ${file.path}');
  }
});

Future<SimpleKeyPair> _loadSigningKeyPair() async {
  final env = Platform.environment;
  final path =
      env['PLATFORM_PATCH_SIGNING_KEY'] ??
      env['PLATFORM_EVC_SIGNING_KEY'] ??
      (Platform.isWindows
          ? '${env['LOCALAPPDATA']}/ios_flutter/evc-signing/ed25519.seed'
          : '${env['HOME']}/.config/ios_flutter/evc-signing/ed25519.seed');
  final seed = await File(path).readAsBytes();
  if (seed.length != 32) {
    throw const FormatException('Ed25519 signing seed must be 32 bytes');
  }
  final pair = await Ed25519().newKeyPairFromSeed(seed);
  final pub = await pair.extractPublicKey();
  if (base64Encode(pub.bytes) != ForestPatchVerifier.defaultKeyBase64) {
    throw StateError('Signing seed does not match embedded public key');
  }
  return pair;
}

Future<List<int>> signHnpBytecode(
  List<int> rawBytes,
  SimpleKeyPair keyPair,
) async {
  final sig = await Ed25519().sign(rawBytes, keyPair: keyPair);
  return <int>[...rawBytes, ...sig.bytes];
}

Map<String, String> collectDartSources([Directory? folder]) {
  final dir = (folder ?? Directory(HnpBundleTarget.remote.sourceDir)).absolute;
  final files = dir
      .listSync(recursive: true, followLinks: false)
      .whereType<File>();
  return <String, String>{
    for (final f in files)
      if (f.path.endsWith('.dart'))
        Uri.decodeComponent(f.uri.path.substring(dir.uri.path.length)): f
            .readAsStringSync()
            .replaceAll('\r\n', '\n'),
  };
}

List<int> compileHnpSources(Map<String, String> sources) {
  if (!sources.containsKey('entry.dart')) {
    throw const FormatException('Missing entry.dart in EVC sources');
  }
  final compiler = Compiler()..entrypoints.add(hnpModuleLib);
  return compiler.compile(<String, Map<String, String>>{
    hnpModulePkg: sources,
  }).write();
}
