import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/services/publication_api_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/links.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';
import 'package:connect_do/widgets/feed/shared_post_box.dart';
import 'package:connect_do/widgets/social/share_to_chat.dart';

enum _Choice { feed, chat, outside, copy }

/// Todas las formas de compartir una publicación. Devuelve true si se
/// compartió en mi inicio.
Future<bool> sharePublication(
  BuildContext context,
  PublicationModel post,
) async {
  // De algo ya compartido, se comparte la original.
  final target = post.shared ?? post;
  final isPublic = target.visibility == 'public';

  final choice = await showAppSheet<_Choice>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _Options(isPublic: isPublic),
  );
  if (choice == null || !context.mounted) return false;

  switch (choice) {
    case _Choice.feed:
      final shared = await showAppSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _Composer(post: target),
      );
      if (shared == true && context.mounted) {
        showAuthMessage(
          context,
          'Compartida en tu inicio',
          type: AuthMessageType.success,
        );
      }
      return shared == true;
    case _Choice.chat:
      await sharePublicationToChat(context, target);
    case _Choice.outside:
      try {
        await Share.share(outsideText(target));
      } catch (_) {
        if (context.mounted) showAuthMessage(context, 'No se pudo compartir.');
      }
    case _Choice.copy:
      await Clipboard.setData(ClipboardData(text: postLink(target.id)));
      if (context.mounted) {
        showAuthMessage(
          context,
          'Enlace copiado',
          type: AuthMessageType.success,
        );
      }
  }
  return false;
}

/// Lo que llega a WhatsApp, Instagram, etc.
String outsideText(PublicationModel post) {
  var text =
      post.description.trim().isEmpty
          ? post.title.trim()
          : post.description.trim();
  if (text.length > 200) text = '${text.substring(0, 200).trimRight()}…';
  return [
    'Mira esta publicación de ${post.userName} en Connect Do:',
    if (text.isNotEmpty) text,
    postLink(post.id),
  ].join('\n\n');
}

class _Options extends StatelessWidget {
  final bool isPublic;

  const _Options({required this.isPublic});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    Widget tile(IconData icon, String title, _Choice value) => ListTile(
      leading: Icon(icon, color: Brand.blue),
      title: Text(
        title,
        style: TextStyle(
          fontFamily: Brand.displayFont,
          fontWeight: FontWeight.w600,
          color: palette.title,
        ),
      ),
      onTap: () => Navigator.pop(context, value),
    );

    return Material(
      color: palette.card,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(Brand.radiusLg),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            if (isPublic)
              tile(
                PhosphorIconsRegular.repeat,
                'Compartir en mi inicio',
                _Choice.feed,
              ),
            tile(
              PhosphorIconsRegular.chatCircle,
              'Enviar por mensaje',
              _Choice.chat,
            ),
            if (isPublic) ...[
              tile(
                PhosphorIconsRegular.shareNetwork,
                'Compartir en otras apps',
                _Choice.outside,
              ),
              tile(
                PhosphorIconsRegular.linkSimple,
                'Copiar enlace',
                _Choice.copy,
              ),
            ] else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'Esta publicación no es pública: solo la podrá abrir quien '
                  'ya tiene permiso de verla.',
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 13,
                    color: palette.muted,
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Agregar un comentario antes de compartir en mi inicio.
class _Composer extends StatefulWidget {
  final PublicationModel post;

  const _Composer({required this.post});

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _text = TextEditingController();
  bool _public = false;
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await PublicationApiService().sharePublication(
        widget.post.id,
        text: _text.text.trim(),
        visibility: _public ? 'public' : 'contacts',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAuthMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    Widget option(String label, IconData icon, bool value) => ChoiceChip(
      avatar: Icon(icon, size: 16, color: palette.title),
      showCheckmark: false,
      label: Text(label),
      selected: _public == value,
      onSelected: (_) => setState(() => _public = value),
    );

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
              Text(
                'Compartir en mi inicio',
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: palette.title,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  option('Contactos', PhosphorIconsRegular.usersThree, false),
                  option(
                    'Pública',
                    PhosphorIconsRegular.globeHemisphereWest,
                    true,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: authFieldDecoration(palette),
                child: TextField(
                  controller: _text,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    color: palette.title,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Di algo sobre esto (opcional)',
                    hintStyle: TextStyle(
                      fontFamily: Brand.displayFont,
                      color: palette.muted,
                    ),
                    border: InputBorder.none,
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              IgnorePointer(
                child: SharedPostBox(post: widget.post, showMedia: false),
              ),
              const SizedBox(height: 14),
              GradientButton(
                text: 'Compartir',
                trailingIcon: PhosphorIconsRegular.repeat,
                isLoading: _sending,
                onPressed: _sending ? null : _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
