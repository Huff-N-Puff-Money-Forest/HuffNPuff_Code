import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../native_shell/bridge_gateway.dart' show isAppleMobileHost;
import '../native_shell/native_browser.dart';
import '../services/audio_service.dart';
import '../theme/game_theme.dart';

/// Opens a standalone HTTP(S) legal/support page.
/// On iOS, delegates directly to the platform host WKWebView without pushing
/// an intermediate Flutter route or injecting platform scripts, while passing
/// the bundled [localAssetPath] HTML for offline fallback.
/// On non-iOS platforms, preserves [LegalWebViewPage] with offline HTML fallback.
Future<void> openLegalWebPage(
  BuildContext context, {
  required String title,
  required String remoteUrl,
  required String localAssetPath,
  String loadingLabel = 'Loading…',
  String offlineBadgeLabel = 'Offline Copy',
}) async {
  if (isAppleMobileHost) {
    try {
      await NativeSheetBrowser.presentModalPage(
        targetUrl: remoteUrl,
        allowDismiss: true,
        title: title,
        localAssetPath: localAssetPath,
      );
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      final message = error.message?.trim();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            message != null && message.isNotEmpty
                ? message
                : 'Unable to open page (${error.code}).',
          ),
        ),
      );
    }
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LegalWebViewPage(
        title: title,
        remoteUrl: remoteUrl,
        localAssetPath: localAssetPath,
        loadingLabel: loadingLabel,
        offlineBadgeLabel: offlineBadgeLabel,
      ),
    ),
  );
}

/// Displays Privacy Policy / Support via native WKWebView (iOS).
/// Prefers [remoteUrl] when provided & reachable; automatically falls back
/// to the bundled [localAssetPath] HTML when remote is empty, offline, or fails.
class LegalWebViewPage extends StatefulWidget {
  final String title;
  final String? remoteUrl;
  final String localAssetPath;
  final String loadingLabel;
  final String offlineBadgeLabel;

  const LegalWebViewPage({
    super.key,
    required this.title,
    this.remoteUrl,
    required this.localAssetPath,
    this.loadingLabel = 'Loading…',
    this.offlineBadgeLabel = 'Offline Copy',
  });

  @override
  State<LegalWebViewPage> createState() => _LegalWebViewPageState();
}

class _LegalWebViewPageState extends State<LegalWebViewPage> {
  WebViewController? _controller;
  bool _loading = true;
  bool _usingFallback = false;
  bool _webViewUnsupported = false;
  String? _plainFallbackText;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  Uri? _resolvedRemoteUri() {
    final raw = widget.remoteUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) {
      return null;
    }
    return uri;
  }

  Future<void> _initWebView() async {
    WebViewController ctrl;
    try {
      ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(GameTheme.stageDeep)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              _timeout?.cancel();
              if (mounted) setState(() => _loading = false);
            },
            onWebResourceError: (err) {
              if (err.isForMainFrame == true && !_usingFallback) {
                _loadLocalFallback();
              }
            },
            onHttpError: (err) {
              if ((err.response?.statusCode ?? 200) >= 400 && !_usingFallback) {
                _loadLocalFallback();
              }
            },
          ),
        );
      _controller = ctrl;
    } catch (_) {
      // Fallback for headless / widget-test platforms without a WebView backend
      await _loadPlainFallback();
      return;
    }

    await _loadPreferredContent();
  }

  Future<void> _loadPreferredContent() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    _timeout?.cancel();
    final remoteUri = _resolvedRemoteUri();
    if (remoteUri != null) {
      if (mounted) {
        setState(() {
          _loading = true;
          _usingFallback = false;
        });
      }
      // Automatically fall back to bundled local HTML if remote times out
      _timeout = Timer(const Duration(seconds: 6), () {
        if (mounted && _loading && !_usingFallback) {
          _loadLocalFallback();
        }
      });
      try {
        await ctrl.loadRequest(remoteUri);
      } catch (_) {
        await _loadLocalFallback();
      }
    } else {
      await _loadLocalFallback();
    }
  }

  Future<void> _loadLocalFallback() async {
    _timeout?.cancel();
    if (_usingFallback && !_loading) return;
    _usingFallback = true;
    try {
      final html = await rootBundle.loadString(widget.localAssetPath);
      await _controller?.loadHtmlString(html);
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      await _loadPlainFallback();
    }
  }

  Future<void> _loadPlainFallback() async {
    _timeout?.cancel();
    String text = '';
    try {
      final html = await rootBundle.loadString(widget.localAssetPath);
      text = html
          .replaceAll(RegExp(r'<style[\s\S]*?</style>'), '')
          .replaceAll(RegExp(r'<script[\s\S]*?</script>'), '')
          .replaceAll(RegExp(r'<[^>]+>'), '\n')
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _usingFallback = true;
        _webViewUnsupported = true;
        _plainFallbackText = text;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasRemote = _resolvedRemoteUri() != null;
    return Scaffold(
      backgroundColor: GameTheme.stageDeep,
      appBar: AppBar(
        backgroundColor: GameTheme.woodHeaderBot,
        foregroundColor: GameTheme.inkLight,
        elevation: 2,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [GameTheme.woodHeaderTop, GameTheme.woodHeaderBot],
            ),
            border: Border(
              bottom: BorderSide(color: GameTheme.woodDark, width: 2),
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () {
            AudioService.instance.tap();
            Navigator.of(context).pop();
          },
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                overflow: TextOverflow.ellipsis,
                style: GameTheme.outlinedTitle(
                  size: 16,
                  fill: GameTheme.inkLight,
                  stroke: GameTheme.woodDark,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            if (_usingFallback)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.30),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: GameTheme.goldGlow.withValues(alpha: 0.5),
                    width: 1,
                  ),
                ),
                child: Text(
                  widget.offlineBadgeLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: GameTheme.goldGlow,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          if (hasRemote && !_webViewUnsupported)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () {
                AudioService.instance.tap();
                _loadPreferredContent();
              },
            ),
        ],
      ),
      body: Stack(
        children: [
          if (_webViewUnsupported)
            Container(
              color: GameTheme.parchmentTop,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Text(
                  _plainFallbackText ?? '',
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: GameTheme.inkDark,
                  ),
                ),
              ),
            )
          else if (_controller != null)
            WebViewWidget(controller: _controller!),
          if (_loading)
            Container(
              color: GameTheme.stageDeep.withValues(alpha: 0.92),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: GameTheme.goldMid),
                    const SizedBox(height: 12),
                    Text(
                      widget.loadingLabel,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: GameTheme.inkCream,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
