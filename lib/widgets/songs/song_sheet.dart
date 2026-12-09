import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connect_do/screens/people/user_profile_screen.dart';
import 'package:connect_do/screens/songs/song_picker_screen.dart';
import 'package:connect_do/services/song_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';
import 'package:connect_do/widgets/songs/apple_player.dart';
import 'package:connect_do/widgets/songs/song_art.dart';

/// Abre la canción de alguien. Al cerrarse, quien llama debe recargar.
Future<void> showSongSheet(BuildContext context, DailySong song) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SongSheet(song: song),
    );

class SongSheet extends StatefulWidget {
  final DailySong song;

  const SongSheet({super.key, required this.song});

  @override
  State<SongSheet> createState() => _SongSheetState();
}

class _SongSheetState extends State<SongSheet> {
  late DailySong _song = widget.song;
  bool _busy = false;

  /// Con otra pantalla encima, el reproductor se quita para que no siga
  /// sonando.
  bool _covered = false;

  Future<T?> _push<T>(Widget screen) async {
    if (_covered) return null;
    setState(() => _covered = true);
    final result = await Navigator.push<T>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) setState(() => _covered = false);
    return result;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        showAuthMessage(
          context,
          error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _react(String emoji) => _run(() async {
    final song = await SongService.react(
      _song.userId,
      _song.myReaction == emoji ? null : emoji,
    );
    if (mounted) setState(() => _song = song);
  });

  Future<void> _remove() => _run(() async {
    await SongService.remove();
    if (mounted) Navigator.pop(context);
  });

  Future<void> _change() async {
    final song = await _push<DailySong>(const SongPickerScreen());
    if (song != null && mounted) setState(() => _song = song);
  }

  Future<void> _listen(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) showAuthMessage(context, 'No se pudo abrir.');
  }

  void _openProfile(String userId) =>
      _push<void>(UserProfileScreen(userId: userId));

  Widget _player() {
    final art = SongArt(url: _song.artworkUrl, size: 190, radius: 22);
    final uri = _song.playerUri;
    if (uri == null) return art;
    if (_covered) return const SizedBox(height: 175);
    return ApplePlayer(key: ValueKey(uri), uri: uri, fallback: art);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final muted = TextStyle(
      fontFamily: Brand.displayFont,
      fontSize: 14,
      color: palette.muted,
    );

    return Material(
      color: palette.card,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(Brand.radiusLg),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            InkWell(
              onTap: _song.isMe ? null : () => _openProfile(_song.userId),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  UserAvatar(name: _song.name, photo: _song.photo, radius: 14),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _song.isMe
                          ? 'Tu canción de hoy'
                          : 'La canción de ${_song.firstName}',
                      style: muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _player(),
            const SizedBox(height: 16),
            Text(
              _song.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: palette.title,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: muted,
            ),
            if (_song.note != null) ...[
              const SizedBox(height: 12),
              Text(
                '“${_song.note}”',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 15.5,
                  fontStyle: FontStyle.italic,
                  color: palette.label,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text('Escuchar completa en', style: muted),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final link in _song.links)
                  ActionChip(
                    avatar: Icon(
                      PhosphorIconsFill.play,
                      size: 14,
                      color: palette.title,
                    ),
                    label: Text(link.label),
                    backgroundColor: palette.fieldFill,
                    side: BorderSide(color: palette.cardBorder),
                    labelStyle: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontWeight: FontWeight.w600,
                      color: palette.title,
                    ),
                    onPressed: () => _listen(link.uri),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _song.isMe ? _mine(palette, muted) : _reactions(palette),
          ],
        ),
      ),
    );
  }

  Widget _reactions(AuthPalette palette) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final emoji in DailySong.emojis)
          Semantics(
            button: true,
            selected: _song.myReaction == emoji,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: _busy ? null : () => _react(emoji),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color:
                      _song.myReaction == emoji
                          ? Brand.blue.withValues(alpha: 0.15)
                          : palette.fieldFill,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color:
                        _song.myReaction == emoji
                            ? Brand.blue
                            : Colors.transparent,
                  ),
                ),
                child: Text(
                  [
                    emoji,
                    if (_song.reactions[emoji] case final count?) '$count',
                  ].join(' '),
                  style: TextStyle(fontSize: 18, color: palette.title),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _mine(AuthPalette palette, TextStyle muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_song.reactors.isEmpty)
          Text(
            'Aún no hay reacciones',
            textAlign: TextAlign.center,
            style: muted,
          ),
        for (final reactor in _song.reactors)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: UserAvatar(
              name: reactor.name,
              photo: reactor.photo,
              radius: 18,
            ),
            title: Text(
              reactor.name,
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: palette.title,
              ),
            ),
            trailing: Text(reactor.emoji, style: const TextStyle(fontSize: 20)),
            onTap: () => _openProfile(reactor.id),
          ),
        const SizedBox(height: 14),
        OutlineActionButton(
          text: 'Cambiar canción',
          icon: PhosphorIconsRegular.musicNotesPlus,
          onPressed: _busy ? null : _change,
        ),
        TextButton(
          onPressed: _busy ? null : _remove,
          child: Text('Quitar', style: muted),
        ),
      ],
    );
  }
}
