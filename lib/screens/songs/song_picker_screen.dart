import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/services/song_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/responsive_helper.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';
import 'package:connect_do/widgets/songs/song_art.dart';

/// Elegir mi canción de hoy. Devuelve la [DailySong] puesta.
class SongPickerScreen extends StatefulWidget {
  const SongPickerScreen({super.key});

  @override
  State<SongPickerScreen> createState() => _SongPickerScreenState();
}

class _SongPickerScreenState extends State<SongPickerScreen> {
  Timer? _debounce;
  String _query = '';
  List<SongTrack> _tracks = [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    // Apple permite pocas búsquedas por minuto: se espera a que termine.
    _debounce = Timer(const Duration(milliseconds: 700), () => _search(value));
  }

  Future<void> _search(String value) async {
    _debounce?.cancel();
    final query = value.trim();
    if (query == _query && _error == null) return;
    setState(() {
      _query = query;
      _error = null;
      _loading = query.length >= 2;
      if (query.length < 2) _tracks = [];
    });
    if (query.length < 2) return;

    try {
      final tracks = await SongService.search(query);
      // Llegó tarde: ya se buscó otra cosa.
      if (!mounted || query != _query) return;
      setState(() {
        _tracks = tracks;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || query != _query) return;
      setState(() {
        _tracks = [];
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _pick(SongTrack track) async {
    FocusScope.of(context).unfocus();
    final song = await showAppSheet<DailySong>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ConfirmSheet(track: track),
    );
    if (song != null && mounted) Navigator.pop(context, song);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: brandAppBar(context, 'Tu canción de hoy'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Container(
              decoration: authFieldDecoration(palette),
              child: TextField(
                autofocus: true,
                maxLength: 100,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: _search,
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 15,
                  color: palette.title,
                ),
                decoration: InputDecoration(
                  hintText: 'Busca una canción o artista',
                  hintStyle: TextStyle(
                    fontFamily: Brand.displayFont,
                    color: palette.muted,
                  ),
                  prefixIcon: Icon(
                    PhosphorIconsRegular.magnifyingGlass,
                    size: 20,
                    color: palette.muted,
                  ),
                  border: InputBorder.none,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          Expanded(child: _results(palette)),
        ],
      ),
    );
  }

  Widget _results(AuthPalette palette) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Brand.blue, strokeWidth: 2.5),
      );
    }
    if (_tracks.isEmpty) {
      return EmptyState(
        icon: PhosphorIconsRegular.musicNotes,
        title:
            _error != null
                ? 'No se pudo buscar'
                : _query.length < 2
                ? '¿Qué estás escuchando?'
                : 'Sin resultados',
        subtitle:
            _error ??
            (_query.length < 2
                ? 'Se verá en tu perfil por 24 horas.'
                : 'Prueba con otro nombre.'),
        action:
            _error == null
                ? null
                : TextButton(
                  onPressed: () => _search(_query),
                  child: const Text('Reintentar'),
                ),
      );
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(
        bottom: ResponsiveHelper.bottomSafe(context) + 16,
      ),
      itemCount: _tracks.length + 1,
      itemBuilder: (_, i) {
        if (i == _tracks.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Resultados de Apple Music',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 12,
                color: palette.muted,
              ),
            ),
          );
        }
        final track = _tracks[i];
        return ListTile(
          leading: SongArt(url: track.artworkUrl, size: 48, radius: 10),
          title: Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontWeight: FontWeight.w600,
              color: palette.title,
            ),
          ),
          subtitle: Text(
            track.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              color: palette.muted,
            ),
          ),
          onTap: () => _pick(track),
        );
      },
    );
  }
}

class _ConfirmSheet extends StatefulWidget {
  final SongTrack track;

  const _ConfirmSheet({required this.track});

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final song = await SongService.set(widget.track, _note.text.trim());
      if (mounted) Navigator.pop(context, song);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAuthMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: palette.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Brand.radiusLg),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SongArt(url: widget.track.artworkUrl, size: 64),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.track.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: Brand.displayFont,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: palette.title,
                          ),
                        ),
                        Text(
                          widget.track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: Brand.displayFont,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: authFieldDecoration(palette),
                child: TextField(
                  controller: _note,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    color: palette.title,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Agrega una frase (opcional)',
                    hintStyle: TextStyle(
                      fontFamily: Brand.displayFont,
                      color: palette.muted,
                    ),
                    border: InputBorder.none,
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GradientButton(
                text: 'Poner por 24 horas',
                isLoading: _saving,
                trailingIcon: PhosphorIconsRegular.musicNotes,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
