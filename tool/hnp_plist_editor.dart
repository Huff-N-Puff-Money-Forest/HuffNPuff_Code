import 'dart:convert';
import 'dart:typed_data';

import 'package:propertylistserialization/propertylistserialization.dart';
import 'package:xml/xml.dart';

const FormatException _subsecondDateErr = FormatException(
  'Binary Info.plist contains fractional date seconds that would be truncated.',
);

/// Rewrites managed Huff N Puff keys in Info.plist while keeping other keys intact.
Uint8List patchHnpInfoPlist(
  Uint8List sourceBytes, {
  required String metaAppId,
  required String metaClientToken,
  required String patchEndpoint,
  required String metaDisplayName,
}) {
  try {
    final isBinary =
        sourceBytes.length >= 8 &&
        ascii.decode(sourceBytes.sublist(0, 6), allowInvalid: true) == 'bplist';
    final xmlText = isBinary ? null : utf8.decode(sourceBytes);
    final xmlDoc = xmlText == null ? null : XmlDocument.parse(xmlText);
    final originalMap =
        (isBinary
                ? PropertyListSerialization.propertyListWithData(
                    ByteData.sublistView(sourceBytes),
                  )
                : _decodeXmlNode(xmlDoc!.rootElement.childElements.single))
            as Map<String, Object>;

    final nextMap = Map<String, Object>.of(originalMap);
    if (metaAppId.isNotEmpty) {
      _syncFbUrlScheme(nextMap, metaAppId);
      nextMap['FacebookAppID'] = metaAppId;
    }
    if (metaClientToken.isNotEmpty) {
      nextMap['FacebookClientToken'] = metaClientToken;
    }
    final displayCandidates = <Object?>[
      metaDisplayName,
      originalMap['FacebookDisplayName'],
      originalMap['CFBundleDisplayName'],
      originalMap['CFBundleName'],
    ];
    nextMap['FacebookDisplayName'] = displayCandidates
        .whereType<String>()
        .firstWhere(
          (candidate) => candidate.isNotEmpty,
          orElse: () => originalMap['CFBundleName'] as String,
        );
    if (patchEndpoint.isEmpty) {
      nextMap.remove('HnpPatchEndpoint');
    } else {
      nextMap['HnpPatchEndpoint'] = patchEndpoint;
    }
    nextMap.remove('PlatformPatchURL');
    nextMap.remove('PlatformPatchSHA256');

    if (originalMap.length == nextMap.length &&
        nextMap.entries.every((e) => originalMap[e.key] == e.value)) {
      return sourceBytes;
    }
    if (xmlDoc == null) {
      _guardBinaryFractionalDates(sourceBytes);
      return Uint8List.sublistView(
        PropertyListSerialization.dataWithPropertyList(nextMap),
      );
    }
    _applyXmlDictDiff(
      xmlDoc.rootElement.childElements.single,
      originalMap,
      nextMap,
    );
    final serialized = xmlDoc.toXmlString().replaceAll('\r\n', '\n');
    return utf8.encode(
      xmlText!.contains('\r\n')
          ? serialized.replaceAll('\n', '\r\n')
          : serialized,
    );
  } catch (error) {
    if (identical(error, _subsecondDateErr)) rethrow;
    throw const FormatException(
      'Failed to patch Info.plist. Verify XML structure, bundle name, and URL schemes.',
    );
  }
}

void _guardBinaryFractionalDates(Uint8List raw) {
  final view = ByteData.sublistView(raw);
  final trailerOffset = view.lengthInBytes - 32;
  final offsetSize = view.getUint8(trailerOffset + 6);
  final objectCount = view.getUint64(trailerOffset + 8);
  var tablePos = view.getUint64(trailerOffset + 24);
  for (var i = 0; i < objectCount; i++) {
    var objOffset = 0;
    for (var b = 0; b < offsetSize; b++) {
      objOffset = (objOffset << 8) | view.getUint8(tablePos++);
    }
    if (view.getUint8(objOffset) != 0x33) continue;
    final secs = view.getFloat64(objOffset + 1);
    if (secs != secs.truncateToDouble()) throw _subsecondDateErr;
  }
}

