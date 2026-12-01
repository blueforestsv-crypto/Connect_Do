import 'dart:convert';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/screens/main_content/chats/individual_chat_screen.dart';
import 'package:connect_do/services/realtime_service.dart';

Map<String, dynamic> _user(String id) => {
  'id': id,
  'email': '$id@mail.com',
  'first_name': id,
  'last_name': 'X',
};

Map<String, dynamic> _message(String id, String from, String content) => {
  'id': id,
  'sender_id': from,
  'receiver_id': from == 'luis' ? 'ana' : 'luis',
  'content': content,
  'is_read': true,
  'created_at': DateTime.now().toIso8601String(),
  'sender': _user(from),
  'receiver': _user(from == 'luis' ? 'ana' : 'luis'),
};

void main() {
  late List<http.Request> requests;
  late MockClient mock;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'access_token': 'token',
      'usuario_actual': jsonEncode({'id': 'ana'}),
    });
    requests = [];
    mock = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/presence')) {
        return http.Response(jsonEncode({'online': false}), 200);
      }
      if (request.method == 'GET' && request.url.path.endsWith('/messages')) {
        return http.Response(
          jsonEncode([
            _message('1', 'luis', '¿A qué hora es la reunión?'),
            _message('2', 'ana', 'A las 3'),
          ]),
          200,
        );
      }
      return http.Response('{}', 200);
    });
  });

  Future<void> openChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: IndividualChatScreen(
            chatId: 'luis',
            chatName: 'Luis X',
            chatAvatar: '',
          ),
        ),
      );
      await tester.pumpAndSettle();
    }, () => mock);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 7));
  }

  testWidgets('deslizar a la derecha responde el mensaje', (tester) async {
    await openChat(tester);
    await tester.drag(
      find.text('¿A qué hora es la reunión?'),
      const Offset(120, 0),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cancelar respuesta'), findsOneWidget);
    // La cita aparece sobre la caja de texto (además del mensaje original).
    expect(find.text('¿A qué hora es la reunión?'), findsNWidgets(2));

    // Un deslizamiento corto no cuenta.
    await tester.tap(find.byTooltip('Cancelar respuesta'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('A las 3'), const Offset(30, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cancelar respuesta'), findsNothing);
    await close(tester);
  });

  testWidgets('editar mi mensaje', (tester) async {
    await openChat(tester);
    await tester.longPress(find.text('A las 3'));
    await tester.pumpAndSettle();
    // Solo mis mensajes tienen "Editar".
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Editando mensaje'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'A las 3',
    );

    await http.runWithClient(() async {
      await tester.enterText(find.byType(TextField), 'A las 4');
      await tester.tap(find.byTooltip('Enviar'));
      await tester.pumpAndSettle();
    }, () => mock);

    final patch = requests.lastWhere((r) => r.method == 'PATCH');
    expect(patch.url.path, '/chats/messages/2');
    expect(jsonDecode(patch.body), {'content': 'A las 4'});
    expect(find.text('A las 4'), findsOneWidget);
    expect(find.textContaining('editado'), findsOneWidget);
    expect(find.text('Editando mensaje'), findsNothing);

    // Al otro le llega la edición en tiempo real.
    RealtimeService.instance.debugEmit({
      'type': 'edited',
      'message_id': '1',
      'content': '¿A qué hora empieza la reunión?',
    });
    await tester.pump();
    await tester.pump();
    expect(find.text('¿A qué hora empieza la reunión?'), findsOneWidget);
    await close(tester);
  });

  testWidgets('el mensaje del otro no se puede editar', (tester) async {
    await openChat(tester);
    await tester.longPress(find.text('¿A qué hora es la reunión?'));
    await tester.pumpAndSettle();
    expect(find.text('Responder'), findsOneWidget);
    expect(find.text('Editar'), findsNothing);
    await close(tester);
  });

  testWidgets('teclado de emojis', (tester) async {
    await openChat(tester);
    await tester.tap(find.byTooltip('Emojis'));
    await tester.pumpAndSettle();
    expect(find.byType(EmojiPicker), findsOneWidget);
    // Volver al teclado normal.
    await tester.tap(find.byTooltip('Teclado'));
    await tester.pumpAndSettle();
    expect(find.byType(EmojiPicker), findsNothing);
    await close(tester);
  });
}
