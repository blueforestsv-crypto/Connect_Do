import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/services/chat_service.dart';
import 'package:connect_do/services/contact_service.dart';
import 'package:connect_do/services/group_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';

/// Marca con la que viaja una publicación compartida en un mensaje.
/// El chat la muestra como tarjeta que abre la publicación.
final sharedPostPattern = RegExp(r'^\[pub:([0-9a-fA-F-]{36})\]\s?([\s\S]*)$');

String sharedPostMessage(PublicationModel post) {
  var title = post.displayTitle.trim();
  // Un título larguísimo no cabría en el mensaje.
  if (title.length > 200) title = '${title.substring(0, 200)}…';
  return '[pub:${post.id}] ${title.isEmpty ? 'Publicación' : title}';
}

/// A quién se le puede enviar: una persona o un grupo.
class ChatTarget {
  final String id;
  final String name;
  final String photo;
  final bool isGroup;

  const ChatTarget({
    required this.id,
    required this.name,
    this.photo = '',
    this.isGroup = false,
  });

  Future<void> send(String content, {Map<String, dynamic>? attachment}) =>
      isGroup
          ? GroupService.send(id, content: content, attachment: attachment)
          : ChatService.sendMessage(
            contactId: id,
            content: content,
            attachment: attachment,
          );

  /// Conversaciones recientes, grupos y el resto de contactos.
  static Future<List<ChatTarget>> load() async {
    final failed = <Object>[];
    Future<List<T>> safe<T>(Future<List<T>> request) async {
      try {
        return await request;
      } catch (error) {
        failed.add(error);
        return [];
      }
    }

    final (conversations, groups, contacts) =
        await (
          safe(ChatService.getConversations()),
          safe(GroupService.list()),
          safe(ContactService.getAcceptedContacts()),
        ).wait;
    if (failed.length == 3) throw failed.first;

    ChatTarget person(Map<String, dynamic> user) => ChatTarget(
      id: user['id']?.toString() ?? '',
      name: '${user['first_name'] ?? ''} ${user['last_name'] ?? ''}'.trim(),
      photo: user['profile_image_base64']?.toString() ?? '',
    );
    final targets = <String, ChatTarget>{};
    for (final target in [
      for (final c in conversations)
        if (c['contact'] is Map)
          person(Map<String, dynamic>.from(c['contact'] as Map)),
      for (final g in groups)
        ChatTarget(id: g.id, name: g.name, photo: g.photoUrl, isGroup: true),
      for (final c in contacts) person(c),
    ]) {
      if (target.id.isNotEmpty) targets.putIfAbsent(target.id, () => target);
    }
    return targets.values.toList();
  }
}

/// Envía la publicación por mensaje.
Future<void> sharePublicationToChat(
  BuildContext context,
  PublicationModel post,
) => showChatPicker(
  context,
  onSend: (target, note) async {
    await target.send(sharedPostMessage(post));
    if (note.isNotEmpty) await target.send(note);
  },
);

/// Elegir una o varias personas o grupos y enviarles algo. [onSend] se llama
/// una vez por cada quien, con la nota opcional.
Future<void> showChatPicker(
  BuildContext context, {
  required Future<void> Function(ChatTarget target, String note) onSend,
  Widget? preview,
}) async {
  final message = await showAppSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ChatPicker(onSend: onSend, preview: preview),
  );
  if (message != null && context.mounted) {
    showAuthMessage(context, message, type: AuthMessageType.success);
  }
}

class _ChatPicker extends StatefulWidget {
  final Future<void> Function(ChatTarget target, String note) onSend;
  final Widget? preview;

  const _ChatPicker({required this.onSend, this.preview});

  @override
  State<_ChatPicker> createState() => _ChatPickerState();
}

class _ChatPickerState extends State<_ChatPicker> {
  static const _max = 10;

