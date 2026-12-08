import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/interview_model.dart';
import 'package:connect_do/screens/applications/my_applications_screen.dart';

import 'jobs_flow_test.dart' show application;

final _slots = [
  DateTime.now().add(const Duration(days: 2)),
  DateTime.now().add(const Duration(days: 3)),
];

Map<String, dynamic> _withInterview(String status, {String? startsAt}) => {
  ...application(status: 'interview'),
  'interview': {
    'status': status,
    'slots': [for (final s in _slots) s.toUtc().toIso8601String()],
    'starts_at': startsAt,
    'duration_minutes': 30,
    'mode': 'video',
    'place': 'https://meet.google.com/abc',
    'note': 'Hablarás con Laura.',
    'reply': null,
  },
};

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: MyApplicationsScreen()));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'access_token': 'token'});
  });

  test('la hora y el enlace del calendario', () {
    expect(
      InterviewModel.format(DateTime(2026, 12, 8, 15, 5)),
      'mar 8 dic, 3:05 p. m.',
    );
    expect(
      InterviewModel.format(DateTime(2026, 12, 8)),
      'mar 8 dic, 12:00 a. m.',
    );
    final interview = InterviewModel(
      status: 'confirmed',
      slots: const [],
      startsAt: DateTime.utc(2026, 12, 8, 21),
      durationMinutes: 30,
      mode: 'video',
      place: 'javascript:alert(1)',
    );
    expect(interview.link, isNull);
    expect(
      interview.calendarUri('Entrevista').queryParameters['dates'],
      '20261208T210000Z/20261208T213000Z',
    );
  });

  testWidgets('elegir un horario lo confirma', (tester) async {
    Map? sent;
    final mock = MockClient((request) async {
      if (request.method == 'POST') {
        expect(
          request.url.path,
          endsWith('/applications/app-1/interview/answer'),
        );
        sent = jsonDecode(request.body) as Map;
        return http.Response(
          jsonEncode(
            _withInterview('confirmed', startsAt: sent!['slot'] as String),
          ),
          200,
        );
      }
      return http.Response(jsonEncode([_withInterview('proposed')]), 200);
    });

    await http.runWithClient(() async {
      await _open(tester);
      expect(find.text('Elige tu horario'), findsOneWidget);
      expect(find.text('Hablarás con Laura.'), findsOneWidget);

      await tester.tap(find.text(InterviewModel.format(_slots[1])));
      await tester.pumpAndSettle();
      expect(sent, isNull); // primero pregunta
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();

      expect(
        DateTime.parse(sent!['slot'] as String).isAtSameMomentAs(_slots[1]),
        isTrue,
      );
      expect(find.text('Entrar a la videollamada'), findsOneWidget);
      expect(find.text('Agregar a mi calendario'), findsOneWidget);
      expect(find.text('Ninguno me queda'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }, () => mock);
  });

  testWidgets('ninguno me queda manda el mensaje', (tester) async {
    Map? sent;
    final mock = MockClient((request) async {
      if (request.method == 'POST') {
        sent = jsonDecode(request.body) as Map;
        return http.Response(jsonEncode(_withInterview('declined')), 200);
      }
      return http.Response(jsonEncode([_withInterview('proposed')]), 200);
    });

    await http.runWithClient(() async {
      await _open(tester);
      await tester.tap(find.text('Ninguno me queda'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Mejor el viernes');
      await tester.tap(find.text('Avisar'));
      await tester.pumpAndSettle();

      expect(sent!['slot'], isNull);
      expect(sent!['reply'], 'Mejor el viernes');
      expect(find.textContaining('Espera nuevos horarios'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }, () => mock);
  });

  testWidgets('si alguien tomó la hora, se explica', (tester) async {
    final mock = MockClient((request) async {
      if (request.method == 'POST') {
        return http.Response(
          jsonEncode({'detail': 'Alguien más tomó ese horario. Elige otro.'}),
          409,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(jsonEncode([_withInterview('proposed')]), 200);
    });

    await http.runWithClient(() async {
      await _open(tester);
      await tester.tap(find.text(InterviewModel.format(_slots[0])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tomó ese horario'), findsOneWidget);
      expect(find.text('Elige tu horario'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }, () => mock);
  });
}
