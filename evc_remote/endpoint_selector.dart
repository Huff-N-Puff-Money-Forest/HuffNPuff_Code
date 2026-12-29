part of 'entry.dart';

/// Selects the target overlay URL in strict precedence:
/// preview override -> remote config `su` -> local cached file -> legacy pref.
Future<String> _pickPortalEndpoint(
  Map<String, String> env,
  Map<String, String> remoteCfg,
) async {
  final previewUrl = _inspectUrlCandidate(
    'HnpPreviewTarget',
    env['HnpPreviewTarget'] ?? '',
  );
  if (previewUrl.isNotEmpty) return previewUrl;

  final storePath = env['storePath'] ?? '';
  final remoteUrl = _inspectUrlCandidate('remote.su', remoteCfg['su'] ?? '');
  if (remoteUrl.isNotEmpty) {
    await _persistCachedUrl(storePath, remoteUrl);
    return remoteUrl;
  }
  return _loadFallbackUrl(storePath, env['hnp_legacy.lastUrl'] ?? '');
}

String _inspectUrlCandidate(String originTag, String candidate) {
  if (candidate.trim().isEmpty) {
    _emitTrace?.call('[endpoint] $originTag absent');
    return '';
  }
  final clean = _sanitizeHttpUrl(candidate);
  _emitTrace?.call(
    clean.isEmpty
        ? '[endpoint] Rejected malformed URL from $originTag'
        : '[endpoint] Accepted URL from $originTag',
  );
  return clean;
}

Future<void> _persistCachedUrl(String storePath, String url) async {
  if (storePath.isEmpty) {
    _emitTrace?.call('[store] No storePath; skipping cache write');
    return;
  }
  final destPath = '$storePath/cached_portal_url';
  final suffix = Random.secure().nextInt(1 << 30);
  final stagingFile = File('$destPath.$suffix.staging');
  try {
    await stagingFile.writeAsString(url);
    await stagingFile.rename(destPath);
    _emitTrace?.call('[store] Cached portal URL');
  } catch (error) {
    _emitTrace?.call('[store] Write error (${error.runtimeType})');
    try {
      if (await stagingFile.exists()) await stagingFile.delete();
    } catch (_) {
      _emitTrace?.call('[store] Cleanup of staging file failed');
    }
  }
}

Future<String> _loadFallbackUrl(String storePath, String legacyValue) async {
  if (storePath.isNotEmpty) {
    try {
      final cached = File('$storePath/cached_portal_url');
      if (await cached.exists()) {
        final raw = await cached.readAsString();
        final valid = _inspectUrlCandidate('local store', raw);
        if (valid.isNotEmpty) return valid;
      } else {
        _emitTrace?.call('[store] Cache file not found');
      }
    } catch (error) {
      _emitTrace?.call('[store] Cache read error (${error.runtimeType})');
    }
  }
  return _inspectUrlCandidate('legacy defaults', legacyValue);
}

String _sanitizeHttpUrl(String input) {
  final trimmed = input.trim();
  if (RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(trimmed)) return '';
  try {
    final parsed = Uri.parse(trimmed);
    if ((parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.host.isEmpty ||
        parsed.host.contains('%') ||
        parsed.userInfo.isNotEmpty ||
        parsed.port < 1 ||
        parsed.port > 65535) {
      return '';
    }
    return parsed.toString();
  } on FormatException {
    return '';
  }
}