  final _note = TextEditingController();
  List<ChatTarget>? _targets;
  bool _failed = false;
  String _query = '';
  final Set<ChatTarget> _chosen = {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final targets = await ChatTarget.load();
      if (mounted) setState(() => _targets = targets);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _toggle(ChatTarget target) {
    if (_sending) return;
    if (!_chosen.contains(target) && _chosen.length >= _max) {
      showAuthMessage(context, 'Puedes enviar a $_max a la vez.');
      return;
    }
    setState(() {
      if (!_chosen.remove(target)) _chosen.add(target);
    });
  }

  Future<void> _send() async {
    if (_sending || _chosen.isEmpty) return;
    setState(() => _sending = true);
    final all = _chosen.toList();
    final note = _note.text.trim();
    String? error;
    for (final target in all) {
      try {
        await widget.onSend(target, note);
        // Los que ya recibieron no se repiten si hay que reintentar.
        _chosen.remove(target);
      } catch (e) {
        error = e.toString().replaceFirst('Exception: ', '');
      }
    }
    if (!mounted) return;
    if (_chosen.isEmpty) {
      Navigator.pop(
        context,
        all.length == 1
            ? 'Enviado a ${all.first.name}'
            : 'Enviado a ${all.length} chats',
      );
      return;
    }
    setState(() => _sending = false);
    showAuthMessage(
      context,
      error != null && error.length < 80 && !error.startsWith('Error')
          ? error
          : 'No se pudo enviar a ${_chosen.first.name}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return PopScope(
      canPop: !_sending,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Material(
          color: palette.card,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Brand.radiusLg),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v.trim()),
                    style: TextStyle(color: palette.title),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(PhosphorIconsRegular.magnifyingGlass),
                      hintText: 'Enviar a…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                if (widget.preview case final preview?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: preview,
                  ),
                Expanded(child: _list(palette)),
                if (_chosen.isNotEmpty || _sending) _bottom(palette),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(AuthPalette palette) {
    final muted = TextStyle(
      fontFamily: Brand.displayFont,
      color: palette.muted,
    );
    if (_failed) {
      return Center(
        child: TextButton(
          onPressed: _load,
          child: const Text('No se pudo cargar. Reintentar'),
        ),
      );
    }
    final targets = _targets;
    if (targets == null) {
      return const Center(child: CircularProgressIndicator(color: Brand.blue));
    }
    final visible =
        targets
            .where((t) => t.name.toLowerCase().contains(_query.toLowerCase()))
            .toList();
    if (visible.isEmpty) {
      return Center(
        child: Text(
          targets.isEmpty ? 'Aún no tienes contactos.' : 'Sin resultados',
          style: muted,
        ),
      );
    }
    return ListView.builder(
      itemCount: visible.length,
      itemBuilder: (_, i) {
        final target = visible[i];
        final chosen = _chosen.contains(target);
        return ListTile(
          selected: chosen,
          onTap: () => _toggle(target),
          leading: UserAvatar(name: target.name, photo: target.photo),
          title: Text(
            target.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontWeight: FontWeight.w600,
              color: palette.title,
            ),
          ),
          subtitle: target.isGroup ? Text('Grupo', style: muted) : null,
          trailing: Icon(
            chosen
                ? PhosphorIconsFill.checkCircle
                : PhosphorIconsRegular.circle,
            color: chosen ? Brand.blue : palette.muted,
          ),
        );
      },
    );
  }

  Widget _bottom(AuthPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _note,
              enabled: !_sending,
              maxLength: 1000,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: palette.title),
              decoration: const InputDecoration(
                hintText: 'Escribe un mensaje…',
                border: OutlineInputBorder(),
                isDense: true,
                counterText: '',
              ),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: _sending ? null : _send,
            style: FilledButton.styleFrom(
              backgroundColor: Brand.blue,
              foregroundColor: Colors.white,
            ),
            child:
                _sending
                    ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                    : Text(
                      _chosen.length > 1
                          ? 'Enviar (${_chosen.length})'
                          : 'Enviar',
                    ),
          ),
        ],
      ),
    );
  }
}
