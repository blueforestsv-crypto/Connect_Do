import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Una versión publicada en GitHub Releases.
class AppUpdate {
  final String version;
  final int build;

  /// Las versiones anteriores a esta deben actualizarse para seguir.
  final int minBuild;
  final List<String> notes;
  final Uri apk;
  final String sha256;
  final int size;

  const AppUpdate({
    required this.version,
    required this.build,
    required this.minBuild,
    required this.notes,
    required this.apk,
    required this.sha256,
    required this.size,
  });

  /// Lanza [FormatException] si algo no cuadra.
  factory AppUpdate.fromJson(Map<String, dynamic> json) {
    final build = json['build'];
    final hash = json['sha256']?.toString().toLowerCase() ?? '';
    final url = json['apk']?.toString() ?? '';
    if (build is! int ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
        !url.startsWith('${UpdateService.repository}/releases/download/')) {
      throw const FormatException('Datos de actualización inválidos.');
    }
    final notes = json['notes'];
    return AppUpdate(
      version: json['version']?.toString() ?? '',
      build: build,
      minBuild: (json['min_build'] as num?)?.toInt() ?? 0,
      notes: [
        if (notes is List)
          for (final note in notes) note.toString(),
      ],
      apk: Uri.parse(url),
      sha256: hash,
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }

  String get sizeLabel => '${(size / (1024 * 1024)).round()} MB';
}

class UpdateException implements Exception {
  final String message;

  const UpdateException(this.message);

  @override
  String toString() => message;
}

/// Actualiza la app desde GitHub Releases, sin tienda. En Google Play no se
/// permite: compilar con --dart-define=SELF_UPDATE=false y quitar el permiso
/// REQUEST_INSTALL_PACKAGES del manifiesto.
class UpdateService {
  const UpdateService._();

  static const repository =
      'https://github.com/blueforestsv-crypto/connect-do-app';

  static const _enabled = bool.fromEnvironment(
    'SELF_UPDATE',
    defaultValue: true,
  );

  /// Las pruebas no corren en modo release.
  @visibleForTesting
  static bool debugForce = false;

  /// Solo el APK publicado: ni web, ni iPhone, ni mientras se programa.
  static bool get isSupported =>
      _enabled &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      (kReleaseMode || debugForce);

  static Future<PackageInfo> get current => PackageInfo.fromPlatform();

  static Future<int> _currentBuild() async =>
      int.tryParse((await current).buildNumber) ?? 0;

  /// La versión nueva, o null si ya está al día. Lanza [UpdateException] si
  /// no se pudo averiguar.
  static Future<AppUpdate?> check() async {
    if (!isSupported) return null;
    try {
      final response = await http
          .get(Uri.parse('$repository/releases/latest/download/version.json'))
          .timeout(const Duration(seconds: 15));
      // Todavía no se publica ninguna.
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final update = AppUpdate.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
      return update.build > await _currentBuild() ? update : null;
    } catch (error) {
      debugPrint('No se pudo buscar actualizaciones: $error');
      throw const UpdateException(
        'No se pudo buscar actualizaciones. Revisa tu conexión.',
      );
    }
  }

  static Future<bool> isRequired(AppUpdate update) async =>
      await _currentBuild() < update.minBuild;

  // ---------------- "Después" ----------------
  static const _snoozeKey = 'update_snooze';

  /// No volver a avisar de esta versión hasta mañana.
  static Future<void> snooze(AppUpdate update) async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.now().add(const Duration(days: 1));
    await prefs.setString(
      _snoozeKey,
      '${update.build}|${until.millisecondsSinceEpoch}',
    );
  }

  static Future<bool> isSnoozed(AppUpdate update) async {
    final prefs = await SharedPreferences.getInstance();
    final parts = (prefs.getString(_snoozeKey) ?? '').split('|');
    if (parts.length != 2 || parts[0] != '${update.build}') return false;
    final until = int.tryParse(parts[1]) ?? 0;
    return DateTime.now().millisecondsSinceEpoch < until;
  }

  // ---------------- descargar e instalar ----------------
  static Future<bool> _matches(File file, AppUpdate update) async =>
      (await sha256.bind(file.openRead()).first).toString() == update.sha256;

  /// Descarga el APK y comprueba que sea exactamente el publicado.
  static Future<File> download(
    AppUpdate update, {
    required ValueChanged<double> onProgress,
    required bool Function() isCancelled,
    Directory? folder,
  }) async {
    folder ??= Directory('${(await getTemporaryDirectory()).path}/updates');
    final file = File('${folder.path}/connect-do-${update.build}.apk');

    if (await file.exists()) {
      if (await _matches(file, update)) return file;
    }
    // Fuera descargas viejas o incompletas.
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create(recursive: true);

    final partial = File('${file.path}.part');
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', update.apk))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }

      final total = update.size > 0 ? update.size : response.contentLength ?? 0;
      var received = 0;
      final sink = partial.openWrite();
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 45),
        )) {
          if (isCancelled()) throw const UpdateException('Cancelada');
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress((received / total).clamp(0, 1));
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    } on UpdateException {
      rethrow;
    } catch (error) {
      debugPrint('Descarga de la actualización: $error');
      throw const UpdateException(
        'La descarga se cortó. Revisa tu conexión e inténtalo de nuevo.',
      );
    } finally {
      client.close();
    }

    if (!await _matches(partial, update)) {
      await partial.delete();
      throw const UpdateException(
        'El archivo llegó dañado. Inténtalo de nuevo.',
      );
    }
    return partial.rename(file.path);
  }

  /// Abre el instalador de Android (la persona confirma).
  static Future<void> install(File apk) async {
    final result = await OpenFilex.open(
      apk.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      debugPrint('Instalador: ${result.type} ${result.message}');
      throw const UpdateException('No se pudo abrir el instalador.');
    }
  }
}
