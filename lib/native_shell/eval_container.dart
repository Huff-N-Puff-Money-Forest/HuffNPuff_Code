import 'dart:async';
import 'dart:io';

import 'package:dart_eval/dart_eval.dart' show Program, Runtime;
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/dart_eval_security.dart';
import 'package:dart_eval/stdlib/core.dart' show $Future;
import 'package:flutter/services.dart';

import 'bgm_arbiter.dart';
import 'bridge_gateway.dart';
import 'hnp_evc_spec.dart';
import 'native_browser.dart';

export 'hnp_evc_spec.dart';

/// Tracks an execution deadline that can be suspended while ATT is on screen.
final class PausableBudgetTimer {
  PausableBudgetTimer({required this.budget, required this.onExpire, this.trace});

  final Duration budget;
  final VoidCallback onExpire;
  final void Function(String)? trace;

  final Stopwatch _watch = Stopwatch();
  Timer? _timer;
  bool _stopped = false;

  void resume() {
    if (_stopped) return;
    _timer?.cancel();
    _watch.start();
    final remaining = budget - _watch.elapsed;
    trace?.call('[timer] Remaining budget=${remaining.inMilliseconds}ms');
    if (remaining <= Duration.zero) {
      onExpire();
      return;
    }
    _timer = Timer(remaining, () {
      if (!_stopped) onExpire();
    });
  }

  void pause() {
    if (_stopped) return;
    _timer?.cancel();
    _timer = null;
    _watch.stop();
    trace?.call('[timer] Budget suspended during consent prompt');
  }

  void halt() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    _watch.stop();
  }
}

/// Exposes scoped host capabilities to a single loaded EVC patch instance.
final class EvalHostAdapter {
  EvalHostAdapter(this._runtime, {this.trace});

  static int _serial = 0;
  static EvalHostAdapter? _activeOwner;

  final Runtime _runtime;
  final void Function(String)? trace;
  final String _sessionToken =
      'hnp-${DateTime.now().microsecondsSinceEpoch}-${_serial++}';

  bool _disposed = false;
  bool _overlayMounted = false;
  EvalCallable? _webHandler;
  Future<int>? _consentCall;
  void Function(bool suspended)? onConsentSuspension;

  bool get hasActiveWebHandler =>
      identical(_activeOwner, this) && _webHandler != null;

  Map<String, Function> exportBindings() => <String, Function>{
    'askTracking': _askTracking,
    'setupMeta': _setupMeta,
    'showOverlay': _showOverlay,
    'bindWebHandler': _bindWebHandler,
    'muteHostBgm': _muteHostBgm,
    'unmuteHostBgm': _unmuteHostBgm,
  };

  void _ensureLive() {
    if (_disposed) {
      throw StateError('EvalHostAdapter has been torn down');
    }
  }

  Future<int> _askTracking() {
    _ensureLive();
    return _consentCall ??= _queryTrackingFromHost();
  }

  Future<int> _queryTrackingFromHost() async {
    if (!isAppleMobileHost) return 0;
    onConsentSuspension?.call(true);
    try {
      final code = await shellBridgeChannel.invokeMethod<int>(
        ShellIpcMethods.askTrackingConsent,
      );
      if (code == null) trace?.call('[att] Empty host status; defaulting to 0');
      return code ?? 0;
    } catch (error) {
      trace?.call('[att] Native call failed (${error.runtimeType}); using 0');
      return 0;
    } finally {
      onConsentSuspension?.call(false);
    }
  }

  Future<String> _setupMeta(String appId, String clientToken) async {
    _ensureLive();
    try {
      if (isAppleMobileHost) {
        await shellBridgeChannel.invokeMethod<void>(
          ShellIpcMethods.bootMetaSdk,
          <String, String>{
            'metaAppId': appId,
            'metaClientToken': clientToken,
          },
        );
      }
      return '';
    } on PlatformException catch (error) {
      return error.code;
    }
  }

  Future<void> _muteHostBgm() async {
    _ensureLive();
    BgmArbiter.shared.acquireMute(this);
  }

  Future<void> _unmuteHostBgm() async {
    _ensureLive();
    BgmArbiter.shared.releaseMute(this);
  }

  Future<void> _showOverlay(String url, Map options, String injectedJs) async {
    _ensureLive();
    _attachChannelListener();
    _overlayMounted = true;
    try {
      await NativeSheetBrowser.mountOverlayPage(
        token: _sessionToken,
        targetUrl: url,
        options: options,
        injectedJs: injectedJs,
      );
    } catch (error) {
      BgmArbiter.shared.releaseMute(this);
      final reason = error is PlatformException
          ? error.code
          : error.runtimeType;
      trace?.call('[overlay] Mount failed ($reason); released BGM mute');
      rethrow;
    }
  }

  void _bindWebHandler(EvalCallable callback) {
    _ensureLive();
    _webHandler = callback;
    _attachChannelListener();
  }

