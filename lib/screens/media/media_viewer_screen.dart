import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:video_player/video_player.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/cloudinary_url.dart';
import 'package:connect_do/widgets/media/media_gallery.dart';

/// Fotos y videos a pantalla completa: deslizar entre ellos, bajar para
/// cerrar, pellizcar o tocar dos veces para hacer zoom, y un toque para
/// ocultar los botones.
class MediaViewerScreen extends StatefulWidget {
  final List<PublicationMediaItem> items;
  final int initialIndex;

  /// Desde dónde sigue el video que ya se estaba viendo.
  final Duration initialPosition;

  const MediaViewerScreen({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.initialPosition = Duration.zero,
  });

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  static const _closeAfter = 110.0;

  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _page = widget.initialIndex;
  bool _zoomed = false;
  bool _showBar = true;

  /// Cuánto se ha arrastrado para cerrar (null: no se está arrastrando).
  double? _drag;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDragEnd(DragEndDetails details) {
    final far = (_drag ?? 0).abs() > _closeAfter;
    final fast = (details.primaryVelocity ?? 0).abs() > 800;
    if (far || fast) {
      Navigator.pop(context);
    } else {
      setState(() => _drag = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drag = _drag ?? 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            GestureDetector(
              // Con zoom, el dedo mueve la foto.
              onVerticalDragUpdate:
                  _zoomed
                      ? null
                      : (d) => setState(() => _drag = drag + d.delta.dy),
              onVerticalDragEnd: _zoomed ? null : _onDragEnd,
              onVerticalDragCancel: () => setState(() => _drag = null),
              child: AnimatedContainer(
                duration:
                    _drag == null
                        ? const Duration(milliseconds: 180)
                        : Duration.zero,
                transform: Matrix4.translationValues(0, drag, 0),
                child: Opacity(
                  opacity: (1 - drag.abs() / 500).clamp(0.4, 1),
                  child: _pages(),
                ),
              ),
            ),
            IgnorePointer(
              ignoring: !_showBar,
              child: AnimatedOpacity(
                opacity: _showBar && _drag == null ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: _topBar(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pages() {
    return PageView.builder(
      controller: _controller,
      physics:
          _zoomed
              ? const NeverScrollableScrollPhysics()
              : const PageScrollPhysics(),
      itemCount: widget.items.length,
      onPageChanged:
          (page) => setState(() {
            _page = page;
            _zoomed = false;
          }),
      itemBuilder: (_, index) {
        final item = widget.items[index];
        if (item.isVideo && item.hasUrl) {
          return _VideoPage(
            url: item.url,
            active: index == _page,
            startAt:
                index == widget.initialIndex
                    ? widget.initialPosition
                    : Duration.zero,
            onControls: (visible) {
              if (index == _page) setState(() => _showBar = visible);
            },
          );
        }
        return _ZoomableImage(
          item: item,
          active: index == _page,
          onTap: () => setState(() => _showBar = !_showBar),
          onZoomChanged: (zoomed) {
            if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
          },
        );
      },
    );
  }

  Widget _topBar() {
    return DecoratedBox(
      // Sombra para que se lean sobre fotos claras.
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black54, Colors.transparent],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(
                  PhosphorIconsRegular.x,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const Spacer(),
              if (widget.items.length > 1)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    '${_page + 1} de ${widget.items.length}',
                    style: const TextStyle(
                      fontFamily: Brand.displayFont,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  final PublicationMediaItem item;
  final bool active;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoomChanged;

  const _ZoomableImage({
    required this.item,
    required this.active,
    required this.onTap,
    required this.onZoomChanged,
  });

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage>
    with SingleTickerProviderStateMixin {
  final TransformationController _transform = TransformationController();
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..addListener(() {
    _transform.value = _tween.evaluate(
      CurvedAnimation(parent: _animation, curve: Curves.easeOutCubic),
    );
  });
  Matrix4Tween _tween = Matrix4Tween(
    begin: Matrix4.identity(),
    end: Matrix4.identity(),
  );
  Offset _tap = Offset.zero;

  @override
  void initState() {
    super.initState();
    // Se crea ya: si no, se crearía al cerrar y fallaría.
    _animation.value = 0;
  }

  @override
  void didUpdateWidget(covariant _ZoomableImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Al pasar a otra foto, esta vuelve a su tamaño.
    if (oldWidget.active && !widget.active) {
      _transform.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _transform.dispose();
    super.dispose();
  }

  bool get _isZoomed => _transform.value.getMaxScaleOnAxis() > 1.01;

  void _toggleZoom() {
    final zoomed = _isZoomed;
    final target = Matrix4.identity();
    if (!zoomed) {
      target
        ..translateByDouble(-_tap.dx * 1.5, -_tap.dy * 1.5, 0, 1)
        ..scaleByDouble(2.5, 2.5, 1, 1);
    }
    _tween = Matrix4Tween(begin: _transform.value.clone(), end: target);
    _animation.forward(from: 0);
    widget.onZoomChanged(!zoomed);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (details) => _tap = details.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: 5,
        onInteractionEnd: (_) => widget.onZoomChanged(_isZoomed),
        child:
            item.hasUrl
                ? Stack(
                  fit: StackFit.expand,
                  children: [
                    // La del inicio (ya descargada) mientras llega la nítida.
                    _image(CloudinaryUrl.image(item.url)),
                    _image(CloudinaryUrl.image(item.url, width: 2000)),
                  ],
                )
                : MediaThumbnail(item: item, fit: BoxFit.contain),
      ),
    );
  }

  Widget _image(String url) => Image(
    image: CachedNetworkImageProvider(url),
    fit: BoxFit.contain,
    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
  );
}

class _VideoPage extends StatefulWidget {
  final String url;
  final bool active;
  final Duration startAt;

  /// Avisa cuándo se muestran u ocultan los controles.
  final ValueChanged<bool> onControls;

  const _VideoPage({
    required this.url,
    required this.active,
    required this.startAt,
    required this.onControls,
  });

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  static const _hideAfter = Duration(seconds: 3);

  VideoPlayerController? _video;
  bool _failed = false;
  bool _showControls = true;

  /// Lo pausó la persona: no vuelve a arrancar solo al regresar.
  bool _pausedByUser = false;
  double? _scrubbing;
  Offset _tap = Offset.zero;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final video = VideoPlayerController.networkUrl(
      Uri.parse(CloudinaryUrl.video(widget.url)),
    );
    _video = video;
    try {
      await video.initialize();
      if (!mounted || _video != video) return;
      await video.setLooping(true);
      if (widget.startAt > Duration.zero) await video.seekTo(widget.startAt);
      if (!mounted) return;
      if (widget.active) await video.play();
      if (!mounted) return;
      setState(() {});
      _hideSoon();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    _video?.dispose();
    setState(() => _failed = false);
    _start();
  }

  @override
  void didUpdateWidget(covariant _VideoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    final video = _video;
    if (video == null || !video.value.isInitialized) return;
    if (!widget.active) {
      video.pause();
    } else if (!_pausedByUser) {
      video.play();
      _hideSoon();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _video?.dispose();
    super.dispose();
  }

  void _setControls(bool visible) {
    if (_showControls == visible) return;
    setState(() => _showControls = visible);
    widget.onControls(visible);
  }

  void _hideSoon() {
    _hideTimer?.cancel();
    _hideTimer = Timer(_hideAfter, () {
      if (mounted &&
          widget.active &&
          _scrubbing == null &&
          _video?.value.isPlaying == true) {
        _setControls(false);
      }
    });
  }

  void _togglePlay() {
    final video = _video!;
    _pausedByUser = video.value.isPlaying;
    _pausedByUser ? video.pause() : video.play();
    _setControls(true);
    _hideSoon();
  }

  /// Doble toque a los lados: 10 segundos atrás o adelante.
  void _jump() {
    final video = _video!;
    final forward = _tap.dx > context.size!.width / 2;
    final target = video.value.position + Duration(seconds: forward ? 10 : -10);
    video.seekTo(
      target.isNegative
          ? Duration.zero
          : target > video.value.duration
          ? video.value.duration
          : target,
    );
    HapticFeedback.selectionClick();
    _setControls(true);
    _hideSoon();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'No se pudo reproducir el video.',
              style: TextStyle(color: Colors.white70),
            ),
            TextButton(onPressed: _retry, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    final video = _video;
    if (video == null || !video.value.isInitialized) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image(
            image: CachedNetworkImageProvider(
              CloudinaryUrl.videoPoster(widget.url),
            ),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
          const _Loading(),
        ],
      );
    }

    return GestureDetector(
      onTap: () {
        _setControls(!_showControls);
        _hideSoon();
      },
      onDoubleTapDown: (details) => _tap = details.localPosition,
      onDoubleTap: _jump,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: video.value.aspectRatio,
                child: VideoPlayer(video),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: video,
              builder: (context, value, _) {
                if (value.isBuffering && value.isPlaying) {
                  return const IgnorePointer(child: _Loading());
                }
                return const SizedBox.shrink();
              },
            ),
            ValueListenableBuilder(
              valueListenable: video,
              builder:
                  (context, value, _) =>
                      _controls(value, _showControls || !value.isPlaying),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(VideoPlayerValue value, bool visible) {
    const time = TextStyle(
      color: Colors.white,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final total = value.duration.inMilliseconds.toDouble();
    final now = (_scrubbing ?? value.position.inMilliseconds.toDouble()).clamp(
      0.0,
      total,
    );

    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: Stack(
          children: [
            Center(
              child: IconButton(
                tooltip: value.isPlaying ? 'Pausar' : 'Reproducir',
                iconSize: 68,
                onPressed: _togglePlay,
                icon: Icon(
                  value.isPlaying
                      ? PhosphorIconsFill.pauseCircle
                      : PhosphorIconsFill.playCircle,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    24,
                    6,
                    12 + MediaQuery.viewPaddingOf(context).bottom,
                  ),
                  child: Row(
                    children: [
                      Text(formatDuration(now / 1000), style: time),
                      Expanded(
                        child: SliderTheme(
                          data: const SliderThemeData(
                            trackHeight: 3,
                            activeTrackColor: Colors.white,
                            inactiveTrackColor: Colors.white30,
                            thumbColor: Colors.white,
                            overlayColor: Colors.white24,
                            thumbShape: RoundSliderThumbShape(
                              enabledThumbRadius: 7,
                            ),
                          ),
                          child: Slider(
                            max: total <= 0 ? 1 : total,
                            value: total <= 0 ? 0 : now,
                            onChanged: (v) => setState(() => _scrubbing = v),
                            onChangeEnd: (v) async {
                              await _video!.seekTo(
                                Duration(milliseconds: v.round()),
                              );
                              if (!mounted) return;
                              setState(() => _scrubbing = null);
                              _hideSoon();
                            },
                          ),
                        ),
                      ),
                      // Cuánto falta para que termine.
                      Text(
                        '-${formatDuration(remainingSeconds(Duration(milliseconds: now.round()), value.duration))}',
                        style: time,
                      ),
                      IconButton(
                        tooltip:
                            value.volume == 0 ? 'Activar sonido' : 'Silenciar',
                        onPressed: () {
                          _video!.setVolume(value.volume == 0 ? 1 : 0);
                          _hideSoon();
                        },
                        icon: Icon(
                          value.volume == 0
                              ? PhosphorIconsFill.speakerSlash
                              : PhosphorIconsFill.speakerHigh,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Center(
    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
  );
}

/// Segundos que faltan para que termine (nunca negativo).
double remainingSeconds(Duration position, Duration total) {
  final left = total - position;
  return left.isNegative ? 0 : left.inMilliseconds / 1000;
}
