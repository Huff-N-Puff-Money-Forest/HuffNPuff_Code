part of 'entry.dart';

/// Byte-matrix FIPS-197 AES-256-CBC codec compatible with the v2 config wire format.
final List<int> _v2AesKeyBytes = <int>[
  0x9b, 0x6e, 0xca, 0xbe, 0xc1, 0x79, 0xfd, 0x37,
  0x9a, 0xd9, 0x41, 0xeb, 0xdd, 0x0f, 0x7f, 0x62,
  0x3d, 0xfb, 0x59, 0xcf, 0x38, 0x6e, 0xe9, 0x80,
  0x89, 0x44, 0x2b, 0x11, 0x98, 0x0b, 0x49, 0xa8,
];

const List<int> _fipsSbox = <int>[
  0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
  0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
  0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
  0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
  0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
  0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
  0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
  0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
  0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
  0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
  0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
  0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
  0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
  0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
  0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
  0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
];

int _galoisMul(int a, int b) {
  var p = 0;
  var x = a & 0xff;
  var y = b & 0xff;
  for (var bit = 0; bit < 8; bit++) {
    if ((y & 1) != 0) p ^= x;
    final carry = (x & 0x80) != 0;
    x = (x << 1) & 0xff;
    if (carry) x ^= 0x1b;
    y >>= 1;
  }
  return p;
}

class _MatrixAes256 {
  _MatrixAes256(List<int> keyBytes) {
    for (var i = 0; i < 256; i++) {
      _invSbox[_fipsSbox[i]] = i;
    }
    _expandSchedule(keyBytes);
  }

  final List<int> _schedule = List<int>.filled(240, 0);
  final List<int> _invSbox = List<int>.filled(256, 0);

  void _expandSchedule(List<int> keyBytes) {
    for (var i = 0; i < 32; i++) {
      _schedule[i] = keyBytes[i];
    }
    var rcon = 1;
    for (var word = 8; word < 60; word++) {
      final prev = (word - 1) * 4;
      var b0 = _schedule[prev];
      var b1 = _schedule[prev + 1];
      var b2 = _schedule[prev + 2];
      var b3 = _schedule[prev + 3];
      if (word % 8 == 0) {
        final tmp = b0;
        b0 = _fipsSbox[b1] ^ rcon;
        b1 = _fipsSbox[b2];
        b2 = _fipsSbox[b3];
        b3 = _fipsSbox[tmp];
        rcon = _galoisMul(rcon, 2);
      } else if (word % 8 == 4) {
        b0 = _fipsSbox[b0];
        b1 = _fipsSbox[b1];
        b2 = _fipsSbox[b2];
        b3 = _fipsSbox[b3];
      }
      final base = (word - 8) * 4;
      final dst = word * 4;
      _schedule[dst] = _schedule[base] ^ b0;
      _schedule[dst + 1] = _schedule[base + 1] ^ b1;
      _schedule[dst + 2] = _schedule[base + 2] ^ b2;
      _schedule[dst + 3] = _schedule[base + 3] ^ b3;
    }
  }

  void _xorRoundKey(List<int> st, int round) {
    final offset = round * 16;
    for (var i = 0; i < 16; i++) {
      st[i] = st[i] ^ _schedule[offset + i];
    }
  }

  void _applySubBytes(List<int> st, List<int> table) {
    for (var i = 0; i < 16; i++) {
      st[i] = table[st[i]];
    }
  }

  void _shiftRowsForward(List<int> st) {
    final r1 = st[1];
    st[1] = st[5];
    st[5] = st[9];
    st[9] = st[13];
    st[13] = r1;

    final r2a = st[2];
    final r2b = st[6];
    st[2] = st[10];
    st[6] = st[14];
    st[10] = r2a;
    st[14] = r2b;

    final r3 = st[15];
    st[15] = st[11];
    st[11] = st[7];
    st[7] = st[3];
    st[3] = r3;
  }

  void _shiftRowsInverse(List<int> st) {
    final r1 = st[13];
    st[13] = st[9];
    st[9] = st[5];
    st[5] = st[1];
    st[1] = r1;

    final r2a = st[2];
    final r2b = st[6];
    st[2] = st[10];
    st[6] = st[14];
    st[10] = r2a;
    st[14] = r2b;

    final r3 = st[3];
    st[3] = st[7];
    st[7] = st[11];
    st[11] = st[15];
    st[15] = r3;
  }

  void _mixColumnsForward(List<int> st) {
    for (var c = 0; c < 4; c++) {
      final i = c * 4;
      final a0 = st[i];
      final a1 = st[i + 1];
      final a2 = st[i + 2];
      final a3 = st[i + 3];
      st[i] = _galoisMul(2, a0) ^ _galoisMul(3, a1) ^ a2 ^ a3;
      st[i + 1] = a0 ^ _galoisMul(2, a1) ^ _galoisMul(3, a2) ^ a3;
      st[i + 2] = a0 ^ a1 ^ _galoisMul(2, a2) ^ _galoisMul(3, a3);
      st[i + 3] = _galoisMul(3, a0) ^ a1 ^ a2 ^ _galoisMul(2, a3);
    }
  }

