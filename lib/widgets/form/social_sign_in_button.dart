import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/core/api/huawei_auth_config.dart';
import 'package:connect_do/services/device_services.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/terms_widgets.dart';
import 'package:connect_do/widgets/form/google_sign_in_button.dart';
import 'package:connect_do/widgets/form/huawei_sign_in_button.dart';

/// Botón de entrada rápida según el teléfono:
/// - con servicios de Google: "Continuar con Google";
/// - Huawei sin Google: "Continuar con HUAWEI ID";
/// - sin ninguno de los dos: un aviso para usar el correo.
class SocialSignInButton extends StatelessWidget {
  final bool signUp;
  final bool enabled;
  final ValueChanged<bool>? onLoadingChanged;

  const SocialSignInButton({
    super.key,
    this.signUp = false,
    this.enabled = true,
    this.onLoadingChanged,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: DeviceServices.hasGoogleServices(),
      // Mientras se revisa (es casi inmediato) se asume Google.
      initialData: true,
      builder: (context, snapshot) {
        if (snapshot.data ?? true) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GoogleSignInButton(
                text: signUp ? 'Regístrate con Google' : 'Continuar con Google',
                signUp: signUp,
                enabled: enabled,
                onLoadingChanged: onLoadingChanged,
              ),
              const GoogleTermsNote(),
            ],
          );
        }

        if (HuaweiAuthConfig.isConfigured) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HuaweiSignInButton(
                text:
                    signUp
                        ? 'Regístrate con HUAWEI ID'
                        : 'Continuar con HUAWEI ID',
                enabled: enabled,
                onLoadingChanged: onLoadingChanged,
              ),
              const GoogleTermsNote(provider: 'HUAWEI ID'),
            ],
          );
        }

        return const _NoGoogleNote();
      },
    );
  }
}

class _NoGoogleNote extends StatelessWidget {
  const _NoGoogleNote();

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.fieldFill,
        borderRadius: BorderRadius.circular(Brand.radiusMd),
        border: Border.all(color: palette.fieldBorder),
      ),
      child: Row(
        children: [
          Icon(PhosphorIconsRegular.info, color: palette.muted, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tu teléfono no tiene los servicios de Google, así que no '
              'puedes entrar con Google. Usa tu correo y una contraseña.',
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 13,
                height: 1.4,
                color: palette.body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
