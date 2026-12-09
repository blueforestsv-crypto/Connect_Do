import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/services/song_service.dart';
import 'package:connect_do/widgets/songs/songs_row.dart';

Map<String, dynamic> _song({
  bool isMe = false,
  String? reaction,
  String title = 'Cumbia',
}) => {
  'user_id': isMe ? 'yo' : 'rosa',
  'name': isMe ? 'Ana López' : 'Rosa Campos',
  'is_me': isMe,
  'title': title,
  'artist': 'Aniceto Molina',
  'apple_url': 'https://music.apple.com/sv/album/1?i=2',
  'note': 'Para bailar',
  'reactions': {if (reaction != null) reaction: 1},
  'my_reaction': reaction,
  'reactors': [
    if (isMe) {'id': 'rosa', 'name': 'Rosa Campos', 'emoji': '💃'},
  ],
};

http.Response _json(Object data, [int code = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  code,
  headers: {'content-type': 'application/json'},
);

void main() {
  late List<Map<String, dynamic>> songs;
  late List<(String, String, Object?)> calls;
  late int searchCode;

  setUp(() {
    SharedPreferences.setMockInitialValues({'access_token': 't'});
    songs = [];
    calls = [];
    searchCode = 200;
  });

  MockClient mock() => MockClient((request) async {
    if (request.url.host == 'itunes.apple.com') {
      calls.add(('BUSCAR', request.url.queryParameters['term']!, null));
      // A Apple no se le manda nada de la persona.
      expect(request.headers.keys, isNot(contains('Authorization')));
      return _json({
        'results': [
          {
            'trackName': 'Cumbia',
            'artistName': 'Aniceto Molina',
            'trackViewUrl': 'https://music.apple.com/sv/album/1?i=2',
          },
          {'trackName': 'Sin enlace'},
        ],
      }, searchCode);
    }
    if (request.method != 'GET') {
      final body = request.body.isEmpty ? null : jsonDecode(request.body);
      calls.add((request.method, request.url.path, body));
      if (request.url.path.endsWith('/reaction')) {
        return _json(
          _song(reaction: request.method == 'PUT' ? body['emoji'] : null),
        );
      }
      if (request.method == 'DELETE') {
        songs = [];
        return http.Response('', 204);
      }
      songs = [_song(isMe: true)];
      return _json(songs.first);
    }
    return _json(songs);
  });

  Future<void> open(WidgetTester tester, {double scale = 1}) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: Scaffold(body: ListView(children: const [SongsRow()])),
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('los enlaces para escuchar', () {
    final song = DailySong.fromJson(_song(title: 'A/B & ¿C?'))!;
    expect(song.links.map((l) => l.uri.host), [
      'music.apple.com',
      'open.spotify.com',
      'www.youtube.com',
    ]);
    expect(song.links[1].uri.pathSegments, [
      'search',
      'A/B & ¿C? Aniceto Molina',
    ]);
    expect(DailySong.fromJson(null), isNull);
    expect(
      song.playerUri.toString(),
      'https://embed.music.apple.com/sv/album/1?i=2&l=es-MX',
    );
    // El reproductor solo abre páginas de Apple Music.
    for (final url in ['https://otro.com/sv/1', 'http://music.apple.com/1']) {
      final other = DailySong.fromJson({..._song(), 'apple_url': url})!;
      expect(other.playerUri, isNull);
    }
  });

  testWidgets('buscar y poner mi canción', (tester) async {
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'cum');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextField), 'cumbia');
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      // Una sola búsqueda aunque se escriba seguido.
      expect(calls, [('BUSCAR', 'cumbia', null)]);
      expect(find.text('Sin enlace'), findsNothing);

      await tester.tap(find.text('Cumbia'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Temazo');
      await tester.tap(find.text('Poner por 24 horas'));
      await tester.pumpAndSettle();

      final (method, path, body) = calls.last;
      expect((method, path.endsWith('/songs/me')), ('PUT', true));
      expect((body as Map)['note'], 'Temazo');
      // De vuelta en el inicio, ya con mi canción.
      expect(find.text('Qué suena hoy'), findsOneWidget);
      expect(find.text('Agregar'), findsNothing);
      expect(find.text('Cumbia'), findsOneWidget);
    }, mock);
  });

  testWidgets('si Apple no responde, se puede reintentar', (tester) async {
    searchCode = 403;
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'cumbia');
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(find.textContaining('está ocupado'), findsOneWidget);
      searchCode = 200;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Aniceto Molina'), findsOneWidget);
    }, mock);
  });

  testWidgets('reaccionar y quitar la reacción', (tester) async {
    songs = [_song()];
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Rosa'));
      await tester.pumpAndSettle();
      expect(find.text('La canción de Rosa'), findsOneWidget);
      expect(find.text('“Para bailar”'), findsOneWidget);
      expect(find.text('Spotify'), findsOneWidget);

      await tester.tap(find.text('🔥'));
      await tester.pumpAndSettle();
      expect(calls.last.$1, 'PUT');
      expect(find.text('🔥 1'), findsOneWidget);
      await tester.tap(find.text('🔥 1'));
      await tester.pumpAndSettle();
      expect(calls.last.$1, 'DELETE');
      expect(find.text('🔥'), findsOneWidget);
    }, mock);
  });

  testWidgets('en la mía veo quién reaccionó y la puedo quitar', (
    tester,
  ) async {
    songs = [_song(isMe: true)];
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Tu canción'));
      await tester.pumpAndSettle();
      expect(find.text('Rosa Campos'), findsOneWidget);
      await tester.ensureVisible(find.text('Quitar'));
      await tester.tap(find.text('Quitar'));
      await tester.pumpAndSettle();
      expect(find.text('Agregar'), findsOneWidget);
    }, mock);
  });

  testWidgets('con letra grande no se desborda', (tester) async {
    songs = [_song()];
    await http.runWithClient(() async {
      await open(tester, scale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Rosa'), findsOneWidget);
    }, mock);
  });

  testWidgets('a las empresas no les aparece', (tester) async {
    SharedPreferences.setMockInitialValues({
      'access_token': 't',
      'usuario_actual': jsonEncode({'account_type': 'company'}),
    });
    await http.runWithClient(() async {
      await open(tester);
      expect(find.text('Qué suena hoy'), findsNothing);
    }, mock);
  });
}
