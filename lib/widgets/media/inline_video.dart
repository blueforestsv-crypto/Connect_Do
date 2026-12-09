import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:video_player/video_player.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/utils/cloudinary_url.dart';
import 'package:connect_do/widgets/media/media_gallery.dart';

/// Video dentro del inicio: se reproduce ahí mismo al tocarlo y se detiene al
/// seguir bajando. No arranca solo, para no gastar los datos de nadie.
class InlineVideo extends StatefulWidget {
  final PublicationMediaItem item;

  /// Es la página visible del carrusel.
  final bool active;

  /// Abrirlo a pantalla completa desde donde iba.
  final ValueChanged<Duration> onExpand;

  const InlineVideo({
    super.key,
    required this.item,
    required this.onExpand,
    this.active = true,
  });

  @override
  State<InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<InlineVideo> {
  /// Solo suena uno a la vez.
  static _InlineVideoState? _playing;

  VideoPlayerController? _video;
  bool _loading = false;
  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // El desplazamiento del inicio (no el del carrusel, que es horizontal).
    final scroll = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_onScroll);
      _scroll = scroll?..addListener(_onScroll);
    }
    // Se abrió otra pantalla o pestaña encima.
    if (!TickerMode.valuesOf(context).enabled) _pause();
  }

  @override
  void didUpdateWidget(covariant InlineVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) _pause();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_onScroll);
    if (_playing == this) _playing = null;
    _video?.dispose();
    super.dispose();
  }

  void _pause() {
    if (_video?.value.isPlaying == true) _video!.pause();
  }

  /// Se detiene cuando su centro sale de la pantalla.
  void _onScroll() {
    if (_video?.value.isPlaying != true) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final center = box.localToGlobal(box.size.center(Offset.zero)).dy;
    if (center < 0 || center > MediaQuery.sizeOf(context).height) _pause();
  }

  Future<void> _play() async {
    if (_loading) return;
    if (_playing != this) {
      _playing?._pause();
      _playing = this;
    }

    final ready = _video;
    if (ready != null) {
      await ready.play();
      return;
    }

    setState(() => _loading = true);
    final video = VideoPlayerController.networkUrl(
      Uri.parse(CloudinaryUrl.video(widget.item.url)),
    );
    try {
      await video.initialize();
      await video.setLooping(true);
      if (!mounted) {
        await video.dispose();
        return;
      }
      setState(() {
        _video = video;
        _loading = false;
      });
      if (widget.active && _playing == this) await video.play();
    } catch (_) {
      await video.dispose();
      if (!mounted) return;
      setState(() => _loading = false);
      // El visor sabe reintentar y explica el error.
      widget.onExpand(Duration.zero);
    }
  }

  void _expand() {
    final position = _video?.value.position ?? Duration.zero;
    _pause();
    widget.onExpand(position);
  }

  @override
  Widget build(BuildContext context) {
    final video = _video;

    if (video == null) {
      return GestureDetector(
        onTap: _play,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MediaThumbnail(item: widget.item),
            if (_loading)
              const Center(
                child: SizedBox.square(
                  dimension: 60,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return ValueListenableBuilder(
      valueListenable: video,
      builder: (context, value, child) {
        return GestureDetector(
          onTap: value.isPlaying ? _pause : _play,
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                child!,
                if (!value.isPlaying)
                  const Center(child: MediaPlayIcon())
                else if (value.isBuffering)
                  const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  ),
                Positioned(
                  right: 4,
                  bottom: 8,
                  child: Row(
                    children: [
                      _button(
                        value.volume == 0 ? 'Activar sonido' : 'Silenciar',
                        value.volume == 0
                            ? PhosphorIconsFill.speakerSlash
                            : PhosphorIconsFill.speakerHigh,
                        () => video.setVolume(value.volume == 0 ? 1 : 0),
                      ),
                      _button(
                        'Pantalla completa',
                        PhosphorIconsBold.cornersOut,
                        _expand,
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: VideoProgressIndicator(
                    video,
                    allowScrubbing: false,
                    padding: EdgeInsets.zero,
                    colors: const VideoProgressColors(
                      playedColor: Colors.white,
                      bufferedColor: Colors.white30,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: Center(
        child: AspectRatio(
          aspectRatio: video.value.aspectRatio,
          child: VideoPlayer(video),
        ),
      ),
    );
  }

  Widget _button(String tooltip, IconData icon, VoidCallback onTap) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Container(
        padding: const EdgeInsets.all(7),
        decoration: const BoxDecoration(
          color: Colors.black54,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 16, color: Colors.white),
      ),
    );
  }
}
