import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/services/update_service.dart';
import 'package:connect_do/widgets/common/update_sheet.dart';

final _apk = utf8.encode('contenido del apk');

Map<String, dynamic> _version({int build = 3, int minBuild = 0}) => {
  'version': '0.3.0',
  'build': build,
  'min_build': minBuild,
  'notes': ['Más rápida'],
  'apk': '${UpdateService.repository}/releases/download/v0.3.0/connect-do.apk',
  'sha256': sha256.convert(_apk).toString(),
  'size': _apk.length,
};

void main() {
  setUp(() {
    UpdateService.debugForce = true;
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Connect Do',
      packageName: 'com.blueforest.connectdo',
      version: '0.2.0',
      buildNumber: '2',
      buildSignature: '',
    );
  });
  tearDown(() => UpdateService.debugForce = false);

  Future<T> withServer<T>(
    Future<T> Function() body, {
    Object? json,
    int status = 200,
    List<int>? apk,
  }) => http.runWithClient(
    body,
    () => MockClient((request) async {
      if (request.url.path.endsWith('.apk')) {
        return http.Response.bytes(apk ?? _apk, 200);
      }
      return http.Response.bytes(
        utf8.encode(jsonEncode(json ?? _version())),
        status,
      );
    }),
  );

  test('avisa solo si la publicada es más nueva', () async {
    expect((await withServer(UpdateService.check))?.version, '0.3.0');
    expect(
      await withServer(UpdateService.check, json: _version(build: 2)),
      isNull,
    );
    // Aún no se publica ninguna.
    expect(await withServer(UpdateService.check, status: 404), isNull);
  });

  test('rechaza un APK que no venga de nuestras descargas', () async {
    final evil = {..._version(), 'apk': 'https://malo.com/connect-do.apk'};
    await expectLater(
      withServer(UpdateService.check, json: evil),
      throwsA(isA<UpdateException>()),
    );
  });

  test('descarga y comprueba el archivo', () async {
    final folder = await Directory.systemTemp.createTemp('update');
    addTearDown(() => folder.delete(recursive: true));
    final update = AppUpdate.fromJson(_version());
    Future<File> download() => UpdateService.download(
      update,
      folder: Directory('${folder.path}/u'),
      onProgress: (_) {},
      isCancelled: () => false,
    );

    await expectLater(
      withServer(download, apk: utf8.encode('otro archivo')),
      throwsA(isA<UpdateException>()),
    );
    final file = await withServer(download);
    expect(await file.readAsBytes(), _apk);
    // Ya descargado: no lo vuelve a bajar.
    expect((await withServer(download, apk: utf8.encode('x'))).path, file.path);
  });

  Future<void> open(WidgetTester tester, {Object? json}) async {
    await withServer(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => offerUpdate(context),
                    child: const Text('abrir'),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }, json: json);
  }

  testWidgets('"Después" no vuelve a molestar el mismo día', (tester) async {
    await open(tester);
    expect(find.text('Hay una versión nueva'), findsOne);
    expect(find.text('Más rápida'), findsOne);

    await tester.tap(find.text('Después'));
    await tester.pumpAndSettle();
    expect(find.text('Hay una versión nueva'), findsNothing);

    await open(tester);
    expect(find.text('Hay una versión nueva'), findsNothing);
  });

  testWidgets('una actualización obligatoria no se puede posponer', (
    tester,
  ) async {
    await open(tester, json: _version(minBuild: 3));
    expect(find.text('Actualiza para continuar'), findsOne);
    expect(find.text('Después'), findsNothing);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Actualiza para continuar'), findsOne);
  });
}
