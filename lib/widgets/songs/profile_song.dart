import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/services/song_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/songs/song_art.dart';
import 'package:connect_do/widgets/songs/song_sheet.dart';

/// La canción de hoy en el perfil de alguien.
class ProfileSong extends StatelessWidget {
  final DailySong song;

  /// Al cerrar la canción (pudo reaccionar o cambiarla).
  final VoidCallback onClosed;

  const ProfileSong({super.key, required this.song, required this.onClosed});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Material(
      color: palette.fieldFill,
      borderRadius: BorderRadius.circular(Brand.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await showSongSheet(context, song);
          if (context.mounted) onClosed();
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              SongArt(url: song.artworkUrl, size: 44, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${song.title} · ${song.artist}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.title,
                      ),
                    ),
                    Text(
                      song.note ??
                          (song.isMe
                              ? 'Tu canción de hoy'
                              : 'Su canción de hoy'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 12.5,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                PhosphorIconsFill.musicNotes,
                size: 18,
                color: Brand.blue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
