import 'dart:io';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/services/update_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';

/// Al abrir la app: avisa si hay versión nueva (en silencio si no se puede).
Future<void> offerUpdate(BuildContext context) async {
  try {
    final update = await UpdateService.check();
    if (update == null) return;
    final required = await UpdateService.isRequired(update);
    if (!required && await UpdateService.isSnoozed(update)) return;
    if (context.mounted) {
      await _showUpdate(context, update, required: required);
    }
  } catch (_) {}
}

/// Desde Configuración: siempre responde algo.
Future<void> checkForUpdates(BuildContext context) async {
  try {
    final update = await UpdateService.check();
    if (!context.mounted) return;
    if (update == null) {
      showAuthMessage(
        context,
        'Tienes la versión más reciente',
        type: AuthMessageType.success,
      );
      return;
    }
    final required = await UpdateService.isRequired(update);
    if (context.mounted) {
      await _showUpdate(context, update, required: required);
    }
  } catch (error) {
    if (context.mounted) showAuthMessage(context, error.toString());
  }
}

Future<void> _showUpdate(
  BuildContext context,
  AppUpdate update, {
  required bool required,
}) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: !required,
    enableDrag: !required,
    backgroundColor: AuthPalette.of(context).card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Brand.radiusLg)),
    ),
    builder: (_) => UpdateSheet(update: update, required: required),
  );
}

class UpdateSheet extends StatefulWidget {
  final AppUpdate update;

  /// La versión instalada ya no sirve: no se puede posponer.
  final bool required;

  const UpdateSheet({super.key, required this.update, required this.required});

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> {
  /// null: sin descargar; 0 a 1: descargando.
  double? _progress;
  File? _apk;
  String? _error;

  Future<void> _start() async {
    setState(() {
      _error = null;
      _progress = _apk == null ? 0 : null;
    });
    try {
      _apk ??= await UpdateService.download(
        widget.update,
        // Si cierra la hoja, la descarga se detiene.
        isCancelled: () => !mounted,
        onProgress: (value) {
          // Solo cuando cambia el porcentaje que se ve.
          if (mounted && (value * 100).floor() != (_progress! * 100).floor()) {
            setState(() => _progress = value);
          }
        },
      );
      if (!mounted) return;
      setState(() => _progress = null);
      await UpdateService.install(_apk!);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _progress = null;
        _error =
            error is UpdateException
                ? error.message
                : 'No se pudo actualizar. Inténtalo de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final update = widget.update;
    final progress = _progress;

    TextStyle text(double size, Color color, [FontWeight? weight]) => TextStyle(
      fontFamily: Brand.displayFont,
      fontSize: size,
      height: 1.4,
      fontWeight: weight,
      color: color,
    );

    return PopScope(
      canPop: !widget.required,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              PhosphorIconsRegular.rocketLaunch,
              size: 38,
              color: Brand.blue,
            ),
            const SizedBox(height: 10),
            Text(
              widget.required
                  ? 'Actualiza para continuar'
                  : 'Hay una versión nueva',
              textAlign: TextAlign.center,
              style: text(20, palette.title, FontWeight.w700),
            ),
            Text(
              'Connect Do ${update.version} · ${update.sizeLabel}',
              textAlign: TextAlign.center,
              style: text(13.5, palette.muted),
            ),
            if (update.notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              for (final note in update.notes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Icon(
                          PhosphorIconsBold.check,
                          size: 14,
                          color: Brand.green,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(note, style: text(14, palette.body)),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: text(13.5, Brand.danger, FontWeight.w600),
              ),
              const SizedBox(height: 10),
            ],
            if (progress != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress == 0 ? null : progress,
                  minHeight: 8,
                  color: Brand.blue,
                  backgroundColor: palette.fieldBorder,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Descargando… ${(progress * 100).floor()}%',
                textAlign: TextAlign.center,
                style: text(13.5, palette.body, FontWeight.w600),
              ),
            ] else
              GradientButton(
                text: _apk == null ? 'Actualizar' : 'Instalar',
                onPressed: _start,
              ),
            if (_apk != null) ...[
              const SizedBox(height: 8),
              Text(
                'Si Android lo pide, permite que Connect Do instale apps y '
                'vuelve a tocar Instalar.',
                textAlign: TextAlign.center,
                style: text(12.5, palette.muted),
              ),
            ],
            if (!widget.required)
              TextButton(
                onPressed: () {
                  UpdateService.snooze(update);
                  Navigator.pop(context);
                },
                child: Text(
                  progress != null ? 'Cancelar' : 'Después',
                  style: text(14, palette.muted, FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
