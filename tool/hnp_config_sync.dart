import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

import 'hnp_atomic_fs.dart';
import 'hnp_plist_editor.dart';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    stderr.writeln('Usage: dart run tool/hnp_config_sync.dart');
    exitCode = 64;
    return;
  }
  try {
    await applyHnpSettings(File.fromUri(Platform.script).parent.parent);
  } catch (error) {
    stderr.writeln('Huff N Puff config sync failed ($error)');
    exitCode = 1;
  }
}

Future<void> applyHnpSettings(Directory root) =>
    runWithHnpLock(root, () async {
      final staged = stageHnpConfig(root, loadHnpSettings(root));
      commitAtomicFileSet(staged.files);
      stdout.writeln(
        'Synced ios/Runner/Info.plist and evc_remote/entry.dart (EVC build skipped).',
      );
    });

typedef HnpBuildSettings = ({
  String metaAppId,
  String metaClientToken,
  String metaDisplayName,
  String? apiBaseUrl,
  String? channelCode,
  Uri? patchBundleUri,
});

HnpBuildSettings loadHnpSettings(Directory root) {
  final settingsFile = File.fromUri(
    root.absolute.uri.resolve('tool/hnp_settings.json'),
  );
  final Object? decoded;
  try {
    decoded = jsonDecode(settingsFile.readAsStringSync());
  } on FormatException catch (err) {
    throw FormatException(
      'Invalid JSON in tool/hnp_settings.json',
      null,
      err.offset,
    );
  }
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('tool/hnp_settings.json must be a JSON object');
  }
  final map = decoded;
  String readStr(String name, {bool optional = false}) {
    final val = map.containsKey(name) ? map[name] : (optional ? '' : null);
    if (val is! String) throw FormatException('$name must be a string');
    return val.trim();
  }

  final metaAppId = readStr('MetaAppId', optional: true);
  if (metaAppId.isNotEmpty && !RegExp(r'^[0-9]+$').hasMatch(metaAppId)) {
    throw const FormatException('MetaAppId must be numeric');
  }
  final apiBase = map.containsKey('ApiBaseUrl') ? readStr('ApiBaseUrl') : null;
  if (apiBase != null && apiBase.isNotEmpty) {
    final uri = _parseHttpEndpoint(apiBase, 'ApiBaseUrl');
    if (uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) {
      throw const FormatException(
        'ApiBaseUrl must contain only scheme, host, optional port, and path',
      );
    }
  }
  final channel = map.containsKey('ChannelCode')
      ? readStr('ChannelCode')
      : null;
  final patchStr = readStr('PatchBundleUrl');
  final patchUri = patchStr.isEmpty
      ? null
      : _parseHttpEndpoint(patchStr, 'PatchBundleUrl');

  return (
    metaAppId: metaAppId,
    metaClientToken: readStr('MetaClientToken', optional: true),
    metaDisplayName: readStr('MetaDisplayName', optional: true),
    apiBaseUrl: apiBase?.replaceFirst(RegExp(r'/+$'), ''),
    channelCode: channel,
    patchBundleUri: patchUri,
  );
}

({String remoteEntrySource, Map<File, List<int>> files}) stageHnpConfig(
  Directory root,
  HnpBuildSettings settings,
) {
  final base = root.absolute.uri;
  final plistFile = File.fromUri(base.resolve('ios/Runner/Info.plist'));
  final plistBytes = patchHnpInfoPlist(
    plistFile.readAsBytesSync(),
    metaAppId: settings.metaAppId,
    metaClientToken: settings.metaClientToken,
    patchEndpoint: settings.patchBundleUri?.toString() ?? '',
    metaDisplayName: settings.metaDisplayName,
  );
  final entryFile = File.fromUri(base.resolve('evc_remote/entry.dart'));
  final beforeSrc = entryFile.readAsStringSync();
  final afterSrc = rewriteRemoteEntryConsts(
    beforeSrc,
    apiBaseUrl: settings.apiBaseUrl,
    channelCode: settings.channelCode,
  );
  return (
    remoteEntrySource: afterSrc,
    files: <File, List<int>>{
      plistFile: plistBytes,
      if (afterSrc != beforeSrc) entryFile: utf8.encode(afterSrc),
    },
  );
}

Uri _parseHttpEndpoint(String raw, String fieldName) {
  try {
    final uri = Uri.parse(raw);
    if ((uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        !RegExp(r'[\s\\]').hasMatch(raw) &&
        uri.port > 0 &&
        uri.port <= 65535) {
      return uri;
    }
  } on FormatException {
    // Throw sanitized message below.
  }
  throw FormatException('$fieldName must be a valid HTTP or HTTPS URL');
}

String rewriteRemoteEntryConsts(
  String source, {
  String? apiBaseUrl,
  String? channelCode,
}) {
  final replacements = <String, String>{
    '_remoteApiBase': ?apiBaseUrl,
    '_distributionTag': ?channelCode,
  };
  if (replacements.isEmpty) return source;

  final unit = parseString(content: source, path: 'entry.dart').unit;
  final patches = <({Expression literal, String value})>[];
  for (final decl
      in unit.declarations.whereType<TopLevelVariableDeclaration>()) {
    for (final v in decl.variables.variables) {
      final varName = v.name.lexeme;
      final nextVal = replacements.remove(varName);
      if (nextVal == null) continue;
      final init = v.initializer;
      if (!decl.variables.isConst || init is! StringLiteral) {
        throw FormatException(
          '$varName must be a top-level const String in evc_remote/entry.dart',
        );
      }
      if (init.stringValue != nextVal) {
        patches.add((literal: init, value: nextVal));
      }
    }
  }
  if (replacements.isNotEmpty) {
    throw FormatException(
      'Missing ${replacements.keys.join(', ')} in evc_remote/entry.dart',
    );
  }
  var out = source;
  for (final p in patches.reversed) {
    final literal = jsonEncode(p.value).replaceAll(r'$', r'\$');
    out = out.replaceRange(p.literal.offset, p.literal.end, literal);
  }
  return out;
}
