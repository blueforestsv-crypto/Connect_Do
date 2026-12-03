/// Inicio de sesión con HUAWEI ID (teléfonos Huawei sin servicios de Google).
///
/// El App ID sale de AppGallery Connect (Mi proyecto → Información general).
/// No es secreto: va dentro de la app. Debe coincidir con `huaweiAppId` de
/// android/gradle.properties (de ahí lo lee el SDK de Huawei) y con
/// HUAWEI_CLIENT_IDS del servidor. Un --dart-define=HUAWEI_APP_ID=... lo
/// reemplaza.
class HuaweiAuthConfig {
  HuaweiAuthConfig._();

  static const String _defaultAppId = '';

  static const String appId = String.fromEnvironment(
    'HUAWEI_APP_ID',
    defaultValue: _defaultAppId,
  );

  static bool get isConfigured => appId.isNotEmpty;
}