  void _attachChannelListener() {
    if (identical(_activeOwner, this)) return;
    _activeOwner = this;
    trace?.call('[ipc] Subscribed to native shell callbacks');
    shellBridgeChannel.setMethodCallHandler((call) async {
      if (_disposed) return null;
      if (call.method == ShellIpcMethods.onOverlayDismissed) {
        if (call.arguments == _sessionToken) {
          _overlayMounted = false;
          BgmArbiter.shared.releaseMute(this);
          trace?.call('[overlay] Dismissed; released BGM mute');
        }
        return null;
      }
      if (call.method != ShellIpcMethods.onWebBridgeEvent) {
        throw MissingPluginException(call.method);
      }
      final payload = call.arguments;
      final handler = _webHandler;
      if (payload is! Map || handler == null) {
        trace?.call('[ipc] Dropped malformed event or unbound handler');
        return null;
      }
      final out = handler.call(
        _runtime,
        null,
        _runtime.wrap(payload, recursive: true),
        null,
        1,
      );
      return out?.$reified;
    });
  }

  void teardown() {
    if (_disposed) return;
    _disposed = true;
    _webHandler = null;
    BgmArbiter.shared.releaseMute(this);
    if (identical(_activeOwner, this)) {
      _activeOwner = null;
      shellBridgeChannel.setMethodCallHandler(null);
    }
    if (_overlayMounted) {
      _overlayMounted = false;
      unawaited(
        NativeSheetBrowser.teardownOverlayPage(_sessionToken).catchError((_) {}),
      );
    }
  }
}

/// Loads, sandboxes, and executes an EVC module targeting [hnpModuleLib].
final class EvalPatchContainer {
  EvalPatchContainer._(this._runtime, this._hostEnv, this._adapter);

  factory EvalPatchContainer.hydrate(
    List<int> bytecode,
    Map<String, String> hostEnv, {
    void Function(String)? trace,
  }) {
    trace?.call('[evc] Decoding bytecode archive');
    final program = Program.read(Uint8List.fromList(bytecode).buffer);
    final hasEntry = program.typedProgram.exports.any(
      (exp) => exp.library == hnpModuleLib && exp.name == hnpEntryFn,
    );
    if (!hasEntry) {
      trace?.call('[evc] Required export $hnpModuleLib::$hnpEntryFn missing');
      throw const FormatException('Missing hnp EVC boot entrypoint');
    }
    final runtime = Runtime.ofProgram(program)..grant(NetworkPermission.any);
    final storeDir = hostEnv['storePath'];
    if (storeDir != null && storeDir.isNotEmpty && Directory(storeDir).isAbsolute) {
      runtime.grant(FilesystemPermission.directory(storeDir));
      trace?.call('[evc] Granted sandbox directory permission');
    } else {
      trace?.call('[evc] Store path absent or relative; file IO blocked');
    }
    runtime.addTypeAutowrapper(
      (obj) => obj is Future ? $Future.wrap(obj, runtime: runtime) : null,
    );
    runtime.initialize();
    return EvalPatchContainer._(
      runtime,
      Map<String, String>.unmodifiable(hostEnv),
      EvalHostAdapter(runtime, trace: trace),
    );
  }

  final Runtime _runtime;
  final Map<String, String> _hostEnv;
  final EvalHostAdapter _adapter;
  Future<void>? _bootFuture;
  Completer<void>? _guardCompleter;
  bool _closed = false;

  bool get acceptsWebEvents => _adapter.hasActiveWebHandler;

  Future<void> executeBoot({Duration budget = const Duration(seconds: 15)}) {
    if (_closed) return Future<void>.error(StateError('Container closed'));
    return _bootFuture ??= _runWithBudget(budget);
  }

  Future<void> _runWithBudget(Duration budget) async {
    final guard = _guardCompleter = Completer<void>();
    final timer = PausableBudgetTimer(
      budget: budget,
      trace: _adapter.trace,
      onExpire: () {
        if (!guard.isCompleted) {
          _adapter.trace?.call('[evc] Execution budget expired');
          guard.completeError(TimeoutException('Forest EVC boot', budget));
        }
      },
    );
    _adapter.onConsentSuspension = (suspended) {
      if (suspended) {
        timer.pause();
      } else {
        timer.resume();
      }
    };
    timer.resume();
    try {
      await Future.any<void>(<Future<void>>[
        guard.future,
        _invokeEntry(),
      ]);
    } catch (_) {
      _adapter.teardown();
      rethrow;
    } finally {
      timer.halt();
      if (!guard.isCompleted) guard.complete();
      _adapter.onConsentSuspension = null;
      _guardCompleter = null;
    }
  }

  Future<void> _invokeEntry() async {
    await _runtime.executeLib(
      hnpModuleLib,
      hnpEntryFn,
      arguments: <String, Object>{
        'bridge': _adapter.exportBindings(),
        'env': _hostEnv,
      },
    );
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    final guard = _guardCompleter;
    if (guard != null && !guard.isCompleted) {
      guard.completeError(StateError('Container closed'));
    }
    _adapter.teardown();
  }
}