void _syncFbUrlScheme(Map<String, Object> dict, String appId) {
  final targetScheme = 'fb$appId';
  final previousId = dict['FacebookAppID'];
  final owned = <Object>{
    targetScheme,
    if (previousId != null && previousId != '') 'fb$previousId',
  };
  final existingTypes = dict['CFBundleURLTypes'] as List? ?? <Object>[];
  final updatedTypes = <Object>[];
  var inserted = false;
  var mutated = false;

  for (final item in existingTypes.cast<Map<String, Object>>()) {
    final schemes = item['CFBundleURLSchemes'] as List? ?? <Object>[];
    final kept = <Object>[];
    for (final scheme in schemes.cast<Object>()) {
      if (!owned.contains(scheme)) {
        kept.add(scheme);
      } else if (!inserted) {
        kept.add(targetScheme);
        inserted = true;
      }
    }
    final unchanged =
        kept.length == schemes.length &&
        kept.indexed.every((pair) => pair.$2 == schemes[pair.$1]);
    if (unchanged) {
      updatedTypes.add(item);
    } else {
      mutated = true;
      if (kept.isNotEmpty) {
        updatedTypes.add(<String, Object>{...item, 'CFBundleURLSchemes': kept});
      }
    }
  }
  if (!inserted) {
    updatedTypes.add(<String, Object>{
      'CFBundleURLSchemes': <Object>[targetScheme],
    });
  }
  if (!inserted || mutated) {
    dict['CFBundleURLTypes'] = updatedTypes;
  }
}

Object _decodeXmlNode(XmlElement node) {
  switch (node.name.local) {
    case 'string':
      return node.innerText;
    case 'integer':
      return int.parse(node.innerText.trim());
    case 'dict':
      final map = <String, Object>{};
      final it = node.childElements.iterator;
      while (it.moveNext()) {
        final keyEl = it.current;
        if (keyEl.name.local != 'key' || !it.moveNext()) {
          throw const FormatException('Invalid plist <dict> entry');
        }
        map[keyEl.innerText] = _decodeXmlNode(it.current);
      }
      return map;
    case 'array':
      return node.childElements.map(_decodeXmlNode).toList();
    default:
      return node;
  }
}

XmlElement _makeXmlTag(String tag, [Iterable<XmlNode> children = const []]) =>
    XmlElement(XmlName(tag), <XmlAttribute>[], children);

XmlElement _encodeXmlNode(Object value) => switch (value) {
  String() => _makeXmlTag('string', <XmlNode>[XmlText(value)]),
  int() => _makeXmlTag('integer', <XmlNode>[XmlText(value.toString())]),
  List() => _makeXmlTag('array', value.cast<Object>().map(_encodeXmlNode)),
  Map<String, Object>() => _makeXmlTag('dict', <XmlNode>[
    for (final e in value.entries) ...<XmlNode>[
      _makeXmlTag('key', <XmlNode>[XmlText(e.key)]),
      _encodeXmlNode(e.value),
    ],
  ]),
  XmlElement() => value.copy(),
  _ => throw const FormatException('Unsupported plist value type'),
};

void _applyXmlDictDiff(
  XmlElement dictEl,
  Map<String, Object> before,
  Map<String, Object> after,
) {
  final keyNodes = <String, XmlElement>{
    for (final k in dictEl.findElements('key')) k.innerText: k,
  };
  for (final removed in before.keys.where((k) => !after.containsKey(k))) {
    final kNode = keyNodes[removed]!;
    final vNode = kNode.nextElementSibling!;
    for (final target in <XmlElement>[kNode, vNode]) {
      final prev = target.previousSibling;
      if (prev is XmlText && prev.value.trim().isEmpty) prev.remove();
      target.remove();
    }
  }
  for (final entry in after.entries) {
    if (before[entry.key] == entry.value) continue;
    final formatted = _encodeXmlNode(entry.value).toXmlString(
      pretty: true,
      level: 1,
      indent: '\t',
      preserveWhitespace: (n) => n is XmlElement && n.childElements.isEmpty,
    );
    final newVal = XmlDocument.parse(formatted).rootElement.copy();
    final existingKey = keyNodes[entry.key];
    if (existingKey != null) {
      existingKey.nextElementSibling!.replace(newVal);
    } else {
      final kids = dictEl.children;
      final tail = kids.isEmpty ? null : kids.last;
      final insertAt = tail is XmlText && tail.value.trim().isEmpty
          ? kids.length - 1
          : kids.length;
      kids.insertAll(insertAt, <XmlNode>[
        XmlText('\n\t'),
        _makeXmlTag('key', <XmlNode>[XmlText(entry.key)]),
        XmlText('\n\t'),
        newVal,
      ]);
    }
  }
}
