import 'package:flutter/foundation.dart';
import 'package:google_api_availability/google_api_availability.dart';

/// Qué servicios trae el teléfono. Los Huawei recientes (HarmonyOS / EMUI
/// sin Google) no tienen servicios de Google: ahí "Continuar con Google"
/// nunca funciona y se ofrece HUAWEI ID.
class DeviceServices {
  DeviceServices._();

  static Future<bool>? _hasGoogle;

  /// Para pruebas: fija la respuesta sin consultar al sistema.
  @visibleForTesting
  static set debugHasGoogle(bool? value) =>
      _hasGoogle = value == null ? null : Future.value(value);

  /// `true` salvo en Android sin servicios de Google. Ante cualquier duda
  /// responde `true` para no esconder Google a quien sí lo tiene.
  static Future<bool> hasGoogleServices() => _hasGoogle ??= _checkGoogle();

  static Future<bool> _checkGoogle() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;

    try {
      final status =
          await GoogleApiAvailability.instance
              .checkGooglePlayServicesAvailability();
      return !const {
        GooglePlayServicesAvailability.serviceMissing,
        GooglePlayServicesAvailability.serviceInvalid,
        GooglePlayServicesAvailability.notAvailableOnPlatform,
      }.contains(status);
    } catch (e) {
      debugPrint('No se pudo revisar los servicios de Google: $e');
      return true;
    }
  }
}
