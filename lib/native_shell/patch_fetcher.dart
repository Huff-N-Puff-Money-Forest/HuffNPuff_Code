import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Downloads a remote EVC archive with strict size, redirect, and retry bounds.
final class RemoteBundleFetcher {
  RemoteBundleFetcher({
    this.maxTries = 3,
    this.requestLimit = const Duration(seconds: 5),
    this.backoff = const Duration(seconds: 1),
    this.byteCap = 4 * 1024 * 1024,
    this.trace,
  });

  final int maxTries;
  final Duration requestLimit;
  final Duration backoff;
  final int byteCap;
  final void Function(String message)? trace;

  HttpClient? _activeClient;
  bool _aborted = false;

  void abort() {
    _aborted = true;
    _activeClient?.close(force: true);
    _activeClient = null;
  }

  Future<Uint8List?> fetch(Uri endpoint) {
    return _attemptFetch(endpoint, 1);
  }

  Future<Uint8List?> _attemptFetch(Uri endpoint, int tryIndex) async {
    if (_aborted || tryIndex > maxTries) return null;
    trace?.call(
      '[fetch] GET ${endpoint.origin} ($tryIndex/$maxTries, '
      'timeout=${requestLimit.inMilliseconds}ms, cap=$byteCap bytes)',
    );
    final client = _activeClient = HttpClient();
    try {
      final data = await _performSingleGet(client, endpoint)
          .timeout(requestLimit);
      trace?.call('[fetch] Received ${data.length} bytes ($tryIndex/$maxTries)');
      return data;
    } catch (error) {
      final detail = error is SocketException && error.osError != null
          ? 'SocketException: ${error.osError}'
          : error.runtimeType.toString();
      trace?.call(
        '[fetch] Attempt $tryIndex/$maxTries failed for ${endpoint.origin} ($detail)',
      );
      if (_aborted || error is FormatException || tryIndex >= maxTries) {
        trace?.call('[fetch] Halting retries');
        return null;
      }
    } finally {
      client.close(force: true);
      if (identical(_activeClient, client)) {
        _activeClient = null;
      }
    }
    trace?.call('[fetch] Waiting ${backoff.inMilliseconds}ms before retry');
    await Future<void>.delayed(backoff);
    return _attemptFetch(endpoint, tryIndex + 1);
  }

  Future<Uint8List> _performSingleGet(HttpClient client, Uri endpoint) async {
    final req = await client.getUrl(endpoint);
    req.followRedirects = false;
    req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final res = await req.close();
    trace?.call('[fetch] HTTP ${res.statusCode}');
    if (res.statusCode != HttpStatus.ok) {
      throw HttpException('Unexpected HTTP ${res.statusCode} for bundle');
    }
    return _drainBounded(res);
  }

  Future<Uint8List> _drainBounded(HttpClientResponse response) async {
    final collector = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (collector.length + chunk.length > byteCap) {
        trace?.call('[fetch] Response exceeded $byteCap byte cap');
        throw const FormatException('Bundle size exceeds limit');
      }
      collector.add(chunk);
    }
    return collector.takeBytes();
  }
}
