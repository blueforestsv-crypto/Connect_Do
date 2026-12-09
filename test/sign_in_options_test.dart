import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/screens/auth/register/verification_screen.dart';
import 'package:connect_do/services/auth_service.dart';
import 'package:connect_do/services/device_services.dart';
import 'package:connect_do/widgets/feed/verify_email_banner.dart';
import 'package:connect_do/widgets/form/social_sign_in_button.dart';

Widget _app(Widget child) =>
    MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => DeviceServices.debugHasGoogle = null);

  testWidgets('con servicios de Google se ofrece Google', (tester) async {
    DeviceServices.debugHasGoogle = true;
    await tester.pumpWidget(_app(const SocialSignInButton()));
    await tester.pumpAndSettle();

    expect(find.text('Continuar con Google'), findsOneWidget);
  });

  testWidgets('sin servicios de Google no se ofrece un botón que falla', (
    tester,
  ) async {
    DeviceServices.debugHasGoogle = false;
    await tester.pumpWidget(_app(const SocialSignInButton(signUp: true)));
    await tester.pumpAndSettle();

    expect(find.text('Regístrate con Google'), findsNothing);
    // Sin App ID de Huawei en las pruebas: queda el aviso de usar el correo.
    expect(find.textContaining('no tiene los servicios de Google'), findsOne);
  });

  testWidgets('"Entrar sin código" deja entrar sin el código', (tester) async {
    SharedPreferences.setMockInitialValues({
      AuthService.pendingVerificationKey: true,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: TextButton(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => const VerificationScreen(
                                email: 'ana@mail.com',
                              ),
                        ),
                      ),
                  child: const Text('abrir'),
                ),
              ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Entrar sin código'));
    await tester.tap(find.text('Entrar sin código'));
    await tester.pumpAndSettle();

    expect(find.byType(VerificationScreen), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AuthService.pendingVerificationKey), isFalse);
  });

  testWidgets('el aviso del inicio aparece solo si falta verificar', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'usuario_actual': jsonEncode({
        'email': 'ana@mail.com',
        'is_verified': false,
      }),
    });
    await tester.pumpWidget(_app(const VerifyEmailBanner()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Verifica tu correo'), findsOneWidget);

    SharedPreferences.setMockInitialValues({
      'usuario_actual': jsonEncode({
        'email': 'ana@mail.com',
        'is_verified': true,
      }),
    });
    await tester.pumpWidget(_app(const VerifyEmailBanner(key: Key('otra'))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Verifica tu correo'), findsNothing);
  });

  test('HUAWEI ID sin correo pide uno y luego deja pendiente verificarlo', () {
    return http.runWithClient(() async {
      await expectLater(
        AuthService.completeHuaweiSignIn('token-huawei'),
        throwsA(isA<HuaweiEmailRequired>()),
      );

      final result = await AuthService.completeHuaweiSignIn(
        'token-huawei',
        email: 'luis@mail.com',
      );
      expect(result.needsVerification, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AuthService.pendingVerificationKey), isTrue);
      expect(await AuthService.unverifiedEmail(), 'luis@mail.com');
    }, () => _huaweiServer());
  });
}

MockClient _huaweiServer() {
  return MockClient((request) async {
    if (request.url.path.endsWith('/auth/huawei')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['email'] == null) {
        return http.Response(
          jsonEncode({'detail': 'HUAWEI_EMAIL_REQUIRED'}),
          428,
        );
      }
      return http.Response(
        jsonEncode({
          'access_token': 'a',
          'refresh_token': 'r',
          'is_new_user': true,
          'needs_email_verification': true,
        }),
        200,
      );
    }
    if (request.url.path.endsWith('/auth/me')) {
      return http.Response(
        jsonEncode({
          'id': 'u1',
          'email': 'luis@mail.com',
          'first_name': 'Luis',
          'last_name': 'Pérez',
          'is_verified': false,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    return http.Response('{}', 200);
  });
}