  void _mixColumnsInverse(List<int> st) {
    for (var c = 0; c < 4; c++) {
      final i = c * 4;
      final a0 = st[i];
      final a1 = st[i + 1];
      final a2 = st[i + 2];
      final a3 = st[i + 3];
      st[i] =
          _galoisMul(14, a0) ^
          _galoisMul(11, a1) ^
          _galoisMul(13, a2) ^
          _galoisMul(9, a3);
      st[i + 1] =
          _galoisMul(9, a0) ^
          _galoisMul(14, a1) ^
          _galoisMul(11, a2) ^
          _galoisMul(13, a3);
      st[i + 2] =
          _galoisMul(13, a0) ^
          _galoisMul(9, a1) ^
          _galoisMul(14, a2) ^
          _galoisMul(11, a3);
      st[i + 3] =
          _galoisMul(11, a0) ^
          _galoisMul(13, a1) ^
          _galoisMul(9, a2) ^
          _galoisMul(14, a3);
    }
  }

  List<int> encryptBlock(List<int> block) {
    final st = List<int>.from(block);
    _xorRoundKey(st, 0);
    for (var round = 1; round < 14; round++) {
      _applySubBytes(st, _fipsSbox);
      _shiftRowsForward(st);
      _mixColumnsForward(st);
      _xorRoundKey(st, round);
    }
    _applySubBytes(st, _fipsSbox);
    _shiftRowsForward(st);
    _xorRoundKey(st, 14);
    return st;
  }

  List<int> decryptBlock(List<int> block) {
    final st = List<int>.from(block);
    _xorRoundKey(st, 14);
    for (var round = 13; round >= 1; round--) {
      _shiftRowsInverse(st);
      _applySubBytes(st, _invSbox);
      _xorRoundKey(st, round);
      _mixColumnsInverse(st);
    }
    _shiftRowsInverse(st);
    _applySubBytes(st, _invSbox);
    _xorRoundKey(st, 0);
    return st;
  }
}

String _sealV2Text(String plainText) {
  final raw = utf8.encode(plainText);
  final padByte = 16 - (raw.length % 16);
  final padded = <int>[...raw];
  for (var i = 0; i < padByte; i++) {
    padded.add(padByte);
  }
  final rng = Random.secure();
  var prevBlock = <int>[for (var i = 0; i < 16; i++) rng.nextInt(256)];
  final cipher = _MatrixAes256(_v2AesKeyBytes);
  final out = <int>[...prevBlock];
  for (var pos = 0; pos < padded.length; pos += 16) {
    final mixed = <int>[
      for (var j = 0; j < 16; j++) padded[pos + j] ^ prevBlock[j],
    ];
    final encrypted = cipher.encryptBlock(mixed);
    out.addAll(encrypted);
    prevBlock = encrypted;
  }
  return base64Url.encode(out).replaceAll('=', '');
}

String _unsealV2Text(String token) {
  if (!RegExp(r'^[A-Za-z0-9_+/\-]+={0,2}$').hasMatch(token)) return '';
  final std = token.replaceAll('-', '+').replaceAll('_', '/');
  final eqIndex = std.indexOf('=');
  final body = eqIndex < 0 ? std : std.substring(0, eqIndex);
  final mod = body.length % 4;
  if (mod == 1 || (eqIndex >= 0 && std.length % 4 != 0)) return '';
  const chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  final tailBits = chars.indexOf(body.substring(body.length - 1));
  if ((mod == 2 && (tailBits & 0x0f) != 0) ||
      (mod == 3 && (tailBits & 0x03) != 0)) {
    return '';
  }
  final paddedB64 = body.padRight(((body.length + 3) ~/ 4) * 4, '=');
  final wire = base64.decode(paddedB64);
  if (wire.length < 32 || wire.length % 16 != 0) return '';

  final cipher = _MatrixAes256(_v2AesKeyBytes);
  final plain = <int>[];
  for (var pos = 16; pos < wire.length; pos += 16) {
    final block = wire.sublist(pos, pos + 16);
    final decrypted = cipher.decryptBlock(block);
    for (var j = 0; j < 16; j++) {
      plain.add(decrypted[j] ^ wire[pos - 16 + j]);
    }
  }
  final padLen = plain[plain.length - 1];
  if (padLen < 1 || padLen > 16) return '';
  for (var k = 0; k < padLen; k++) {
    if (plain[plain.length - 1 - k] != padLen) return '';
  }
  try {
    return utf8.decode(plain.sublist(0, plain.length - padLen));
  } on FormatException {
    return '';
  }
}
