import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:propertylistserialization/propertylistserialization.dart';

import '../../tool/hnp_evc_builder.dart';
import '../../tool/hnp_plist_editor.dart';

void main() {
  test('patchHnpInfoPlist updates XML plist and FB URL scheme cleanly', () {
    final plistBytes = File('ios/Runner/Info.plist').readAsBytesSync();
    final updated = patchHnpInfoPlist(
      plistBytes,
      metaAppId: '555666777888',
      metaClientToken: 'token_abc123456',
      patchEndpoint: 'https://cdn.hnp.test/hnp.evc',
      metaDisplayName: 'Huff N Puff',
    );
    final text = utf8.decode(updated);
    expect(text, contains('<key>FacebookAppID</key>'));
    expect(text, contains('<string>555666777888</string>'));
    expect(text, contains('<string>fb555666777888</string>'));
    expect(text, contains('<key>HnpPatchEndpoint</key>'));
    expect(text, contains('<string>https://cdn.hnp.test/hnp.evc</string>'));

    final cleared = patchHnpInfoPlist(
      updated,
      metaAppId: '555666777888',
      metaClientToken: 'token_abc123456',
      patchEndpoint: '',
      metaDisplayName: 'Huff N Puff',
    );
    expect(utf8.decode(cleared), isNot(contains('HnpPatchEndpoint')));
  });

  test('patchHnpInfoPlist updates binary plist and keeps existing keys', () {
    final raw = PropertyListSerialization.dataWithPropertyList(<String, Object>{
      'CFBundleName': 'huff_n_puff',
      'CustomFlag': 'keep',
    });
    final updated = patchHnpInfoPlist(
      Uint8List.sublistView(raw),
      metaAppId: '111222333444',
      metaClientToken: 'tok_binary_1234',
      patchEndpoint: 'https://cdn.hnp.test/bin.evc',
      metaDisplayName: 'Huff N Puff',
    );
    final decoded = PropertyListSerialization.propertyListWithData(
      ByteData.sublistView(updated),
    ) as Map<String, Object>;
    expect(decoded['CustomFlag'], 'keep');
    expect(decoded['FacebookAppID'], '111222333444');
    expect(decoded['HnpPatchEndpoint'], 'https://cdn.hnp.test/bin.evc');
  });

  test('compileHnpBundles builds both stub and remote EVC archives in temp sandbox', () async {
    final tmp = await Directory.systemTemp.createTemp('hnp-build-test-');
    addTearDown(() => tmp.delete(recursive: true));

    void copyTree(String rel) {
      final src = Directory(rel);
      for (final entity in src.listSync(recursive: true)) {
        if (entity is! File) continue;
        final dst = File('${tmp.path}/${entity.path}');
        dst.parent.createSync(recursive: true);
        entity.copySync(dst.path);
      }
    }

    copyTree('evc_stub');
    copyTree('evc_remote');
    File('${tmp.path}/ios/Runner/Info.plist')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(File('ios/Runner/Info.plist').readAsBytesSync());
    File('${tmp.path}/tool/hnp_settings.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode(<String, String>{
          'ApiBaseUrl': 'https://api.hnp.test',
          'ChannelCode': 'ch01',
          'PatchBundleUrl': 'https://cdn.hnp.test/hnp.evc',
          'MetaAppId': '101010101010',
          'MetaClientToken': 'client_tok_987654',
          'MetaDisplayName': 'Huff N Puff',
        }),
      );

    await compileHnpBundles(tmp, syncFirst: true);
    expect(File('${tmp.path}/build/hnp_evc/hnp_stub.evc').existsSync(), isTrue);
    expect(
      File('${tmp.path}/build/hnp_evc/hnp_remote.evc').existsSync(),
      isTrue,
    );
    final syncedEntry = File('${tmp.path}/evc_remote/entry.dart')
        .readAsStringSync();
    expect(syncedEntry, contains('const String _remoteApiBase = "https://api.hnp.test";'));
    expect(syncedEntry, contains('const String _distributionTag = "ch01";'));
  });
}
