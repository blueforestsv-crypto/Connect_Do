import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/main_content/home/feed_screen.dart';
import 'package:connect_do/widgets/ads/promote_sheet.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/publication_card.dart';

Map<String, dynamic> _post(String id, {String type = 'general'}) => {
  'id': id,
  'type': type,
  'title': type == 'job' ? 'Desarrollador Flutter' : '',
  'description': 'Publicación $id',
  'visibility': 'public',
  'created_at': DateTime.now().toIso8601String(),
  'author_id': 'empresa',
  'author': {
    'first_name': 'Tech',
    'last_name': 'SV',
    'account_type': 'company',
  },
};

Map<String, dynamic> _ad() => {
  ..._post('anuncio'),
  'description': 'Ven a conocernos',
  'ad': {
    'id': 'ad1',
    'campaign_id': 'c1',
    'objective': 'reach',
    'cta': 'Ver más',
  },
};

http.Response _json(Object data, [int code = 200]) => http.Response(
  jsonEncode(data),
  code,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  late List<(String, String, Object?)> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({'access_token': 't'});
    calls = [];
  });

  MockClient mock() => MockClient((request) async {
    final path = request.url.path;
    final body = request.body.isEmpty ? null : jsonDecode(request.body);
    calls.add((request.method, path, body));
    if (path.endsWith('/ads/serve')) return _json([_ad()]);
    if (path.endsWith('/ads/audience-estimate')) {
      final some = request.url.queryParametersAll['universities'] != null;
      return _json({
        'people': some ? 3 : 10,
        'universities': ['UES', 'UCA'],
        'careers': ['Derecho'],
        'academic_levels': [],
      });
    }
    if (path.endsWith('/ads/campaigns')) return _json({'id': 'c1'}, 201);
    if (path.contains('/ads/') && path.endsWith('/click')) {
      return http.Response('', 204);
    }
    if (path.endsWith('/publications')) {
      return _json([for (var i = 1; i <= 4; i++) _post('p$i')]);
    }
    if (path.endsWith('/publications/anuncio')) return _json(_ad());
    if (path.endsWith('/applications/me')) return _json([]);
    if (path.endsWith('/people/suggestions')) return _json([]);
    return _json({});
  });

  List<String> clicks() => [
    for (final (method, path, _) in calls)
      if (method == 'POST' && path.endsWith('/click')) path.split('/')[2],
  ];

  testWidgets('el anuncio va entre las publicaciones y cuenta el clic', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(home: FeedScreen(scrollController: controller)),
      );
      await tester.pumpAndSettle();

      double y(Finder f) => tester.getTopLeft(f).dy;
      final ad = y(find.text('Patrocinado'));
      expect(y(find.text('Publicación p3')), lessThan(ad));
      expect(y(find.text('Publicación p4')), greaterThan(ad));
      expect(clicks(), isEmpty);

      await tester.tap(find.text('Ver más'));
      await tester.pumpAndSettle();
      expect(clicks(), ['ad1']);
    }, mock);
  });

  testWidgets('promocionar una oferta', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final job = PublicationModel.fromJson({..._post('job1', type: 'job')});

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showPromoteSheet(context, job),
                    child: const Text('abrir'),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Tamaño estimado: 10 personas'), findsOneWidget);

      await tester.tap(find.text('UES'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Tamaño estimado: 3 personas'), findsOneWidget);

      await tester.tap(find.text('\$5'));
      await tester.tap(find.text('14 días'));
      await tester.pumpAndSettle();
      expect(find.text('Hasta 35000 vistas por \$70 en total'), findsOneWidget);

      final send = find.widgetWithText(GradientButton, 'Promocionar');
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();

      final (_, _, body as Map) = calls.lastWhere(
        (call) => call.$1 == 'POST' && call.$2.endsWith('/ads/campaigns'),
      );
      expect(body['objective'], 'applications');
      expect(body['budget_cents'], 500);
      expect(body['placements'], ['feed', 'jobs']);
      expect(body['audience']['universities'], ['UES']);
      final ends = DateTime.parse(body['ends_at'] as String);
      expect(ends.difference(DateTime.now()).inDays, 13);
      expect(find.textContaining('está en revisión'), findsOneWidget);
    }, mock);
  });

  testWidgets('solo la empresa ve "Promocionar" en lo suyo', (tester) async {
    Future<void> menu(Map<String, dynamic> json) async {
      // Cierra el menú anterior.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                PublicationCard(
                  post: PublicationModel.fromJson(json),
                  onDelete: () {},
                  onHide: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Opciones'));
      await tester.pumpAndSettle();
    }

    await http.runWithClient(() async {
      await menu({..._post('mio'), 'is_mine': true});
      expect(find.text('Promocionar'), findsOneWidget);

      await menu({
        ..._post('mio'),
        'is_mine': true,
        'author': {'first_name': 'Ana', 'account_type': 'student'},
      });
      expect(find.text('Promocionar'), findsNothing);
    }, mock);
  });
}
