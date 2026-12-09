import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:connect_do/theme/brand.dart';

/// El reproductor oficial de Apple Music: suena un fragmento sin salir de la
/// app. [fallback] se muestra donde no se puede usar o si no carga.
class ApplePlayer extends StatefulWidget {
  final Uri uri;
  final Widget fallback;

  const ApplePlayer({super.key, required this.uri, required this.fallback});

  @override
  State<ApplePlayer> createState() => _ApplePlayerState();
}

class _ApplePlayerState extends State<ApplePlayer> with WidgetsBindingObserver {
  static final _blank = Uri.parse('about:blank');

  WebViewController? _controller;
  Timer? _timer;
  bool _ready = false;
  bool _failed = false;

  /// La app no está a la vista: el reproductor se vació para callarlo.
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // En Windows y en las pruebas no hay navegador interno.
    if (_controller != null || WebViewPlatform.instance == null) return;
    _controller =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.transparent)
          ..setNavigationDelegate(
            NavigationDelegate(
              onNavigationRequest: _onNavigation,
              onPageFinished: (url) {
                if (!mounted || _stopped || url == '$_blank') return;
                _timer?.cancel();
                setState(() => _ready = true);
              },
              onWebResourceError: (error) {
                if (error.isForMainFrame == true) _fail();
              },
            ),
          );
    _load();
  }

  void _load() {
    _stopped = false;
    _ready = false;
    final dark = Theme.of(context).brightness == Brightness.dark;
    _controller?.loadRequest(
      widget.uri.replace(
        queryParameters: {
          ...widget.uri.queryParameters,
          'theme': dark ? 'dark' : 'light',
        },
      ),
    );
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 20), _fail);
  }

  void _fail() {
    if (!mounted || _stopped || _ready) return;
    _timer?.cancel();
    setState(() => _failed = true);
  }

  /// Aquí solo vive el reproductor; lo demás se abre fuera de la app.
  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (!request.isMainFrame || uri == _blank) {
      return NavigationDecision.navigate;
    }
    if (uri != null && uri.scheme == 'https') {
      if (uri.host == widget.uri.host) return NavigationDecision.navigate;
      unawaited(
        launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        ).then((_) {}, onError: (_) {}),
      );
    }
    return NavigationDecision.prevent;
  }

  /// Vaciar la página es la forma segura de que deje de sonar.
  void _silence() {
    _stopped = true;
    _timer?.cancel();
    _controller?.loadRequest(_blank);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_failed || _controller == null) return;
    if (state == AppLifecycleState.paused && !_stopped) {
      _silence();
    } else if (state == AppLifecycleState.resumed && _stopped) {
      setState(_load);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _silence();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || _failed) return widget.fallback;
    final palette = AuthPalette.of(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        // El alto que pide Apple para una canción.
        height: 175,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            WebViewWidget(controller: controller),
            if (!_ready)
              ColoredBox(
                color: palette.fieldFill,
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
