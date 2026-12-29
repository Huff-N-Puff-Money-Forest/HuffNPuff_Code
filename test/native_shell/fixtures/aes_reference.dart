import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// Independent PointyCastle AES-256-CBC helper for testing EVC codec parity.
abstract final class ReferenceAes256 {
  static final Random _rng = Random.secure();

  static Uint8List _run(
    String passphrase,
    bool encrypt,
    Uint8List input,
    Uint8List iv,
  ) {
    final key = KeyParameter(
      Uint8List.fromList(sha256.convert(utf8.encode(passphrase)).bytes),
    );
    final engine = PaddedBlockCipherImpl(
      PKCS7Padding(),
      CBCBlockCipher(AESEngine()),
    );
    engine.init(
      encrypt,
      PaddedBlockCipherParameters(ParametersWithIV(key, iv), null),
    );
    return engine.process(input);
  }

  static String encryptText(String passphrase, String plain) {
    final iv = Uint8List.fromList(
      List<int>.generate(16, (_) => _rng.nextInt(256)),
    );
    final body = _run(passphrase, true, utf8.encode(plain), iv);
    return base64Url.encode(<int>[...iv, ...body]).replaceAll('=', '');
  }

  static String decryptText(String passphrase, String encoded) {
    final bytes = base64Url.decode(base64Url.normalize(encoded));
    if (bytes.length < 32 || bytes.length % 16 != 0) {
      throw const FormatException('Invalid ciphertext size');
    }
    return utf8.decode(
      _run(
        passphrase,
        false,
        Uint8List.sublistView(bytes, 16),
        Uint8List.sublistView(bytes, 0, 16),
      ),
    );
  }
}
