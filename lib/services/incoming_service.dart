import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/screens/main_content/home/publication_detail_screen.dart';
import 'package:connect_do/services/media_upload_service.dart';
import 'package:connect_do/services/push_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/links.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/chat/message_text.dart';
import 'package:connect_do/widgets/social/share_to_chat.dart';

/// Lo que llega de otras apps: un enlace nuestro que se toca, o algo que se
/// comparte hacia Connect Do (MainActivity.kt lo recibe).
class IncomingService {
  const IncomingService._();

  static const _channel = MethodChannel('connect_do/incoming');

  /// Desde el inicio, con la sesión abierta: atiende lo pendiente y lo que
  /// llegue después.
  static void start() {
    _channel.setMethodCallHandler((_) => _check());
    _check();
  }

  static Future<void> _check() async {
    // Sin sesión se queda esperando hasta que entre.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('sesion_activa') != true) return;

    Map<String, dynamic>? data;
    try {
      data = await _channel.invokeMapMethod<String, dynamic>('take');
    } catch (_) {
      // No hay canal (pruebas, web).
    }
    final context = PushService.navigatorKey.currentContext;
    if (data == null || context == null || !context.mounted) return;
    await handle(context, data);
  }

  @visibleForTesting
  static Future<void> handle(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    if (data['error'] == true) {
      showAuthMessage(context, 'No se pudo abrir ese archivo.');
      return;
    }

    final postId = postIdFromLink(data['url']?.toString() ?? '');
    if (postId != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PublicationDetailScreen(publicationId: postId),
        ),
      );
      return;
    }

    final path = data['path']?.toString();
    if (path != null) {
      await _shareFile(context, File(path), data['mime']?.toString() ?? '');
      return;
    }

    var text = data['text']?.toString().trim() ?? '';
    if (text.isEmpty) return;
    if (text.length > 2000) text = text.substring(0, 2000);
    await showChatPicker(
      context,
      preview: _Preview(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 190),
          child: SingleChildScrollView(
            child: IgnorePointer(child: MessageText(text: text, onDark: false)),
          ),
        ),
      ),
      onSend: (target, note) async {
        await target.send(text);
        if (note.isNotEmpty) await target.send(note);
      },
    );
  }

  static Future<void> _shareFile(
    BuildContext context,
    File file,
    String mime,
  ) async {
    final kind = mime.startsWith('video/') ? MediaKind.video : MediaKind.image;
    // Se sube una sola vez, aunque se envíe a varios.
    UploadedMedia? uploaded;

    await showChatPicker(
      context,
      preview: _Preview(
        child: Row(
          children: [
            if (kind == MediaKind.image)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  file,
                  width: 64,
                  height: 64,
                  cacheWidth: 200,
                  fit: BoxFit.cover,
                  errorBuilder:
                      (_, __, ___) => const Icon(PhosphorIconsRegular.image),
                ),
              )
            else
              const Icon(
                PhosphorIconsFill.videoCamera,
                size: 32,
                color: Brand.blue,
              ),
            const SizedBox(width: 12),
            Text(
              kind == MediaKind.image ? 'Foto' : 'Video',
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontWeight: FontWeight.w600,
                color: AuthPalette.of(context).title,
              ),
            ),
          ],
        ),
      ),
      onSend: (target, note) async {
        final media =
            uploaded ??= await MediaUploadService.upload(
              bytes: await file.readAsBytes(),
              fileName: file.uri.pathSegments.last,
              kind: kind,
              purpose: MediaPurpose.chat,
            );
        await target.send(note, attachment: media.toJson());
      },
    );
    try {
      await file.delete();
    } catch (_) {}
  }
}

class _Preview extends StatelessWidget {
  final Widget child;

  const _Preview({required this.child});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.fieldFill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }
}
