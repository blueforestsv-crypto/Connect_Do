import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/main_content/contacts/contacts_screen.dart';
import 'package:connect_do/screens/main_content/profile/widgets/profile_header.dart';
import 'package:connect_do/screens/people/follow_list_screen.dart';
import 'package:connect_do/screens/people/user_profile_screen.dart';
import 'package:connect_do/widgets/publication_card.dart';

const _company = {
  'user_id': 'tech',
  'first_name': 'Tech SV',
  'last_name': '',
  'is_me': false,
  'contact_status': 'none',
  'account_type': 'company',
  'company_sector': 'Tecnología',
  'company_size': '11-50',
  'company_location': 'San Salvador',
  'company_website': 'https://techsv.com',
  'bio': 'Hacemos software.',
  // Datos de cuando era cuenta personal: no deben verse.
  'career': 'Ingeniería',
  'skills': ['Dart'],
  'has_cv': true,
  'followers_count': 12,
  'following_count': 3,
  'following_companies_count': 1,
};

Map<String, dynamic> _job({bool mine = false, bool closed = false}) => {
  'id': 'job-$mine-$closed',
  'type': 'job',
  'title': 'Desarrollador Flutter',
  'description': 'Buscamos talento.',
  'modality': 'remote',
  'visibility': 'public',
  'created_at': DateTime.now().toIso8601String(),
  'author': {'first_name': 'Tech SV', 'account_type': 'company'},
  'is_mine': mine,
  'is_closed': closed,
};

Map<String, dynamic> _person(String id, String name, {bool company = false}) =>
    {
      'id': id,
      'name': name,
      'first_name': name,
      'last_name': '',
      'account_type': company ? 'company' : 'student',
      'is_following': true,
    };

void main() {
  final requests = <http.Request>[];

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    String accountType = 'student',
    Future<void> Function()? then,
  }) async {
    requests.clear();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'access_token': 'token',
      'usuario_actual': jsonEncode({
        'id': 'me',
        'first_name': 'Yo',
        'account_type': accountType,
      }),
    });

    final mock = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      const headers = {'content-type': 'application/json; charset=utf-8'};
      Object body = [];
      if (path.endsWith('/close')) {
        body = _job(mine: true, closed: jsonDecode(request.body)['closed']);
      } else if (path.startsWith('/profiles/')) {
        body = _company;
      } else if (path == '/publications') {
        body = [_job()];
      } else if (path == '/companies') {
        body = [_person('tech', 'Tech SV', company: true)];
      } else if (path == '/contacts/users/search' || path.endsWith('ing')) {
        // Un servidor sin actualizar ignora el filtro y manda todo junto.
        body = [
          _person('ana', 'Ana'),
          _person('tech', 'Tech SV', company: true),
        ];
      }
      return http.Response(jsonEncode(body), 200, headers: headers);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpAndSettle();
      await then?.call();
    }, () => mock);
  }

  testWidgets('la página de empresa muestra empleos y no datos de estudiante', (
    tester,
  ) async {
    await show(tester, const UserProfileScreen(userId: 'tech'));

    expect(find.text('Tecnología · 11-50 personas · San Salvador'), findsOne);
    expect(find.text('https://techsv.com'), findsOne);
    expect(find.text('EMPLEOS ABIERTOS'), findsOne);
    expect(find.text('Desarrollador Flutter'), findsOne);
    expect(find.text('Ver currículum'), findsNothing);
    expect(find.text('HABILIDADES'), findsNothing);
    expect(find.text('FORMACIÓN'), findsNothing);
  });

  testWidgets('en Red, las empresas van en su propia columna', (tester) async {
    await show(
      tester,
      const ContactsScreen(),
      then: () async {
        expect(find.text('Ana'), findsOne);
        expect(find.text('Tech SV'), findsNothing);

        await tester.tap(find.text('Empresas'));
        await tester.pumpAndSettle();
        expect(find.text('Tech SV'), findsOne);
        expect(find.text('Ana'), findsNothing);
      },
    );
  });

  testWidgets('una empresa no ve contactos ni solicitudes en Red', (
    tester,
  ) async {
    await show(tester, const ContactsScreen(), accountType: 'company');

    expect(find.text('Personas'), findsOne);
    expect(find.text('Empresas'), findsOne);
    expect(find.text('Contactos'), findsNothing);
    expect(find.text('Recibidas'), findsNothing);
  });

  testWidgets('Siguiendo separa personas y empresas', (tester) async {
    await show(
      tester,
      const FollowListScreen(userId: 'me', followers: false, companies: true),
      then: () async {
        expect(find.text('Tech SV'), findsOne);
        expect(find.text('Ana'), findsNothing);

        await tester.tap(find.text('Personas'));
        await tester.pumpAndSettle();
        expect(find.text('Ana'), findsOne);
      },
    );
  });

  Widget header() => Scaffold(
    body: SingleChildScrollView(
      child: ProfileHeader(
        refreshKey: 0,
        onEditProfile: () {},
        onOpenSettings: () {},
      ),
    ),
  );

  testWidgets('mi perfil de empresa tiene accesos de empresa', (tester) async {
    await show(tester, header(), accountType: 'company');

    expect(find.text('Candidatos'), findsOne);
    expect(find.text('Publicar oferta'), findsOne);
    expect(find.text('Connect It'), findsOne);
    expect(find.text('Editar página'), findsOne);
    expect(find.text('Mis postulaciones'), findsNothing);

    await tester.tap(find.text('Connect It'));
    await tester.pumpAndSettle();
    expect(find.text('Connect It llega pronto'), findsOne);
  });

  testWidgets('mi perfil personal cuenta las empresas aparte', (tester) async {
    await show(tester, header());

    expect(find.text('2 siguiendo', findRichText: true), findsOne);
    expect(find.text('1 empresa', findRichText: true), findsOne);
    expect(find.text('Mis postulaciones'), findsOne);
  });

  Widget card({bool mine = false, bool closed = false}) => Scaffold(
    body: ListView(
      children: [
        PublicationCard(
          post: PublicationModel.fromJson(_job(mine: mine, closed: closed)),
        ),
      ],
    ),
  );

  testWidgets('oferta cerrada: no se puede postular', (tester) async {
    await show(tester, card(closed: true));

    expect(find.text('Cerrada'), findsOne);
    expect(find.text('Esta oferta ya cerró'), findsOne);
    expect(find.text('Aplicar a esta oportunidad'), findsNothing);
  });

  testWidgets('una empresa no se postula', (tester) async {
    await show(tester, card(), accountType: 'company');

    expect(find.text('Las empresas no se postulan'), findsOne);
  });

  testWidgets('la empresa cierra su oferta desde el menú', (tester) async {
    await show(
      tester,
      card(mine: true),
      accountType: 'company',
      then: () async {
        await tester.tap(find.byTooltip('Opciones'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cerrar oferta'));
        await tester.pumpAndSettle();
      },
    );

    final close = requests.singleWhere((r) => r.url.path.endsWith('/close'));
    expect(jsonDecode(close.body), {'closed': true});
    expect(find.text('Cerrada'), findsOne);
  });
}
