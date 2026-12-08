import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/applications/my_applications_screen.dart';
import 'package:connect_do/screens/applications/received_applications_screen.dart';
import 'package:connect_do/screens/main_content/publication/edit_publication_screen.dart';
import 'package:connect_do/widgets/publication_card.dart';

Map<String, dynamic> _offer({bool mine = false, Object? match}) => {
  'id': 'job-$mine-${match == null}',
  'type': 'job',
  'title': 'Desarrollador Flutter',
  'description': 'Buscamos estudiantes con ganas de aprender.',
  'visibility': 'public',
  'created_at': DateTime.now().toIso8601String(),
  'author': {'first_name': 'Tech SV', 'account_type': 'company'},
  'is_mine': mine,
  'skills': ['Flutter', 'SQL'],
  'response_days': 3,
  'match': match,
};

Map<String, dynamic> _application(
  String id, {
  required Duration left,
  String status = 'new',
  bool answered = false,
}) => {
  'id': id,
  'publication_id': 'p-$id',
  'student_id': 'ana',
  'company_id': 'tech',
  'status': status,
  'created_at': DateTime.now().toIso8601String(),
  'updated_at': DateTime.now().toIso8601String(),
  'respond_by': DateTime.now().add(left).toUtc().toIso8601String(),
  'responded_at': answered ? DateTime.now().toUtc().toIso8601String() : null,
  'match_percent': 67,
  'publication': {'title': 'Oferta $id', 'type': 'job'},
  'student': {'first_name': 'Ana', 'last_name': 'López'},
  'company': {'first_name': 'Tech SV', 'last_name': ''},
};

void main() {
  Future<List<http.Request>> show(
    WidgetTester tester,
    Widget screen, {
    Future<void> Function()? then,
  }) async {
    final requests = <http.Request>[];
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'access_token': 't',
      'usuario_actual': jsonEncode({'id': 'me', 'account_type': 'student'}),
    });

    final mock = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      Object body = [];
      if (path.startsWith('/applications/')) {
        body = [
          _application('a', left: const Duration(days: 2)),
          _application('b', left: const Duration(days: -1)),
          _application('c', left: const Duration(days: 1), answered: true),
        ];
      } else if (request.method == 'PATCH') {
        body = _offer(mine: true);
      }
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpAndSettle();
      await then?.call();
    }, () => mock);
    return requests;
  }

  Widget card(Map<String, dynamic> offer) => Scaffold(
    body: ListView(
      children: [PublicationCard(post: PublicationModel.fromJson(offer))],
    ),
  );

  testWidgets('la oferta dice qué tanto cumplo y cuándo responden', (
    tester,
  ) async {
    await show(
      tester,
      card(
        _offer(
          match: {
            'percent': 50,
            'matched': ['Flutter'],
            'missing': ['SQL'],
          },
        ),
      ),
    );

    expect(find.text('Responde en 3 días'), findsOne);
    expect(find.text('Vas 50% con esta oferta'), findsOne);
    expect(find.textContaining('Tienes: Flutter'), findsOne);
    expect(find.textContaining('Te falta: SQL'), findsOne);
  });

  testWidgets('sin compatibilidad solo se listan las habilidades', (
    tester,
  ) async {
    await show(tester, card(_offer(mine: true)));

    expect(find.text('Buscan: Flutter, SQL'), findsOne);
    expect(find.textContaining('con esta oferta'), findsNothing);
  });

  testWidgets('mis postulaciones muestran el plazo de respuesta', (
    tester,
  ) async {
    await show(tester, const MyApplicationsScreen());

    expect(find.textContaining('Te responden antes del'), findsOne);
    expect(find.text('No respondió a tiempo'), findsOne);
    expect(find.text('Ya te respondieron'), findsOne);
  });

  testWidgets('la empresa ve plazo y compatibilidad de cada postulante', (
    tester,
  ) async {
    await show(tester, const ReceivedApplicationsScreen());

    expect(find.textContaining('Responde antes del'), findsOne);
    expect(find.text('Plazo vencido'), findsOne);
    expect(find.text('67% compatible'), findsNWidgets(3));
  });

  testWidgets('al editar se guardan habilidades, incluso sin confirmar', (
    tester,
  ) async {
    final requests = await show(
      tester,
      EditPublicationScreen(
        post: PublicationModel.fromJson(_offer(mine: true)),
      ),
      then: () async {
        final field = find.widgetWithText(
          TextField,
          'Ej. Excel, Flutter, Inglés',
        );
        await tester.enterText(field, 'Git, flutter,');
        await tester.pumpAndSettle();
        expect(find.widgetWithText(InputChip, 'Git'), findsOne);
        // "flutter" ya estaba: no se repite.
        expect(find.byType(InputChip), findsNWidgets(3));

        await tester.enterText(field, 'Inglés');
        await tester.tap(find.text('7 días'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Guardar cambios'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar cambios'));
        await tester.pumpAndSettle();
      },
    );

    final saved = jsonDecode(
      requests.singleWhere((r) => r.method == 'PATCH').body,
    );
    expect(saved['skills'], ['Flutter', 'SQL', 'Git', 'Inglés']);
    expect(saved['response_days'], 7);
  });
}
