import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/screens/main_content/home/feed_screen.dart';
import 'package:connect_do/widgets/feed/people_suggestions.dart';

const _people = [
  {'id': 'rosa', 'name': 'Rosa Campos', 'reason': '2 contactos en común'},
  {'id': 'juan', 'name': 'Juan Pérez', 'career': 'Derecho'},
];

Map<String, dynamic> _post(int i) => {
  'id': 'p$i',
  'type': 'general',
  'description': 'Publicación número $i',
  'visibility': 'public',
  'created_at': DateTime.now().toIso8601String(),
  'author': {'first_name': 'Ana', 'last_name': 'López'},
};

http.Response _json(Object data, [int code = 200]) => http.Response(
  jsonEncode(data),
  code,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late List<String> requests;
  late bool fail;
  late List<Map<String, dynamic>> posts;

  setUp(() {
    SharedPreferences.setMockInitialValues({'access_token': 't'});
    requests = [];
    fail = false;
    posts = [];
  });

  MockClient mock() => MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/people/suggestions')) return _json(_people);
    if (request.method == 'POST' && path.contains('/contacts/requests/')) {
      requests.add(path.split('/').last);
      return fail ? _json({'detail': 'no'}, 429) : _json({'id': 'r1'}, 201);
    }
    if (path.endsWith('/publications')) return _json(posts);
    if (path.endsWith('/applications/me')) return _json([]);
    return _json({});
  });

  Widget carousel({double scale = 1}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(body: ListView(children: const [PeopleSuggestions()])),
    ),
  );

  Future<void> openFeed(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: FeedScreen(scrollController: controller)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('conectar envía la solicitud una sola vez', (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(carousel());
      await tester.pumpAndSettle();
      expect(find.text('2 contactos en común'), findsOneWidget);
      expect(find.text('Derecho'), findsOneWidget);

      await tester.tap(find.text('Conectar').first);
      await tester.pumpAndSettle();
      expect(requests, ['rosa']);
      expect(find.text('Enviada'), findsOneWidget);
      expect(find.text('Conectar'), findsOneWidget);
    }, mock);
  });

  testWidgets('si falla, se puede volver a intentar', (tester) async {
    fail = true;
    await http.runWithClient(() async {
      await tester.pumpWidget(carousel());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conectar').first);
      await tester.pumpAndSettle();
      expect(find.text('No se pudo enviar la solicitud.'), findsOneWidget);
      expect(find.text('Conectar'), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }, mock);
  });

  testWidgets('quitar a alguien se recuerda', (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(carousel());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar a Rosa Campos'));
      await tester.pumpAndSettle();
      expect(find.text('Rosa Campos'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(carousel());
      await tester.pumpAndSettle();
      expect(find.text('Rosa Campos'), findsNothing);
      expect(find.text('Juan Pérez'), findsOneWidget);
    }, mock);
  });

  testWidgets('con letra grande no se desborda', (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(carousel(scale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Rosa Campos'), findsOneWidget);
    }, mock);
  });

  testWidgets('en el inicio va después de la segunda publicación', (
    tester,
  ) async {
    posts = [for (var i = 1; i <= 3; i++) _post(i)];
    await http.runWithClient(() async {
      await openFeed(tester);
      double y(Finder f) => tester.getTopLeft(f).dy;
      final people = y(find.text('Personas que quizá conozcas'));
      expect(y(find.textContaining('número 2')), lessThan(people));
      expect(y(find.textContaining('número 3')), greaterThan(people));

      // Al filtrar no aparece.
      await tester.tap(find.text('Siguiendo'));
      await tester.pumpAndSettle();
      expect(find.text('Personas que quizá conozcas'), findsNothing);
      expect(find.textContaining('número 3'), findsOneWidget);
    }, mock);
  });

  testWidgets('sin publicaciones también se ve', (tester) async {
    await http.runWithClient(() async {
      await openFeed(tester);
      expect(find.text('Personas que quizá conozcas'), findsOneWidget);
      expect(find.text('Todavía no hay publicaciones'), findsOneWidget);
    }, mock);
  });
}
