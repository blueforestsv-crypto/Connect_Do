import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';

/// Dirección de Connect It (el panel web de empresas). Vacía mientras no esté
/// publicado; se pone con --dart-define=CONNECT_IT_URL=https://...
const _connectItUrl = String.fromEnvironment('CONNECT_IT_URL');

/// Abre Connect It; si aún no está publicado, explica qué será.
Future<void> openConnectIt(BuildContext context) async {
  if (_connectItUrl.isNotEmpty) {
    final opened = await launchUrl(
      Uri.parse(_connectItUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      showAuthMessage(context, 'No se pudo abrir Connect It.');
    }
    return;
  }

  final palette = AuthPalette.of(context);
  await showAppSheet<void>(
    context: context,
    backgroundColor: palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Brand.radiusLg)),
    ),
    builder:
        (sheetContext) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                PhosphorIconsRegular.desktop,
                size: 36,
                color: Brand.blue,
              ),
              const SizedBox(height: 12),
              Text(
                'Connect It llega pronto',
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.title,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Desde la web podrás gestionar tus vacantes, mover candidatos '
                'por etapas y buscar talento.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  height: 1.4,
                  color: palette.body,
                ),
              ),
              const SizedBox(height: 18),
              GradientButton(
                text: 'Entendido',
                onPressed: () => Navigator.pop(sheetContext),
              ),
            ],
          ),
        ),
  );
}
