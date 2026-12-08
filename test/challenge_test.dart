import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/challenges/challenge_screen.dart';
import 'package:connect_do/screens/main_content/publication/newpublication_screen.dart';
import 'package:connect_do/services/push_service.dart';
import 'package:connect_do/widgets/profile/badges_list.dart';
import 'package:connect_do/widgets/publication_card.dart';

Map<String, dynamic> _post({
  Duration left = const Duration(days: 5, hours: 1),
  bool mine = false,
  bool closed = false,
  bool participating = false,
}) => {
  'id': 'reto',
  'author_id': 'tech',
  'type': 'challenge',
  'title': 'Diseña nuestro logo',
  'description': 'Necesitamos un logo fresco para una bebida nueva.',
  'visibility': 'public',
  'created_at': DateTime.now().toIso8601String(),
  'deadline_at': DateTime.now().add(left).toUtc().toIso8601String(),
  'prize': r'$100 y una entrevista',
  'participants_count': 2,
  'participating': participating,
  'is_mine': mine,
  'is_closed': closed,
  'author': {
    'first_name': 'Tech SV',
    'account_type': 'company',
    'company_verified': true,
  },
};

Map<String, dynamic> _work(String name, {bool winner = false}) => {
  'id': 'w-$name',
  'student_id': name,
  'student_name': name,
  'career': 'Diseño Gráfico',
  'university': 'UDB',
  'text': 'Mi propuesta usa frutas y colores vivos.',
  'link': 'https://behance.net/$name',
  'media_items': [],
  'is_winner': winner,
};

void main() {
  late Map<String, dynamic> post;
  Map<String, dynamic>? mine;
  late List<http.Request> requests;

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    bool company = false,
    Future<void> Function()? then,
  }) async {
    requests = [];
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'access_token': 't',
      'usuario_actual': jsonEncode({
        'id': 'me',
        'account_type': company ? 'company' : 'student',
      }),
    });

    final mock = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      Object body = [];
      if (path.endsWith('/finish')) {
        final ids = jsonDecode(request.body)['winner_ids'] as List;
        post = _post(mine: true, closed: true, left: const Duration(hours: -1));
        body = {
          'publication': post,
          'winners': [
            for (final id in ids)
              _work(id.toString().substring(2), winner: true),
          ],
        };
      } else if (path.endsWith('/submissions')) {
        body = [_work('Ana'), _work('Luis')];
      } else if (path.endsWith('/submission')) {
        mine = _work('Yo');
        post = _post(participating: true);
        body = mine!;
      } else if (path.startsWith('/challenges/')) {
        body = {
          'publication': post,
          'my_submission': mine,
          'winners': [
            if (post['is_closed'] == true) _work('Ana', winner: true),
          ],
        };
      } else if (path == '/publications') {
        body = post;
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
  }

  setUp(() {
    post = _post();
    mine = null;
  });

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('participar desde el feed', (tester) async {
    await show(
      tester,
      Scaffold(
        body: ListView(
          children: [PublicationCard(post: PublicationModel.fromJson(post))],
        ),
      ),
      then: () async {
        expect(find.text('Quedan 5 días'), findsOne);
        expect(find.text(r'Premio: $100 y una entrevista'), findsOne);

        await tapText(tester, 'Participar'); // abre el reto
        await tapText(tester, 'Participar'); // abre el formulario
        await tapText(tester, 'Enviar');
        expect(find.text('Escribe al menos 20 caracteres.'), findsOne);

        await tester.enterText(
          find.byType(TextField).first,
          'Mi propuesta usa frutas y colores vivos.',
        );
        await tapText(tester, 'Enviar');
        expect(find.text('Mi trabajo'), findsOne);
        expect(find.text('Editar mi trabajo'), findsOne);

        // Al volver, la tarjeta ya sabe que participo.
        await tester.pageBack().catchError((_) async {
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
        });
        await tester.pumpAndSettle();
        expect(find.text('Ver mi trabajo'), findsOne);
      },
    );

    final sent = requests.singleWhere((r) => r.method == 'PUT');
    expect(sent.url.path, '/challenges/reto/submission');
  });

  testWidgets('la empresa elige ganadores al terminar el plazo', (
    tester,
  ) async {
    post = _post(mine: true, left: const Duration(hours: -1));
    await show(
      tester,
      const ChallengeScreen(challengeId: 'reto'),
      company: true,
      then: () async {
        expect(find.text('Trabajos recibidos (2)'), findsOne);
        expect(find.text('Terminar sin ganadores'), findsOne);

        // Tocar el trabajo lo elige.
        await tester.tap(
          find.text('Mi propuesta usa frutas y colores vivos.').first,
        );
        await tester.pumpAndSettle();
        await tapText(tester, 'Confirmar ganadores (1)');
        expect(find.textContaining('Ana recibirá la insignia'), findsOne);
        await tester.tap(find.text('Confirmar'));
        await tester.pumpAndSettle();
        expect(find.text('Ganador'), findsOne);
      },
    );

    final finish = requests.singleWhere((r) => r.url.path.endsWith('/finish'));
    expect(jsonDecode(finish.body), {
      'winner_ids': ['w-Ana'],
    });
  });

  testWidgets('la empresa no elige antes de que termine el plazo', (
    tester,
  ) async {
    post = _post(mine: true);
    await show(
      tester,
      const ChallengeScreen(challengeId: 'reto'),
      company: true,
    );
    expect(find.text('Trabajos recibidos (2)'), findsOne);
    expect(find.textContaining('cuando termine el plazo'), findsOne);
    expect(find.textContaining('ganadores ('), findsNothing);
  });

  testWidgets('reto terminado: se ven los ganadores y no se participa', (
    tester,
  ) async {
    post = _post(closed: true, left: const Duration(days: -1));
    await show(tester, const ChallengeScreen(challengeId: 'reto'));

    expect(find.text('Ganador'), findsOne);
    expect(find.text('Ana'), findsOne);
    expect(find.text('Participar'), findsNothing);
  });

  testWidgets('la empresa publica un reto', (tester) async {
    await show(
      tester,
      NewPublicationScreen(onBackToFeed: () {}),
      company: true,
      then: () async {
        await tapText(tester, 'Reto');
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Diseña nuestro logo');
        await tester.enterText(fields.at(1), 'Un logo fresco para una bebida.');
        await tapText(tester, '7 días');
        await tapText(tester, 'Publicar');
      },
    );

    final sent = jsonDecode(
      requests
          .singleWhere(
            (r) => r.method == 'POST' && r.url.path == '/publications',
          )
          .body,
    );
    expect(sent['type'], 'challenge');
    expect(sent['challenge_days'], 7);
    expect(sent['visibility'], 'public');
    expect(sent.containsKey('response_days'), isFalse);
  });

  testWidgets('insignias del perfil', (tester) async {
    await show(
      tester,
      const Scaffold(
        body: BadgesList(
          badges: [
            {
              'title': 'Diseña nuestro logo',
              'company': 'Tech SV',
              'date': '2026-12-08T10:00:00Z',
            },
          ],
        ),
      ),
    );
    expect(find.text('Ganó el reto de Tech SV · 2026'), findsOne);
  });

  test('el push de un reto abre el reto', () {
    expect(
      PushService.destinationFor({
        'type': 'challenge',
        'related_publication_id': 'reto',
      }),
      isA<ChallengeScreen>(),
    );
  });
}
