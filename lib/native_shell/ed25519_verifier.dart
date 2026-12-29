import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Validates trailing 64-byte Ed25519 signatures on distributed EVC archives.
final class ForestPatchVerifier {
  const ForestPatchVerifier({this.overrideKeyBase64});

  static const int _tailSignatureBytes = 64;

  static const List<int> _embeddedPubKeyBytes = <int>[
    0x68, 0xcb, 0x77, 0xae, 0xd2, 0x27, 0x9a, 0x98,
    0xe1, 0x46, 0xab, 0xa2, 0x14, 0xaa, 0xaa, 0x55,
    0x8b, 0xc2, 0x00, 0x69, 0x3d, 0x2b, 0xbb, 0x93,
    0x29, 0xb5, 0xb8, 0xa7, 0xc6, 0xd8, 0x34, 0x1f,
  ];

  static String get defaultKeyBase64 => base64Encode(_embeddedPubKeyBytes);

  final String? overrideKeyBase64;

  List<int> _resolveKeyBytes() {
    final override = overrideKeyBase64;
    if (override == null) return _embeddedPubKeyBytes;
    return base64Decode(override);
  }

  Future<Uint8List> unwrapSignedBundle(Uint8List rawEnvelope) async {
    if (rawEnvelope.length <= _tailSignatureBytes) {
      throw const FormatException('Envelope too short to contain EVC + sig');
    }
    final splitAt = rawEnvelope.length - _tailSignatureBytes;
    final body = Uint8List.sublistView(rawEnvelope, 0, splitAt);
    final trailingSig = Uint8List.sublistView(rawEnvelope, splitAt);
    final verificationKey = SimplePublicKey(
      _resolveKeyBytes(),
      type: KeyPairType.ed25519,
    );
    final valid = await Ed25519().verify(
      body,
      signature: Signature(trailingSig, publicKey: verificationKey),
    );
    if (!valid) {
      throw const FormatException('Ed25519 signature verification rejected');
    }
    return body;
  }
}
