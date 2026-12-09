import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/screens/daily/ranking_screen.dart';
import 'package:connect_do/widgets/daily/daily_card.dart';

Map<String, dynamic> _daily({int? answer, int streak = 2, bool risk = true}) =>
    {
      'day': '2026-12-09',
      'question': '¿Playa o montaña?',
      'options': ['Playa 🏖️', 'Montaña 🏔️'],
      'my_answer': answer,
      'results': answer == null ? null : [3, 1],
      'total': answer == null ? null : 4,
      'friends': [
        if (answer != null)
          {'id': 'luis', 'name': 'Luis Pérez', 'photo': null, 'option': 0},
      ],
      'streak': {'current': streak, 'best': 5, 'at_risk': risk},
    };

http.Response _json(Object data, [int code = 200]) => http.Response(
  jsonEncode(data),
  code,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late List<Object?> answers;

  setUp(() {
    SharedPreferences.setMockInitialValues({'access_token': 't'});
    answers = [];
  });

  MockClient mock() => MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/daily/answer')) {
      final option = jsonDecode(request.body)['option'] as int;
      answers.add(option);
      return _json(_daily(answer: option, streak: 3, risk: false));
    }
    if (path.endsWith('/daily')) return _json(_daily());
    if (path.endsWith('/rankings/universities')) {
      return _json({
        'week_start': '2026-12-07',
        'entries': [
          {'rank': 1, 'university': 'UCA', 'points': 30, 'students': 4},
          {'rank': 2, 'university': 'UES', 'points': 12, 'students': 3},
        ],
        'mine': {
          'rank': 2,
          'university': 'UES',
          'points': 12,
          'students': 3,
          'my_points': 5,
        },
        'points': {'application': 5, 'daily': 1},
      });
    }
    return _json({});
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(400, 900),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(body: ListView(children: [child])),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('responder muestra cómo votaron y sube la racha', (tester) async {
    await http.runWithClient(() async {
      await pump(tester, const DailyCard());
      expect(find.text('¿Playa o montaña?'), findsOneWidget);
      expect(find.text('🔥 2 días'), findsOneWidget);
      expect(find.textContaining('no perder tu racha'), findsOneWidget);
      expect(find.text('75%'), findsNothing);

      await tester.tap(find.text('Playa 🏖️'));
      await tester.pumpAndSettle();
      expect(answers, [0]);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('🔥 3 días'), findsOneWidget);
      expect(find.byTooltip('Luis Pérez'), findsOneWidget);

      // Ya respondida: tocar otra opción no hace nada.
      await tester.tap(find.text('Montaña 🏔️'));
      await tester.pumpAndSettle();
      expect(answers, [0]);
    }, mock);
  });

  testWidgets('con letra grande no se desborda', (tester) async {
    await http.runWithClient(() async {
      await pump(tester, const DailyCard(), scale: 2);
      expect(tester.takeException(), isNull);
    }, mock);
  });

  testWidgets('a las empresas no les aparece', (tester) async {
    SharedPreferences.setMockInitialValues({
      'access_token': 't',
      'usuario_actual': jsonEncode({'account_type': 'company'}),
    });
    await http.runWithClient(() async {
      await pump(tester, const DailyCard());
      expect(find.text('La del día'), findsNothing);
    }, mock);
  });

  testWidgets('el ranking muestra mi universidad y el puesto', (tester) async {
    await http.runWithClient(() async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: RankingScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Va en el puesto #2 con 12 puntos'), findsOneWidget);
      expect(find.text('Tú aportaste 5 puntos.'), findsOneWidget);
      expect(find.text('🥇'), findsOneWidget);
      expect(find.text('30 pts'), findsOneWidget);
      expect(find.text('Postularse'), findsOneWidget);
    }, mock);
  });
}
