import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/utils/story_message_text.dart';
import 'package:connect_do/widgets/media/media_gallery.dart';
import 'package:connect_do/widgets/publication_card.dart';

// PNG de 1×1.
const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'access_token': 't'}));

  testWidgets('doble toque en la foto da me gusta (y no lo quita)', (
    tester,
  ) async {
    final likes = <String>[];
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/like')) {
        likes.add(request.method);
        return http.Response(
          jsonEncode({'liked': true, 'likes_count': 1}),
          200,
        );
      }
      return http.Response('{}', 200);
    });

    final post = PublicationModel.fromJson({
      'id': 'p1',
      'type': 'general',
      'description': 'Foto del hackathon',
      'visibility': 'public',
      'created_at': DateTime.now().toIso8601String(),
      'author': {'first_name': 'Ana', 'last_name': 'López'},
      'media_items': [
        {'type': 'image', 'base64': _pixel, 'width': 400, 'height': 300},
      ],
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(children: [PublicationCard(post: post)]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final photo = find.byType(MediaGallery);
      await tester.tap(photo);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(photo);
      await tester.pumpAndSettle();

      // Un segundo doble toque ya no quita el me gusta.
      await tester.tap(photo);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(photo);
      await tester.pumpAndSettle();
    }, () => mock);

    expect(likes, ['POST']);
    expect(find.text('1'), findsOneWidget);
  });

  test('reacciones a historias desde el lado de quien las envió', () {
    expect(
      storyMessageText('Reaccionó ❤️ a tu historia', isMe: true),
      'Reaccionaste ❤️ a su historia',
    );
    expect(
      storyMessageText('Reaccionó ❤️ a tu historia', isMe: false),
      'Reaccionó ❤️ a tu historia',
    );
    expect(
      storyMessageText('↩️ Respuesta a tu historia: qué bonito', isMe: true),
      '↩️ Respondiste a su historia: qué bonito',
    );
    expect(storyMessageText('Hola', isMe: true), 'Hola');
  });
}
