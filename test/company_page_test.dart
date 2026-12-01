import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/screens/people/user_profile_screen.dart';

/// Las empresas son páginas: se siguen, no se conectan.
void main() {
  Future<void> openProfile(
    WidgetTester tester,
    Map<String, dynamic> profile, {
    String myAccountType = 'student',
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'access_token': 'token',
      'usuario_actual': jsonEncode({'id': 'me', 'account_type': myAccountType}),
    });

    final mock = MockClient((request) async {
      if (request.url.path.contains('/profiles/')) {
        return http.Response(jsonEncode(profile), 200);
      }
      return http.Response('[]', 200);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(home: UserProfileScreen(userId: profile['user_id'])),
      );
      await tester.pumpAndSettle();
    }, () => mock);
  }

  testWidgets('página de empresa: Seguir y escribir, sin Conectar', (
    tester,
  ) async {
    await openProfile(tester, {
      'user_id': 'tech',
      'first_name': 'Tech SV',
      'last_name': '',
      'is_me': false,
      'contact_status': 'none',
      'account_type': 'company',
      'accepts_messages': true,
      'is_following': false,
    });

    expect(find.text('Conectar'), findsNothing);
    expect(find.text('Seguir'), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.chatCircle), findsOneWidget);
  });

  testWidgets('una empresa que mira a un estudiante tampoco conecta', (
    tester,
  ) async {
    await openProfile(tester, {
      'user_id': 'ana',
      'first_name': 'Ana',
      'last_name': 'López',
      'is_me': false,
      'contact_status': 'none',
      'account_type': 'student',
      'accepts_messages': false,
      'is_following': true,
    }, myAccountType: 'company');

    expect(find.text('Conectar'), findsNothing);
    expect(find.text('Siguiendo'), findsOneWidget);
  });

  testWidgets('entre estudiantes se sigue pudiendo conectar', (tester) async {
    await openProfile(tester, {
      'user_id': 'luis',
      'first_name': 'Luis',
      'last_name': 'Pérez',
      'is_me': false,
      'contact_status': 'none',
      'account_type': 'student',
    });

    expect(find.text('Conectar'), findsOneWidget);
  });
}
