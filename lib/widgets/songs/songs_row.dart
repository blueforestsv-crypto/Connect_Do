import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/screens/songs/song_picker_screen.dart';
import 'package:connect_do/services/song_service.dart';
import 'package:connect_do/services/user_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';
import 'package:connect_do/widgets/songs/song_art.dart';
import 'package:connect_do/widgets/songs/song_sheet.dart';

/// "Qué suena hoy": mi canción y las de mis amigos, arriba del inicio. Si no
/// hay conexión (o es una empresa), no ocupa espacio.
class SongsRow extends StatefulWidget {
  /// Cambia al refrescar el inicio, para volver a pedirlas sin parpadear.
  final int refreshKey;

  const SongsRow({super.key, this.refreshKey = 0});

  @override
  State<SongsRow> createState() => _SongsRowState();
}

class _SongsRowState extends State<SongsRow> {
  List<DailySong>? _songs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SongsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) _load();
  }

  Future<void> _load() async {
    try {
      final user = await UserService.getUser();
      if (user['account_type'] == 'company') return;
      final songs = await SongService.today();
      if (mounted) setState(() => _songs = songs);
    } catch (_) {
      // Es un extra: sin conexión simplemente no aparece.
    }
  }

  Future<void> _open(DailySong song) async {
    await showSongSheet(context, song);
    if (mounted) await _load();
  }

  Future<void> _pick() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SongPickerScreen()),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final songs = _songs;
    if (songs == null) return const SizedBox.shrink();
    final palette = AuthPalette.of(context);
    final hasMine = songs.any((song) => song.isMe);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Qué suena hoy',
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: palette.title,
              ),
            ),
          ),
          SizedBox(
            // Crece si la persona usa letra grande.
            height: 86 + MediaQuery.textScalerOf(context).scale(34),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                if (!hasMine)
                  _Tile(
                    label: 'Tu canción',
                    detail: 'Agregar',
                    onTap: _pick,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: Brand.blue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Brand.blue.withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Icon(
                        PhosphorIconsBold.plus,
                        color: Brand.blue,
                      ),
                    ),
                  ),
                for (final song in songs)
                  _Tile(
                    label: song.isMe ? 'Tu canción' : song.firstName,
                    detail: song.title,
                    onTap: () => _open(song),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        SongArt(url: song.artworkUrl, size: 72, radius: 18),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: palette.background,
                              shape: BoxShape.circle,
                            ),
                            child: UserAvatar(
                              name: song.name,
                              photo: song.photo,
                              radius: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String label;
  final String detail;
  final VoidCallback onTap;
  final Widget child;

  const _Tile({
    required this.label,
    required this.detail,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: 92,
        child: Column(
          children: [
            child,
            const SizedBox(height: 7),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 12.5,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: palette.title,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 11.5,
                  height: 1.2,
                  color: palette.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
