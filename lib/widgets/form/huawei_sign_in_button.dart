import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/screens/auth/register/verification_screen.dart';
import 'package:connect_do/screens/main_content/home/home_screen.dart';
import 'package:connect_do/services/auth_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';

/// "Continuar con HUAWEI ID": para teléfonos Huawei sin servicios de Google.
/// Sirve para registrarse y para iniciar sesión.
class HuaweiSignInButton extends StatefulWidget {
  final String text;
  final ValueChanged<bool>? onLoadingChanged;
  final bool enabled;

  const HuaweiSignInButton({
    super.key,
    this.text = 'Continuar con HUAWEI ID',
    this.onLoadingChanged,
    this.enabled = true,
  });

  static const Color huaweiRed = Color(0xFFCF0A2C);

  @override
  State<HuaweiSignInButton> createState() => _HuaweiSignInButtonState();
}

class _HuaweiSignInButtonState extends State<HuaweiSignInButton> {
  bool _isLoading = false;

  void _setLoading(bool value) {
    if (!mounted) return;
    setState(() => _isLoading = value);
    widget.onLoadingChanged?.call(value);
  }

  Future<void> _signIn() async {
    _setLoading(true);

    try {
      final idToken = await AuthService.huaweiIdToken();
      if (idToken == null) {
        _setLoading(false);
        return;
      }

      HuaweiSignInResult result;
      try {
        result = await AuthService.completeHuaweiSignIn(idToken);
      } on HuaweiEmailRequired {
        if (!mounted) return;
        final email = await _askEmail();
        if (email == null) {
          _setLoading(false);
          return;
        }
        result = await AuthService.completeHuaweiSignIn(idToken, email: email);
      }

      await _continue(result);
    } catch (e) {
      if (!mounted) return;
      _setLoading(false);
      showSignInProblem(
        context,
        e is AuthException
            ? e.message
            : 'No pudimos entrar con HUAWEI ID. Inténtalo de nuevo.',
      );
    }
  }

  /// Cuenta Huawei sin correo (creada con número de teléfono).
  Future<String?> _askEmail() {
    return showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AuthPalette.of(context).card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Brand.radiusLg),
        ),
      ),
      builder: (_) => const _EmailSheet(),
    );
  }

  Future<void> _continue(HuaweiSignInResult result) async {
    if (!mounted) return;

    if (result.needsVerification) {
      final email = await AuthService.unverifiedEmail() ?? '';
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => VerificationScreen(email: email)),
        (route) => false,
      );
      return;
    }

    showAuthMessage(
      context,
      result.isNewUser
          ? '¡Cuenta creada! Bienvenido a Connect Do.'
          : '¡Hola de nuevo!',
      type: AuthMessageType.success,
    );
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final canTap = widget.enabled && !_isLoading;

    return SizedBox(
      width: double.infinity,
      height: Brand.fieldHeight,
      child: OutlinedButton(
        onPressed: canTap ? _signIn : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.card,
          foregroundColor: palette.title,
          disabledForegroundColor: palette.muted,
          side: BorderSide(color: palette.fieldBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Brand.radiusMd),
          ),
        ),
        child:
            _isLoading
                ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: HuaweiSignInButton.huaweiRed,
                  ),
                )
                : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      PhosphorIconsFill.userCircle,
                      color: HuaweiSignInButton.huaweiRed,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        widget.text,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: Brand.displayFont,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
      ),
    );
  }
}

class _EmailSheet extends StatefulWidget {
  const _EmailSheet();

  @override
  State<_EmailSheet> createState() => _EmailSheetState();
}

class _EmailSheetState extends State<_EmailSheet> {
  final _controller = TextEditingController();
  String? _error;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _controller.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _error = 'Escribe un correo válido.');
      return;
    }
    Navigator.pop(context, email);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Falta tu correo',
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: palette.title,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tu cuenta de Huawei no comparte un correo. Escríbelo para '
            'crear tu cuenta; puedes verificarlo ahora o más tarde.',
            style: TextStyle(
              fontFamily: Brand.displayFont,
              height: 1.4,
              color: palette.body,
            ),
          ),
          const SizedBox(height: 16),
          AuthTextField(
            controller: _controller,
            label: 'Correo electrónico',
            hint: 'tu.correo@gmail.com',
            icon: PhosphorIconsRegular.envelopeSimple,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            errorText: _error,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          GradientButton(text: 'Continuar', onPressed: _submit),
        ],
      ),
    );
  }
}
