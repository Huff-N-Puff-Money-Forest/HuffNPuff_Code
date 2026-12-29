import 'dart:async';

import 'package:flutter/foundation.dart';

import 'bridge_gateway.dart';
import 'ed25519_verifier.dart';
import 'eval_container.dart';
import 'patch_fetcher.dart';

enum ShellBootOutcome { ready, bypassed, fetchError, decodeError, bootError }

/// Runs the one-shot iOS remote EVC boot pipeline once per app lifecycle.
final class ShellCoordinator {
  ShellCoordinator({
    String? overridePublicKeyBase64,
    this.bootBudget = const Duration(seconds: 15),
  }) : _verifier = ForestPatchVerifier(
         overrideKeyBase64: overridePublicKeyBase64,
       );

  final ForestPatchVerifier _verifier;
  final Duration bootBudget;

  Future<ShellBootOutcome>? _inflight;
  EvalPatchContainer? _container;
  RemoteBundleFetcher? _fetcher;
  bool _disposed = false;
  void Function(String)? _trace;

  Future<ShellBootOutcome> launch() => _inflight ??= _driveStartup();

  ShellBootOutcome _complete(ShellBootOutcome outcome) {
    _trace?.call('[shell] Outcome=${outcome.name}');
    return outcome;
  }

  Future<ShellBootOutcome> _driveStartup() async {
    if (_disposed || !isAppleMobileHost) return ShellBootOutcome.bypassed;
    final watch = Stopwatch()..start();
    var stageFailure = ShellBootOutcome.bootError;
    try {
      final env = await shellBridgeChannel
          .invokeMapMethod<String, String>(ShellIpcMethods.fetchHostEnv)
          .timeout(const Duration(seconds: 5));
      if (env == null) return ShellBootOutcome.bypassed;
      if (env['HnpVerboseLog'] == 'true') {
        _trace = (msg) => debugPrint(
          '[hnp-shell] [dart +${watch.elapsedMilliseconds}ms] $msg',
        );
        _trace?.call('[shell] Host environment snapshot received');
      }
      final rawEndpoint = env['HnpPatchEndpoint']?.trim() ?? '';
      if (_disposed || rawEndpoint.isEmpty) {
        _trace?.call('[shell] No patch endpoint configured; bypassing');
        return _complete(ShellBootOutcome.bypassed);
      }

      stageFailure = ShellBootOutcome.fetchError;
      final endpoint = Uri.parse(rawEndpoint);
      if (endpoint.host.isEmpty ||
          !(endpoint.scheme == 'https' || endpoint.scheme == 'http')) {
        _trace?.call('[shell] Endpoint must be http(s)');
        return _complete(stageFailure);
      }
      final fetcher = _fetcher = RemoteBundleFetcher(trace: _trace);
      final rawBytes = await fetcher.fetch(endpoint);
      _fetcher = null;
      if (rawBytes == null || _disposed) return _complete(stageFailure);

      stageFailure = ShellBootOutcome.decodeError;
      final container = await _openArchive(rawBytes, endpoint, env);
      if (_disposed) {
        await container.dispose();
        return _complete(ShellBootOutcome.bypassed);
      }
      _container = container;

      stageFailure = ShellBootOutcome.bootError;
      _trace?.call(
        '[shell] Booting EVC module (budget=${bootBudget.inMilliseconds}ms)',
      );
      await container.executeBoot(budget: bootBudget);
      _trace?.call('[shell] EVC boot completed');
      return _complete(ShellBootOutcome.ready);
    } catch (error) {
      _trace?.call('[shell] Failed at ${stageFailure.name} (${error.runtimeType})');
      await _releaseContainer();
      return _complete(stageFailure);
    }
  }

  Future<EvalPatchContainer> _openArchive(
    Uint8List rawBytes,
    Uri endpoint,
    Map<String, String> env,
  ) async {
    if (endpoint.scheme == 'https') {
      try {
        _trace?.call('[shell] Probing HTTPS payload as unsigned EVC');
        return EvalPatchContainer.hydrate(rawBytes, env, trace: _trace);
      } on FormatException {
        _trace?.call('[shell] Not raw EVC; falling back to Ed25519 envelope');
      }
    }
    _trace?.call('[shell] Verifying Ed25519 publisher signature');
    final verified = await _verifier.unwrapSignedBundle(rawBytes);
    _trace?.call('[shell] Signature valid (${verified.length} bytes)');
    return EvalPatchContainer.hydrate(verified, env, trace: _trace);
  }

  Future<void> _releaseContainer() async {
    final container = _container;
    _container = null;
    if (container == null) return;
    _trace?.call('[shell] Disposing EVC container');
    await container.dispose();
  }

  Future<void> dispose() async {
    _trace?.call('[shell] Coordinator shutting down');
    _disposed = true;
    _fetcher?.abort();
    _fetcher = null;
    await _releaseContainer();
  }
}
