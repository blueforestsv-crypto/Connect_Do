import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/media/media_viewer_screen.dart';
import 'package:connect_do/services/incoming_service.dart';
import 'package:connect_do/utils/links.dart';
import 'package:connect_do/widgets/chat/message_text.dart';
import 'package:connect_do/widgets/publication_card.dart';

const _id = '11111111-2222-3333-4444-555555555555';
const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

Map<String, dynamic> _post({
  String id = _id,
  String visibility = 'public',
  Map<String, dynamic> extra = const {},
}) => {
  'id': id,
  'type': 'general',
  'title': 'Concierto gratis',
  'description': 'Concierto gratis este viernes',
  'visibility': visibility,
  'created_at': DateTime.now().toIso8601String(),
  'author_id': 'rosa',
  'author': {'first_name': 'Rosa', 'last_name': 'Campos'},
  ...extra,
};

http.Response _json(Object data, [int code = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  code,
  headers: {'content-type': 'application/json'},
);

void main() {
  late List<(String, Map<String, dynamic>)> posts;
  late Set<String> failing;

  setUp(() {
    SharedPreferences.setMockInitialValues({'access_token': 't'});
    posts = [];
    failing = {};
  });

  MockClient mock() => MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'POST') {
      if (failing.any(path.contains)) return _json({'detail': 'no'}, 500);
      posts.add((path, jsonDecode(request.body) as Map<String, dynamic>));
      return _json({'id': 'm1', ..._post()}, 201);
    }
    if (path.endsWith('/chats/conversations')) {
      return _json([
        {
          'contact': {'id': 'ana', 'first_name': 'Ana', 'last_name': 'López'},
        },
      ]);
    }
    if (path.endsWith('/groups')) {
      return _json([
        {'id': 'g1', 'name': 'Los del barrio'},
      ]);
    }
    if (path.endsWith('/contacts')) {
      return _json([
        {'id': 'ana', 'first_name': 'Ana', 'last_name': 'López'},
        {'id': 'luis', 'first_name': 'Luis', 'last_name': 'Pérez'},
      ]);
    }
    return _json({}, 404);
  });

  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ListView(children: [child]))),
    );
    await tester.pumpAndSettle();
  }

  Future<void> card(WidgetTester tester, Map<String, dynamic> json) =>
      show(tester, PublicationCard(post: PublicationModel.fromJson(json)));

  Future<void> settleMessage(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  // ---------------------------------------------------------------- enlaces
  test('reconoce los enlaces', () {
    expect(postIdFromLink(postLink(_id)), _id);
    expect(postIdFromLink('connectdo://p/$_id'), _id);
    expect(postIdFromLink('${postLink(_id)}?fbclid=1'), _id);
    expect(postIdFromLink('https://malo.com/p/$_id'), isNull);
    expect(postIdFromLink('${postLink(_id)}/otra'), isNull);

    const text = 'Mira (https://youtu.be/abc). O www.tiktok.com/@x!';
    expect(findLinks(text).map((l) => text.substring(l.start, l.end)), [
      'https://youtu.be/abc',
      'www.tiktok.com/@x',
    ]);
    expect(SocialNetwork.of('https://youtu.be/abc')?.name, 'YouTube');
    expect(SocialNetwork.of('www.tiktok.com/@x')?.name, 'TikTok');
    expect(SocialNetwork.of('https://noyoutube.com/x'), isNull);
    expect(SocialNetwork.of('https://youtube.com.malo.com/x'), isNull);
    expect(linkUri('javascript:alert(1)'), isNull);
  });

  testWidgets('un post de otra red se ve como tarjeta', (tester) async {
    final asked = <Uri>[];
    final oembed = MockClient((request) async {
      asked.add(request.url);
      return _json({'title': 'Video chistoso'});
    });
    await http.runWithClient(() async {
      await show(
        tester,
        const MessageText(
          text: 'jajaja https://www.youtube.com/watch?v=1',
          onDark: false,
        ),
      );
      expect(find.text('Video chistoso'), findsOneWidget);
      expect(find.textContaining('jajaja'), findsOneWidget);

      // De una página cualquiera no se descarga nada.
      await show(
        tester,
        const MessageText(text: 'ver https://malo.com/x', onDark: false),
      );
      expect(find.byType(LinkCard), findsNothing);
      // Instagram no da vista previa: tarjeta sencilla.
      await show(
        tester,
        const MessageText(text: 'https://instagram.com/p/1', onDark: true),
      );
      expect(find.text('Ver en Instagram'), findsOneWidget);
    }, () => oembed);
    expect(asked.map((u) => u.host), ['www.youtube.com']);
  });

  testWidgets('nuestro enlace se ve como publicación', (tester) async {
    await show(tester, MessageText(text: postLink(_id), onDark: false));
    expect(find.text('Publicación compartida'), findsOneWidget);
    expect(find.textContaining('https://'), findsNothing);
    await show(tester, const MessageText(text: 'Hola', onDark: false));
    expect(find.text('Hola'), findsOneWidget);
  });

  // ------------------------------------------------------- compartir un post
  testWidgets('compartir en mi inicio', (tester) async {
    await http.runWithClient(() async {
      await card(tester, _post());
      await tester.tap(find.bySemanticsLabel('Compartir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compartir en mi inicio'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Vamos');
      await tester.tap(find.text('Pública'));
      await tester.tap(find.text('Compartir'));
      await tester.pumpAndSettle();

      final (path, body) = posts.single;
      expect(path, '/publications/$_id/share');
      expect(body, {'text': 'Vamos', 'visibility': 'public'});
      expect(find.bySemanticsLabel('Compartir, 1'), findsOneWidget);
      await settleMessage(tester);
    }, mock);
  });

  testWidgets('enviar a varios chats a la vez', (tester) async {
    failing = {'/chats/luis'};
    await http.runWithClient(() async {
      await card(tester, _post());
      await tester.tap(find.bySemanticsLabel('Compartir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar por mensaje'));
      await tester.pumpAndSettle();
      // Sin repetir a quien ya tiene conversación.
      expect(find.text('Ana López'), findsOneWidget);
      for (final name in ['Ana López', 'Los del barrio', 'Luis Pérez']) {
        await tester.tap(find.text(name));
      }
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Miren');
      await tester.tap(find.text('Enviar (3)'));
      await tester.pumpAndSettle();

      expect(posts.map((p) => p.$2['content']), [
        '[pub:$_id] Concierto gratis',
        'Miren',
        '[pub:$_id] Concierto gratis',
        'Miren',
      ]);
      expect(posts[2].$1, contains('/groups/g1/'));

      // Al reintentar, solo a quien faltó.
      posts.clear();
      failing = {};
      await settleMessage(tester);
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();
      expect(posts, hasLength(2));
      expect(posts.first.$1, contains('/chats/luis'));
      expect(find.text('Enviar por mensaje'), findsNothing);
      await settleMessage(tester);
    }, mock);
  });

  testWidgets('copiar el enlace', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await card(tester, _post());
    await tester.tap(find.bySemanticsLabel('Compartir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copiar enlace'));
    await tester.pumpAndSettle();
    expect(copied, endsWith('/p/$_id'));
    await settleMessage(tester);
  });

  testWidgets('lo que no es público solo va por mensaje', (tester) async {
    await card(tester, _post(visibility: 'contacts'));
    await tester.tap(find.bySemanticsLabel('Compartir'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar por mensaje'), findsOneWidget);
    expect(find.text('Compartir en mi inicio'), findsNothing);
    expect(find.text('Copiar enlace'), findsNothing);
  });

  testWidgets('una publicación compartida muestra la original', (tester) async {
    final share = _post(
      id: 'share-1',
      extra: {
        'title': 'Compartió una publicación',
        'description': '¿Quién va?',
        'author': {'first_name': 'Ana', 'last_name': 'López'},
        'shared_id': _id,
        'shared': _post(),
      },
    );
    await card(tester, share);
    expect(find.text('Ana López'), findsOneWidget);
    expect(find.text('Rosa Campos'), findsOneWidget);
    expect(find.text('Concierto gratis este viernes'), findsOneWidget);
    expect(find.text('Compartió una publicación'), findsNothing);

    await card(tester, {...share, 'id': 'share-2', 'shared': null});
    expect(find.textContaining('ya no está disponible'), findsOneWidget);
  });

  // ----------------------------------------------------- desde otras apps
  testWidgets('lo que se comparte desde otra app va a un chat', (tester) async {
    await http.runWithClient(() async {
      await show(
        tester,
        Builder(
          builder:
              (context) => TextButton(
                onPressed:
                    () => IncomingService.handle(context, {
                      'text': 'https://instagram.com/p/1',
                    }),
                child: const Text('llega'),
              ),
        ),
      );
      await tester.tap(find.text('llega'));
      await tester.pumpAndSettle();
      expect(find.text('Ver en Instagram'), findsOneWidget);
      await tester.tap(find.text('Ana López'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();
      expect(posts.single.$2['content'], 'https://instagram.com/p/1');
      await settleMessage(tester);
    }, mock);
  });

  // ----------------------------------------------------------------- visor
  testWidgets('el visor oculta los botones y se cierra al bajar', (
    tester,
  ) async {
    final items = [
      for (var i = 0; i < 2; i++)
        PublicationMediaItem(type: 'image', base64: _pixel),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MediaViewerScreen(items: items),
                      ),
                    ),
                child: const Text('abrir'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('1 de 2'), findsOneWidget);

    double bar() =>
        tester
            .widget<AnimatedOpacity>(
              find
                  .ancestor(
                    of: find.text('1 de 2'),
                    matching: find.byType(AnimatedOpacity),
                  )
                  .first,
            )
            .opacity;
    expect(bar(), 1);
    await tester.tapAt(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(bar(), 0);

    // Un arrastre corto no cierra.
    await tester.timedDrag(
      find.byType(PageView),
      const Offset(0, 60),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerScreen), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerScreen), findsNothing);
  });
}
