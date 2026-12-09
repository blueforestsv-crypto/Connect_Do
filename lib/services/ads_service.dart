import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/core/api/api_config.dart';
import 'package:connect_do/models/publication_model.dart';

/// Tamaño estimado del público y opciones para elegirlo.
class AudienceEstimate {
  final int people;
  final List<String> universities;
  final List<String> careers;

  const AudienceEstimate({
    required this.people,
    required this.universities,
    required this.careers,
  });
}

/// Una campaña por revisar (solo moderadores).
class PendingAd {
  final String campaignId;
  final String companyName;
  final String name;
  final String objective;
  final String publicationText;
  final int budgetCents;
  final String budgetType;
  final DateTime endsAt;
  final List<String> audience;

  const PendingAd({
    required this.campaignId,
    required this.companyName,
    required this.name,
    required this.objective,
    required this.publicationText,
    required this.budgetCents,
    required this.budgetType,
    required this.endsAt,
    required this.audience,
  });
}

/// Anuncios: los que se muestran, "Promocionar" y la revisión.
class AdsService {
  const AdsService._();

  static const _timeout = Duration(seconds: 15);

  /// Precio por mil vistas, en centavos (igual que el servidor).
  static const cpmCents = 200;

  static const objectives = {
    'reach': 'Alcance',
    'applications': 'Postulaciones',
    'followers': 'Seguidores',
  };

  static Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token') ?? '';
    if (token.isEmpty) throw Exception('Tu sesión expiró.');
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static Uri _uri(String path, [Map<String, dynamic>? query]) =>
      Uri.parse('${ApiConfig.baseUrl}$path').replace(queryParameters: query);

  static dynamic _decode(http.Response response, String fallback) {
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body.isEmpty ? null : jsonDecode(body);
    }
    var message = fallback;
    try {
      final data = jsonDecode(body);
      if (data is Map && data['detail'] is String) message = data['detail'];
    } catch (_) {}
    throw Exception(message);
  }

  /// Anuncios para el inicio (`feed`) o Empleos (`jobs`). Son un extra: si
  /// algo falla, no hay anuncios.
  static Future<List<PublicationModel>> serve(
    String placement, {
    int limit = 2,
  }) async {
    try {
      final response = await http
          .get(
            _uri('/ads/serve', {'placement': placement, 'limit': '$limit'}),
            headers: await _headers(),
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return const [];
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return [
        for (final item in data as List)
          PublicationModel.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Tocaron el anuncio. No importa si falla.
  static Future<void> click(String adId) async {
    try {
      await http
          .post(_uri('/ads/$adId/click'), headers: await _headers())
          .timeout(_timeout);
    } catch (_) {}
  }

  static Future<AudienceEstimate> estimate({
    List<String> universities = const [],
    List<String> careers = const [],
  }) async {
    final response = await http
        .get(
          _uri('/ads/audience-estimate', {
            if (universities.isNotEmpty) 'universities': universities,
            if (careers.isNotEmpty) 'careers': careers,
          }),
          headers: await _headers(),
        )
        .timeout(_timeout);
    final data = _decode(response, 'No se pudo calcular el público.') as Map;
    List<String> list(String key) => [
      for (final item in data[key] as List? ?? const []) item.toString(),
    ];
    return AudienceEstimate(
      people: (data['people'] as num?)?.toInt() ?? 0,
      universities: list('universities'),
      careers: list('careers'),
    );
  }

  /// Crea la campaña completa (campaña, conjunto y anuncio). Queda en
  /// revisión.
  static Future<void> promote({
    required PublicationModel post,
    required String objective,
    required int dailyBudgetCents,
    required int days,
    List<String> universities = const [],
    List<String> careers = const [],
  }) async {
    final title = post.displayTitle.trim().replaceAll(RegExp(r'\s+'), ' ');
    final name = 'Promoción: $title';
    final response = await http
        .post(
          _uri('/ads/campaigns'),
          headers: await _headers(),
          body: jsonEncode({
            'name': name.length > 120 ? '${name.substring(0, 117)}...' : name,
            'objective': objective,
            'publication_id': post.id,
            'budget_type': 'daily',
            'budget_cents': dailyBudgetCents,
            'ends_at':
                DateTime.now()
                    .toUtc()
                    .add(Duration(days: days))
                    .toIso8601String(),
            'audience': {'universities': universities, 'careers': careers},
            'placements': ['feed', if (objective == 'applications') 'jobs'],
          }),
        )
        .timeout(_timeout);
    _decode(response, 'No se pudo crear el anuncio.');
  }

  static Future<List<PendingAd>> pending() async {
    final response = await http
        .get(_uri('/admin/ads/pending'), headers: await _headers())
        .timeout(_timeout);
    final data = _decode(response, 'No se pudieron cargar los anuncios.');
    return [
      for (final item in data as List)
        PendingAd(
          campaignId: item['campaign']['id'].toString(),
          companyName: item['company_name']?.toString() ?? '',
          name: item['campaign']['name']?.toString() ?? '',
          objective: item['campaign']['objective']?.toString() ?? '',
          publicationText: item['publication_text']?.toString() ?? '',
          budgetCents: (item['campaign']['budget_cents'] as num).toInt(),
          budgetType: item['campaign']['budget_type']?.toString() ?? 'daily',
          endsAt:
              DateTime.tryParse(item['campaign']['ends_at'].toString()) ??
              DateTime.now(),
          audience: [
            for (final key in ['universities', 'careers', 'academic_levels'])
              for (final value
                  in item['campaign']['audience'][key] as List? ?? const [])
                value.toString(),
          ],
        ),
    ];
  }

  static Future<void> review(
    String campaignId, {
    required bool approved,
    String? reason,
  }) async {
    final response = await http
        .post(
          _uri('/admin/ads/$campaignId/review'),
          headers: await _headers(),
          body: jsonEncode({'approved': approved, 'reason': reason}),
        )
        .timeout(_timeout);
    _decode(response, 'No se pudo guardar.');
  }

  /// "$3" o "$2.50".
  static String money(int cents) =>
      cents % 100 == 0
          ? '\$${cents ~/ 100}'
          : '\$${(cents / 100).toStringAsFixed(2)}';

  /// Vistas aproximadas que paga ese dinero.
  static int viewsFor(int cents) => cents * 1000 ~/ cpmCents;
}
