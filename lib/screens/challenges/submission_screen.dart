import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/services/challenge_service.dart';
import 'package:connect_do/services/media_upload_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/responsive_helper.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';

/// Mandar (o corregir) mi trabajo para un reto. Devuelve `true` si se envió.
class SubmissionScreen extends StatefulWidget {
  final PublicationModel challenge;
  final ChallengeWork? work;

  const SubmissionScreen({super.key, required this.challenge, this.work});

  @override
  State<SubmissionScreen> createState() => _SubmissionScreenState();
}

/// Foto ya subida ([item]) o recién elegida ([bytes]).
class _Photo {
  final Uint8List? bytes;
  final String name;
  Map<String, dynamic>? item;

  _Photo({this.bytes, this.name = '', this.item});
}

class _SubmissionScreenState extends State<SubmissionScreen> {
  static const _minText = 20;

  late final _text = TextEditingController(text: widget.work?.text ?? '');
  late final _link = TextEditingController(text: widget.work?.link ?? '');
  late final List<_Photo> _photos = [
    for (final item in widget.work?.media ?? const <PublicationMediaItem>[])
      _Photo(item: {'type': 'image', 'url': item.url}),
  ];

  bool _sending = false;
  String? _progress;
  String? _textError;

  @override
  void dispose() {
    _text.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final left = ChallengeService.maxPhotos - _photos.length;
    try {
      final picked = await ImagePicker().pickMultiImage(
        maxWidth: 2000,
        imageQuality: 85,
        limit: left > 1 ? left : null,
      );
      for (final file in picked.take(left)) {
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        setState(() => _photos.add(_Photo(bytes: bytes, name: file.name)));
      }
    } catch (_) {
      if (mounted) showAuthMessage(context, 'No se pudieron cargar las fotos.');
    }
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    final text = _text.text.trim();
    if (text.length < _minText) {
      setState(() => _textError = 'Escribe al menos $_minText caracteres.');
      return;
    }
    setState(() {
      _textError = null;
      _sending = true;
    });

    try {
      for (var i = 0; i < _photos.length; i++) {
        final photo = _photos[i];
        // Si un envío anterior falló, no se vuelve a subir.
        if (photo.item != null) continue;
        setState(() => _progress = 'Subiendo foto ${i + 1}…');
        final uploaded = await MediaUploadService.upload(
          bytes: photo.bytes!,
          fileName: photo.name,
          kind: MediaKind.image,
          purpose: MediaPurpose.post,
        );
        if (!mounted) return;
        photo.item = uploaded.toJson();
      }
      setState(() => _progress = 'Enviando…');
      await ChallengeService.send(
        widget.challenge.id,
        text: text,
        link: _link.text.trim(),
        media: [for (final photo in _photos) photo.item!],
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _progress = null;
      });
      showAuthMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return PopScope(
      // No salir a mitad de un envío.
      canPop: !_sending,
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: brandAppBar(
          context,
          widget.work == null ? 'Participar' : 'Editar mi trabajo',
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            ResponsiveHelper.bottomSafe(context) + 24,
          ),
          children: [
            Text(
              widget.challenge.title,
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: palette.title,
              ),
            ),
            const SizedBox(height: 16),
            AuthTextField(
              controller: _text,
              label: 'Tu propuesta',
              hint: 'Explica tu idea y cómo la resolviste',
              icon: PhosphorIconsRegular.textAlignLeft,
              maxLines: 8,
              maxLength: 3000,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              errorText: _textError,
              enabled: !_sending,
            ),
            const SizedBox(height: 16),
            AuthTextField(
              controller: _link,
              label: 'Enlace (opcional)',
              hint: 'Drive, Behance, GitHub, YouTube…',
              icon: PhosphorIconsRegular.link,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              enabled: !_sending,
            ),
            const SizedBox(height: 16),
            AuthFieldLabel(
              'Fotos (opcional)',
              trailing: Text(
                '${_photos.length}/${ChallengeService.maxPhotos}',
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 12,
                  color: palette.muted,
                ),
              ),
            ),
            _buildPhotos(palette),
            const SizedBox(height: 16),
            Text(
              'Tu trabajo es tuyo: solo lo verá la empresa y no puede usarlo '
              'sin tu permiso. Podrá escribirte y, si ganas, tu trabajo se mostrará '
              'en el reto.',
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 12.5,
                height: 1.4,
                color: palette.muted,
              ),
            ),
            const SizedBox(height: 20),
            GradientButton(
              text:
                  _progress ??
                  (widget.work == null ? 'Enviar' : 'Guardar cambios'),
              isLoading: _sending && _progress == null,
              trailingIcon: PhosphorIconsRegular.paperPlaneRight,
              onPressed: _sending ? null : _send,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotos(AuthPalette palette) {
    return GridView.count(
      crossAxisCount: 4,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final photo in _photos)
          Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(Brand.radiusSm),
                child:
                    photo.bytes != null
                        ? Image.memory(photo.bytes!, fit: BoxFit.cover)
                        : Image.network(
                          photo.item!['url'].toString(),
                          fit: BoxFit.cover,
                          errorBuilder:
                              (_, __, ___) =>
                                  ColoredBox(color: palette.fieldFill),
                        ),
              ),
              if (!_sending)
                Positioned(
                  top: 4,
                  right: 4,
                  child: GestureDetector(
                    onTap: () => setState(() => _photos.remove(photo)),
                    child: const CircleAvatar(
                      radius: 12,
                      backgroundColor: Colors.black54,
                      child: Icon(
                        PhosphorIconsRegular.x,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        if (_photos.length < ChallengeService.maxPhotos)
          InkWell(
            onTap: _sending ? null : _pick,
            borderRadius: BorderRadius.circular(Brand.radiusSm),
            child: Container(
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(Brand.radiusSm),
                border: Border.all(color: palette.fieldBorder),
              ),
              child: const Icon(
                PhosphorIconsRegular.imageSquare,
                color: Brand.blue,
                size: 24,
              ),
            ),
          ),
      ],
    );
  }
}
