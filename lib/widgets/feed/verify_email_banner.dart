import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/screens/auth/register/verification_screen.dart';
import 'package:connect_do/services/auth_service.dart';
import 'package:connect_do/theme/brand.dart';

/// Aviso en el inicio para quien eligió "Entrar sin código". Desaparece
/// cuando el correo queda verificado; la X lo oculta hasta reabrir la app.
class VerifyEmailBanner extends StatefulWidget {
  const VerifyEmailBanner({super.key});

  @override
  State<VerifyEmailBanner> createState() => _VerifyEmailBannerState();
}

class _VerifyEmailBannerState extends State<VerifyEmailBanner> {
  static bool _dismissed = false;

  String? _email;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  Future<void> _load({bool refresh = false}) async {
    if (_dismissed) return;
    // Puede haberlo verificado en otro teléfono.
    if (refresh) await AuthService.refreshAccount();
    final email = await AuthService.unverifiedEmail();
    if (mounted) setState(() => _email = email);
  }

  Future<void> _verify() async {
    final email = _email;
    if (email == null) return;

    setState(() => _sending = true);
    String? debugCode;
    String? error;
    try {
      debugCode = await AuthService.requestVerificationCode(email);
    } catch (e) {
      error = e.toString();
    }
    if (!mounted) return;
    setState(() => _sending = false);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => VerificationScreen(
              email: email,
              debugCode: debugCode,
              initialError: error,
            ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed || _email == null) return const SizedBox.shrink();

    final palette = AuthPalette.of(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: Brand.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Brand.radiusMd),
        border: Border.all(color: Brand.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            PhosphorIconsRegular.envelopeSimple,
            color: Brand.warning,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Verifica tu correo para proteger tu cuenta y poder '
              'recuperarla si olvidas tu contraseña.',
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 13,
                height: 1.35,
                color: palette.body,
              ),
            ),
          ),
          TextButton(
            onPressed: _sending ? null : _verify,
            child: Text(
              _sending ? 'Enviando…' : 'Verificar',
              style: const TextStyle(
                fontFamily: Brand.displayFont,
                fontWeight: FontWeight.w700,
                color: Brand.blue,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Ocultar',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _dismissed = true),
            icon: Icon(PhosphorIconsRegular.x, size: 18, color: palette.muted),
          ),
        ],
      ),
    );
  }
}
