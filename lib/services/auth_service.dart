import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:huawei_account/huawei_account.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/services/privacy_service.dart';
import 'package:connect_do/services/realtime_service.dart';
import 'package:connect_do/services/push_service.dart';
import 'package:connect_do/core/api/api_config.dart';
import 'package:connect_do/core/api/google_auth_config.dart';
import 'package:connect_do/core/api/huawei_auth_config.dart';
import 'package:connect_do/utils/academic_options.dart';

class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}

/// El backend necesita un correo: la cuenta Huawei no comparte uno verificado.
class HuaweiEmailRequired implements Exception {
  final String idToken;

  const HuaweiEmailRequired(this.idToken);
}

class HuaweiSignInResult {
  final bool isNewUser;

  /// Se creó con un correo escrito a mano: falta confirmarlo con el código.
  final bool needsVerification;

  const HuaweiSignInResult({
    required this.isNewUser,
    required this.needsVerification,
  });
}

class AuthService {
  const AuthService._();

  static Future<void> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim();

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/login'),
      headers: {
        'Content-Type': 'application/json',
        'X-Device-Name': deviceHeader(),
      },
      body: jsonEncode({'email': cleanEmail, 'password': password}),
    );

    if (response.statusCode != 200) {
      throw AuthException(
        _errorDetail(response, 'No se pudo iniciar sesión. Intenta de nuevo.'),
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    final accessToken = data['access_token']?.toString() ?? '';
    final refreshToken = data['refresh_token']?.toString() ?? '';

    if (accessToken.isEmpty) {
      throw Exception('El backend no devolvió access_token.');
    }

    await _saveSession(accessToken: accessToken, refreshToken: refreshToken);

    await _saveCurrentUser(accessToken);
    await _syncCurrentProfileFromBackend();
  }

  // =====================================================
  // REGISTRO CORTO: CREA LA CUENTA E INICIA SESIÓN
  // =====================================================
  /// Crea la cuenta en el backend, inicia sesión y deja la verificación de
  /// correo pendiente. La contraseña no se guarda en el dispositivo.
  static Future<void> createAccount({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
    String? university,
    bool acceptTerms = true,
  }) async {
    final cleanEmail = email.trim();

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': cleanEmail,
        'password': password,
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'accept_terms': acceptTerms,
      }),
    );

    if (response.statusCode == 409) {
      throw const AuthException(
        'Ya existe una cuenta con este correo. Inicia sesión.',
      );
    }

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw AuthException(
        _errorDetail(response, 'No se pudo crear la cuenta.'),
      );
    }

    // Limpia datos de un usuario anterior antes de iniciar sesión.
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('usuario_actual');

    await login(email: cleanEmail, password: password);

    await prefs.setBool(pendingVerificationKey, true);

    if (university != null && university.isNotEmpty) {
      await _mergeLocalUserData({'university': university});
      await _syncProfileWithBackend({'university': university});
    }
  }

  // =====================================================
  // OAUTH CON GOOGLE
  // =====================================================
  /// El plugin solo admite UNA llamada a initialize(): si se repite (por
  /// ejemplo, tras un primer intento fallido) lanza "init() has already been
  /// called". Por eso se guarda el Future y se reutiliza siempre.
  static Future<void>? _googleInit;

  static Future<void> _ensureGoogleInitialized() {
    if (!GoogleAuthConfig.isConfigured) {
      return Future.error(
        const AuthException(
          'El inicio con Google aún no está configurado en esta versión.',
        ),
      );
    }

    return _googleInit ??= _initializeGoogle();
  }

  static Future<void> _initializeGoogle() {
    final isApple =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);

    // En web el ID va como clientId (serverClientId no existe allí).
    // En Android/iOS va como serverClientId, para que el id_token sea para
    // el backend.
    if (kIsWeb) {
      return GoogleSignIn.instance.initialize(
        clientId: GoogleAuthConfig.serverClientId,
      );
    }

    return GoogleSignIn.instance.initialize(
      serverClientId: GoogleAuthConfig.serverClientId,
      clientId:
          isApple && GoogleAuthConfig.iosClientId.isNotEmpty
              ? GoogleAuthConfig.iosClientId
              : null,
    );
  }

  /// En web el inicio de sesión ocurre con el botón oficial de Google; la app
  /// debe preparar el plugin antes de dibujarlo y escuchar estos eventos.
  static Future<void> prepareGoogleSignIn() => _ensureGoogleInitialized();

  static Stream<GoogleSignInAuthenticationEvent> get googleAuthEvents =>
      GoogleSignIn.instance.authenticationEvents;

  /// Inicia sesión o crea la cuenta con Google (OAuth 2.0 / OpenID Connect)
  /// en Android/iOS, abriendo el selector de cuentas.
  ///
  /// Devuelve `true` si la cuenta es nueva, `false` si ya existía y `null`
  /// si la persona canceló el selector de cuentas.
  static Future<bool?> signInWithGoogle() async {
    await _ensureGoogleInitialized();

    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw const AuthException(_googleUnavailable);
    }

    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile'],
      );
    } on GoogleSignInException catch (e) {
      debugPrint('Google Sign-In falló: ${e.code} ${e.description}');

      switch (e.code) {
        case GoogleSignInExceptionCode.canceled:
          // En Android, Google también responde "canceled" cuando rechaza la
          // configuración (p. ej. "[16] Account reauth failed" o "[28444]
          // Developer console is not set up correctly"). Solo es una
          // cancelación real si la persona cerró el selector.
          final detail = (e.description ?? '').trim();
          if (detail.isEmpty ||
              RegExp(r'cancel', caseSensitive: false).hasMatch(detail) &&
                  !RegExp(r'\[\d+\]').hasMatch(detail)) {
            return null;
          }
          // El detalle técnico queda en el log (debugPrint de arriba).
          throw const AuthException(_googleFailed);
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          // Casi siempre: falta el cliente Android en Google Cloud o el
          // SHA-1 / nombre de paquete no coinciden.
          throw const AuthException(_googleFailed);
        case GoogleSignInExceptionCode.uiUnavailable:
          throw const AuthException(_googleUnavailable);
        default:
          throw const AuthException(_googleFailed);
      }
    }

    return completeGoogleSignIn(account);
  }

  static const String _googleUnavailable =
      'Tu teléfono no tiene los servicios de Google, así que no puedes '
      'entrar con Google. Usa tu correo y una contraseña.';

  static const String _googleFailed =
      'No pudimos entrar con Google. Inténtalo de nuevo o usa tu correo '
      'y una contraseña.';

  /// Envía el id_token de Google al backend y guarda la sesión.
  /// Lo usan tanto el flujo móvil como el botón oficial de Google en web.
  /// Devuelve `true` si la cuenta es nueva.
  static Future<bool> completeGoogleSignIn(GoogleSignInAccount account) async {
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthException('Google no devolvió un token de identidad.');
    }

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/google'),
      headers: {
        'Content-Type': 'application/json',
        'X-Device-Name': deviceHeader(),
      },
      // El botón de Google muestra que al continuar se aceptan los términos.
      body: jsonEncode({'id_token': idToken, 'accept_terms': true}),
    );

    if (response.statusCode != 200) {
      await GoogleSignIn.instance.signOut();
      throw AuthException(
        _errorDetail(response, 'No se pudo iniciar sesión con Google.'),
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final accessToken = data['access_token']?.toString() ?? '';
    final isNewUser = data['is_new_user'] == true;

    if (accessToken.isEmpty) {
      throw const AuthException('El backend no devolvió access_token.');
    }

    await _saveSession(
      accessToken: accessToken,
      refreshToken: data['refresh_token']?.toString() ?? '',
    );
    await _saveCurrentUser(accessToken);
    await _syncCurrentProfileFromBackend();

    final prefs = await SharedPreferences.getInstance();
    // Google ya verificó el correo.
    await prefs.setBool(pendingVerificationKey, false);

    final extra = <String, dynamic>{};

    final photoUrl = account.photoUrl ?? '';
    final currentJson = prefs.getString('usuario_actual') ?? '';
    final current =
        currentJson.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(currentJson) as Map<String, dynamic>;

    if (photoUrl.isNotEmpty &&
        (current['google_photo_url']?.toString() ?? '').isEmpty) {
      extra['google_photo_url'] = photoUrl;
    }

    if (isNewUser) {
      final university = AcademicOptions.universityFromEmail(account.email);
      if (university != null) {
        extra['university'] = university;
        await _syncProfileWithBackend({'university': university});
      }
    }

    if (extra.isNotEmpty) await _mergeLocalUserData(extra);

    return isNewUser;
  }

  // =====================================================
  // HUAWEI ID (teléfonos Huawei sin servicios de Google)
  // =====================================================
  /// Abre la pantalla de HUAWEI ID y devuelve su id_token, o `null` si la
  /// persona la cerró.
  static Future<String?> huaweiIdToken() async {
    if (!HuaweiAuthConfig.isConfigured) {
      throw const AuthException(
        'El inicio con HUAWEI ID aún no está disponible en esta versión.',
      );
    }

    final helper =
        AccountAuthParamsHelper(AccountAuthParams.defaultAuthRequestParam)
          ..setIdToken()
          ..setEmail()
          ..setProfile();

    try {
      final account =
          await AccountAuthManager.getService(helper.createParams()).signIn();
      final token = account.idToken ?? '';
      if (token.isEmpty) {
        throw const AuthException('Huawei no devolvió tu identidad.');
      }
      return token;
    } on PlatformException catch (e) {
      debugPrint('HUAWEI ID falló: ${e.code} ${e.message} ${e.details}');
      // 2012: la persona canceló.
      if (e.details == 2012) return null;
      throw const AuthException(
        'No pudimos entrar con HUAWEI ID. Revisa que tengas una cuenta de '
        'Huawei en el teléfono o usa tu correo y una contraseña.',
      );
    }
  }

  /// Envía el id_token al backend y guarda la sesión. [email] solo hace falta
  /// si el backend respondió con [HuaweiEmailRequired] (cuenta Huawei sin
  /// correo, por ejemplo creada con número de teléfono).
  static Future<HuaweiSignInResult> completeHuaweiSignIn(
    String idToken, {
    String? email,
  }) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/huawei'),
      headers: {
        'Content-Type': 'application/json',
        'X-Device-Name': deviceHeader(),
      },
      body: jsonEncode({
        'id_token': idToken,
        'accept_terms': true,
        if (email != null) 'email': email.trim(),
      }),
    );

    if (response.statusCode == 428) throw HuaweiEmailRequired(idToken);

    if (response.statusCode != 200) {
      throw AuthException(
        _errorDetail(response, 'No se pudo iniciar sesión con HUAWEI ID.'),
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final accessToken = data['access_token']?.toString() ?? '';
    if (accessToken.isEmpty) {
      throw const AuthException('El backend no devolvió access_token.');
    }

    await _saveSession(
      accessToken: accessToken,
      refreshToken: data['refresh_token']?.toString() ?? '',
    );
    await _saveCurrentUser(accessToken);
    await _syncCurrentProfileFromBackend();

    final prefs = await SharedPreferences.getInstance();
    final needsVerification = data['needs_email_verification'] == true;
    await prefs.setBool(pendingVerificationKey, needsVerification);

    return HuaweiSignInResult(
      isNewUser: data['is_new_user'] == true,
      needsVerification: needsVerification,
    );
  }

  // =====================================================
  // VERIFICACIÓN DE CORREO CON CÓDIGO
  // =====================================================
  static const String pendingVerificationKey = 'verificacion_pendiente';

  /// Pide al backend un código nuevo. Devuelve el código solo cuando el
  /// servidor corre en modo development (no hay proveedor de correo).
  static Future<String?> requestVerificationCode(String email) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/email-verification/request'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim()}),
    );

    if (response.statusCode != 200) {
      throw AuthException(
        _errorDetail(response, 'No se pudo enviar el código.'),
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final debugCode = data['debug_code']?.toString() ?? '';

    return debugCode.isEmpty ? null : debugCode;
  }

  static Future<void> confirmVerificationCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token') ?? '';

    if (token.isEmpty) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }

    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/email-verification/confirm'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'code': code}),
    );

    if (response.statusCode != 200) {
      throw AuthException(
        _errorDetail(response, 'El código es incorrecto o ha vencido.'),
      );
    }

    await prefs.setBool(pendingVerificationKey, false);
    await _mergeLocalUserData({'is_verified': true});
  }

  /// "Verificar después": entra a la app sin confirmar el correo. Se le
  /// sigue recordando con un aviso en el inicio.
  static Future<void> postponeVerification() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(pendingVerificationKey, false);
  }

  /// Correo de la cuenta si aún no está verificado; `null` si ya lo está
  /// (o si no se sabe, para no molestar sin motivo).
  static Future<String?> unverifiedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('usuario_actual') ?? '';
    if (json.isEmpty) return null;
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      if (data['is_verified'] != false) return null;
      final email = data['email']?.toString() ?? '';
      return email.isEmpty ? null : email;
    } catch (_) {
      return null;
    }
  }

  // =====================================================
  // RECUPERAR / CAMBIAR CONTRASEÑA Y CORREO
  // =====================================================

  /// Envía un código para restablecer la contraseña. Devuelve el código solo
  /// si el servidor está en development sin proveedor de correo.
  static Future<String?> requestPasswordReset(String email) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/password-reset/request'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim()}),
    );
    final data = _decodeOrThrow(response, 'No se pudo enviar el código.');
    final debugCode = data['debug_code']?.toString() ?? '';
    return debugCode.isEmpty ? null : debugCode;
  }

  static Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/password-reset/confirm'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'code': code,
        'new_password': newPassword,
      }),
    );
    _decodeOrThrow(response, 'No se pudo cambiar la contraseña.');
  }

  /// [currentPassword] puede ir vacío si la cuenta se creó con Google y
  /// todavía no tiene contraseña.
  static Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/password/change'),
      headers: await _authHeaders(),
      body: jsonEncode({
        if (currentPassword.isNotEmpty) 'current_password': currentPassword,
        'new_password': newPassword,
      }),
    );
    final data = _decodeOrThrow(response, 'No se pudo cambiar la contraseña.');
    return data['message']?.toString() ?? 'Contraseña actualizada.';
  }

  static Future<String?> requestEmailChange({
    required String newEmail,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/email-change/request'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'new_email': newEmail.trim(),
        if (password.isNotEmpty) 'password': password,
      }),
    );
    final data = _decodeOrThrow(response, 'No se pudo enviar el código.');
    final debugCode = data['debug_code']?.toString() ?? '';
    return debugCode.isEmpty ? null : debugCode;
  }

  /// Confirma el correo nuevo y lo guarda también en el teléfono.
  static Future<void> confirmEmailChange(String code) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/email-change/confirm'),
      headers: await _authHeaders(),
      body: jsonEncode({'code': code}),
    );
    final data = _decodeOrThrow(response, 'No se pudo cambiar el correo.');
    final email = data['email']?.toString() ?? '';
    if (email.isNotEmpty) await _mergeLocalUserData({'email': email});
  }

  static Future<Map<String, String>> _authHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token') ?? '';
    if (token.isEmpty) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static Map<String, dynamic> _decodeOrThrow(
    http.Response response,
    String fallback,
  ) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(_errorDetail(response, fallback));
    }
    try {
      final data = jsonDecode(response.body);
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static String _errorDetail(http.Response response, String fallback) {
    try {
      final data = jsonDecode(response.body);

      if (data is Map && data['detail'] is String) {
        return data['detail'] as String;
      }
    } catch (_) {}

    return fallback;
  }

  static Future<void> _saveSession({
    required String accessToken,
    String refreshToken = '',
  }) async {
    final prefs = await SharedPreferences.getInstance();

    // Si quedaba guardada otra sesión (otra cuenta), se revoca en el servidor.
    final previous = prefs.getString('refresh_token') ?? '';
    if (previous.isNotEmpty && previous != refreshToken) {
      _revokeRefreshToken(previous).ignore();
    }

    await prefs.setString('access_token', accessToken);

    if (refreshToken.isNotEmpty) {
      await prefs.setString('refresh_token', refreshToken);
    } else {
      await prefs.remove('refresh_token');
    }

    await prefs.setBool('sesion_activa', true);
  }

  static Future<void> _saveCurrentUser(String accessToken) async {
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/auth/me'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $accessToken',
      },
    );

    if (response.statusCode != 200) return;

    final userData = jsonDecode(response.body) as Map<String, dynamic>;

    final backendUserData = <String, dynamic>{
      'id': userData['id']?.toString() ?? '',
      'email': userData['email']?.toString() ?? '',
      'firstName': userData['first_name']?.toString() ?? '',
      'lastName': userData['last_name']?.toString() ?? '',
      'first_name': userData['first_name']?.toString() ?? '',
      'last_name': userData['last_name']?.toString() ?? '',
      'role': userData['role']?.toString() ?? 'user',
      'has_password': userData['has_password'] != false,
      'account_type': userData['account_type']?.toString() ?? 'student',
      'company_verified': userData['company_verified'] == true,
      'is_verified': userData['is_verified'] == true,
    };

    await _mergeLocalUserData(backendUserData, preserveOnlyIfSameUser: true);
  }

  /// Vuelve a leer la cuenta del servidor (rol, si tiene contraseña…).
  static Future<void> refreshAccount() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token') ?? '';
    if (token.isEmpty) return;
    try {
      await _saveCurrentUser(token);
    } catch (_) {}
  }

  static Future<void> _mergeLocalUserData(
    Map<String, dynamic> newData, {
    bool preserveOnlyIfSameUser = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final existingUserJson = prefs.getString('usuario_actual');

    Map<String, dynamic> existingUserData = {};

    if (existingUserJson != null && existingUserJson.isNotEmpty) {
      try {
        existingUserData = jsonDecode(existingUserJson) as Map<String, dynamic>;
      } catch (_) {
        existingUserData = {};
      }
    }

    final existingId = existingUserData['id']?.toString() ?? '';
    final existingEmail = existingUserData['email']?.toString() ?? '';

    final newId = newData['id']?.toString() ?? '';
    final newEmail = newData['email']?.toString() ?? '';

    final sameUser =
        (existingId.isNotEmpty && newId.isNotEmpty && existingId == newId) ||
        (existingEmail.isNotEmpty &&
            newEmail.isNotEmpty &&
            existingEmail.toLowerCase() == newEmail.toLowerCase());

    final Map<String, dynamic> mergedUserData;

    if (preserveOnlyIfSameUser && !sameUser) {
      mergedUserData = <String, dynamic>{
        ...newData,
        'profile_image_base64':
            newData['profile_image_base64']?.toString() ?? '',
        'profile_image_path': newData['profile_image_path']?.toString() ?? '',
        'profile_image_name': newData['profile_image_name']?.toString() ?? '',
        'google_photo_url': newData['google_photo_url']?.toString() ?? '',

        // CV local / demo
        'cv_url': newData['cv_url']?.toString() ?? '',
        'cv_file_base64': newData['cv_file_base64']?.toString() ?? '',
        'cv_file_name': newData['cv_file_name']?.toString() ?? '',
        'cv_file_path': newData['cv_file_path']?.toString() ?? '',
        'cv_path': newData['cv_path']?.toString() ?? '',
        'cv_file_size': newData['cv_file_size'] ?? 0,

        'career': newData['career']?.toString() ?? '',
        'cycle': newData['cycle']?.toString() ?? '',
        'phone': newData['phone']?.toString() ?? '',
        'description': newData['description']?.toString() ?? '',
        'portfolio_link': newData['portfolio_link']?.toString() ?? '',
        'skills': newData['skills'] ?? [],
      };
    } else {
      mergedUserData = <String, dynamic>{...existingUserData, ...newData};

      // Blindaje: si newData no trae CV, conservar el CV anterior.
      mergedUserData['cv_url'] =
          newData['cv_url']?.toString().isNotEmpty == true
              ? newData['cv_url']?.toString()
              : existingUserData['cv_url']?.toString() ?? '';

      mergedUserData['cv_file_base64'] =
          newData['cv_file_base64']?.toString().isNotEmpty == true
              ? newData['cv_file_base64']?.toString()
              : existingUserData['cv_file_base64']?.toString() ?? '';

      mergedUserData['cv_file_name'] =
          newData['cv_file_name']?.toString().isNotEmpty == true
              ? newData['cv_file_name']?.toString()
              : existingUserData['cv_file_name']?.toString() ?? '';

      mergedUserData['cv_file_path'] =
          newData['cv_file_path']?.toString().isNotEmpty == true
              ? newData['cv_file_path']?.toString()
              : existingUserData['cv_file_path']?.toString() ?? '';

      mergedUserData['cv_path'] =
          newData['cv_path']?.toString().isNotEmpty == true
              ? newData['cv_path']?.toString()
              : existingUserData['cv_path']?.toString() ?? '';

      mergedUserData['cv_file_size'] =
          newData['cv_file_size'] ?? existingUserData['cv_file_size'] ?? 0;
    }

    await prefs.setString('usuario_actual', jsonEncode(mergedUserData));
  }

  static Future<void> _syncCurrentProfileFromBackend() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final accessToken = prefs.getString('access_token') ?? '';

      if (accessToken.isEmpty) return;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/profiles/me'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
      );

      if (response.statusCode != 200) return;

      final profileData = jsonDecode(response.body) as Map<String, dynamic>;

      final currentUserJson = prefs.getString('usuario_actual');

      Map<String, dynamic> currentUser = {};

      if (currentUserJson != null && currentUserJson.isNotEmpty) {
        try {
          currentUser = jsonDecode(currentUserJson) as Map<String, dynamic>;
        } catch (_) {
          currentUser = {};
        }
      }

      // Guardamos backup local antes de actualizar desde backend.
      final localCvUrl = currentUser['cv_url']?.toString() ?? '';
      final localCvFileBase64 = currentUser['cv_file_base64']?.toString() ?? '';
      final localCvFileName = currentUser['cv_file_name']?.toString() ?? '';
      final localCvFilePath = currentUser['cv_file_path']?.toString() ?? '';
      final localCvPath = currentUser['cv_path']?.toString() ?? '';
      final localCvFileSize = currentUser['cv_file_size'] ?? 0;

      currentUser['phone'] = profileData['phone']?.toString() ?? '';
      currentUser['university'] = profileData['university']?.toString() ?? '';
      currentUser['level'] = profileData['academic_level']?.toString() ?? '';
      currentUser['career'] = profileData['career']?.toString() ?? '';
      currentUser['cycle'] = profileData['academic_cycle']?.toString() ?? '';
      currentUser['description'] = profileData['bio']?.toString() ?? '';
      currentUser['portfolio_link'] =
          profileData['portfolio_url']?.toString() ?? '';

      currentUser['profile_image_base64'] =
          profileData['profile_image_base64']?.toString() ?? '';

      currentUser['google_photo_url'] =
          profileData['avatar_url']?.toString() ?? '';

      // CV: si backend no devuelve CV, conservar lo local.
      final backendCvUrl = profileData['cv_url']?.toString() ?? '';

      currentUser['cv_url'] =
          backendCvUrl.isNotEmpty ? backendCvUrl : localCvUrl;

      currentUser['cv_file_base64'] = localCvFileBase64;
      currentUser['cv_file_name'] = localCvFileName;
      currentUser['cv_file_path'] = localCvFilePath;
      currentUser['cv_path'] = localCvPath;
      currentUser['cv_file_size'] = localCvFileSize;

      await prefs.setString('usuario_actual', jsonEncode(currentUser));
    } catch (_) {
      // No rompemos login por un fallo de perfil.
    }
  }

  static Future<void> _syncProfileWithBackend(
    Map<String, dynamic> userData,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final accessToken = prefs.getString('access_token') ?? '';

      if (accessToken.isEmpty) return;

      final body = <String, dynamic>{
        'phone': userData['phone']?.toString(),
        'university': userData['university']?.toString(),
        'academic_level': userData['level']?.toString(),
        'career': userData['career']?.toString(),
        'academic_cycle': userData['cycle']?.toString(),
        'bio': userData['description']?.toString(),
        'portfolio_url': userData['portfolio_link']?.toString(),
        'profile_image_base64': userData['profile_image_base64']?.toString(),

        // Por ahora el backend maneja cv_url como referencia/nombre demo.
        'cv_url':
            userData['cv_url']?.toString().isNotEmpty == true
                ? userData['cv_url']?.toString()
                : userData['cv_file_name']?.toString(),
      };

      body.removeWhere((key, value) {
        if (value == null) return true;
        if (value is String && value.trim().isEmpty) return true;
        return false;
      });

      if (body.isEmpty) return;

      await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/profiles/me'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: jsonEncode(body),
      );
    } catch (_) {
      // No rompemos el registro si el perfil no se pudo sincronizar.
    }
  }

  /// Trae del servidor los datos del perfil (teléfono, carrera, foto...) y
  /// los guarda en el teléfono. No falla si no hay conexión.
  static Future<void> refreshProfileFromBackend() =>
      _syncCurrentProfileFromBackend();

  // =====================================================
  // RENOVAR LA SESIÓN
  // =====================================================
  // El token de acceso dura 30 minutos; el de renovación, 30 días. La app
  // renueva el de acceso antes de que venza (al abrir, al volver a la app y
  // cada pocos minutos; ver SessionKeeper).

  static const Duration _refreshMargin = Duration(minutes: 5);
  static Future<bool?>? _refreshing;

  /// Momento en que vence un JWT (sin verificar la firma: solo para saber
  /// cuándo renovarlo).
  static DateTime? _tokenExpiry(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final exp = (payload as Map)['exp'];
      return exp is num
          ? DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000)
          : null;
    } catch (_) {
      return null;
    }
  }

  /// true = hay sesión válida (renovada si hacía falta).
  /// false = el servidor la rechazó (vencida o revocada): hay que entrar de
  /// nuevo. null = no se pudo comprobar (sin conexión).
  static Future<bool?> ensureFreshSession({bool force = false}) {
    return _refreshing ??= _ensureFreshSession(
      force,
    ).whenComplete(() => _refreshing = null);
  }

  static Future<bool?> _ensureFreshSession(bool force) async {
    final prefs = await SharedPreferences.getInstance();
    final access = prefs.getString('access_token') ?? '';
    final refresh = prefs.getString('refresh_token') ?? '';

    final expiry = access.isEmpty ? null : _tokenExpiry(access);
    final stillValid =
        expiry != null && expiry.isAfter(DateTime.now().add(_refreshMargin));
    if (!force && stillValid) return true;
    if (refresh.isEmpty) return stillValid ? true : false;

    try {
      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final newAccess = data['access_token']?.toString() ?? '';
        if (newAccess.isEmpty) return null;
        await prefs.setString('access_token', newAccess);
        return true;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        return false;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _revokeRefreshToken(String refreshToken) async {
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/auth/logout'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  /// Cierra la sesión.
  ///
  /// Con [forgetUser] en false (botón "Cerrar sesión" del perfil) la cuenta
  /// queda recordada en este teléfono: el login muestra "Continuar como…" y
  /// se entra de nuevo con un toque, sin contraseña (como Facebook o
  /// Instagram). Con true se olvida la cuenta y se revoca la sesión en el
  /// servidor.
  static Future<void> logout({bool forgetUser = true}) async {
    final prefs = await SharedPreferences.getInstance();

    // Este teléfono deja de recibir push de la cuenta (antes de borrar tokens).
    await PushService.unregisterDevice();
    RealtimeService.instance.disconnect();

    final refreshToken = prefs.getString('refresh_token') ?? '';
    if (forgetUser) {
      // Revoca la sesión en el servidor (mejor esfuerzo: sin red, igual sale).
      if (refreshToken.isNotEmpty) await _revokeRefreshToken(refreshToken);
      await prefs.remove('refresh_token');
    }

    await prefs.remove('access_token');
    await prefs.setBool('sesion_activa', false);
    await prefs.remove(pendingVerificationKey);

    // Para que la próxima vez se muestre el selector de cuentas de Google.
    if (_googleInit != null) {
      try {
        await _googleInit;
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }

    // Para evitar que aparezca usuario anterior en login rápido.
    if (forgetUser) await prefs.remove('usuario_actual');
  }
}
