import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/services/api_config.dart';

/// Trabajo que un estudiante manda a un reto.
class ChallengeWork {
  final String id;
  final String studentId;
  final String studentName;
  final String studentPhoto;

  /// "Diseño Gráfico · UDB"
  final String studies;
  final String text;
  final String link;
  final List<PublicationMediaItem> media;
  final bool isWinner;

  const ChallengeWork({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.studentPhoto,
    required this.studies,
    required this.text,
    required this.link,
    required this.media,
    required this.isWinner,
  });

  factory ChallengeWork.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key]?.toString() ?? '';
    return ChallengeWork(
      id: text('id'),
      studentId: text('student_id'),
      studentName: text('student_name'),
      studentPhoto: text('student_photo'),
      studies: [
        text('career'),
        text('university'),
      ].where((part) => part.isNotEmpty).join(' · '),
      text: text('text'),
      link: text('link'),
      media: [
        for (final item in json['media_items'] as List? ?? const [])
          PublicationMediaItem.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
      isWinner: json['is_winner'] == true,
    );
  }
}

class Challenge {
  final PublicationModel publication;
  final ChallengeWork? myWork;
  final List<ChallengeWork> winners;

  const Challenge({
    required this.publication,
    required this.myWork,
    required this.winners,
  });

  factory Challenge.fromJson(Map<String, dynamic> json) => Challenge(
    publication: PublicationModel.fromJson(
      Map<String, dynamic>.from(json['publication'] as Map),
    ),
    myWork:
        json['my_submission'] is Map
            ? ChallengeWork.fromJson(
              Map<String, dynamic>.from(json['my_submission'] as Map),
            )
            : null,
    winners: ChallengeService._works(json['winners']),
  );
}

/// Retos de empresas (se publican con PublicationApiService).
class ChallengeService {
  const ChallengeService._();

  static const maxWinners = 3;
  static const maxPhotos = 4;

  static Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token') ?? '';
    if (token.isEmpty) throw Exception('Tu sesión expiró.');
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static dynamic _decode(http.Response response, String fallback) {
    final body = utf8.decode(response.bodyBytes);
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

  static List<ChallengeWork> _works(dynamic data) => [
    for (final item in data as List? ?? const [])
      ChallengeWork.fromJson(Map<String, dynamic>.from(item as Map)),
  ];

  static Future<Challenge> get(String id) async {
    final response = await http.get(
      ApiConfig.uri('/challenges/$id'),
      headers: await _headers(),
    );
    return Challenge.fromJson(
      Map<String, dynamic>.from(
        _decode(response, 'No se pudo cargar el reto.') as Map,
      ),
    );
  }

  /// Todos los trabajos (solo la empresa que lo publicó).
  static Future<List<ChallengeWork>> works(String id) async {
    final response = await http.get(
      ApiConfig.uri('/challenges/$id/submissions'),
      headers: await _headers(),
    );
    return _works(_decode(response, 'No se pudieron cargar los trabajos.'));
  }

  static Future<void> send(
    String id, {
    required String text,
    required String link,
    required List<Map<String, dynamic>> media,
  }) async {
    final response = await http.put(
      ApiConfig.uri('/challenges/$id/submission'),
      headers: await _headers(),
      body: jsonEncode({'text': text, 'link': link, 'media_items': media}),
    );
    _decode(response, 'No se pudo enviar tu trabajo. Revisa el enlace.');
  }

  static Future<void> withdraw(String id) async {
    final response = await http.delete(
      ApiConfig.uri('/challenges/$id/submission'),
      headers: await _headers(),
    );
    _decode(response, 'No se pudo retirar tu trabajo.');
  }

  static Future<Challenge> finish(String id, Set<String> winners) async {
    final response = await http.post(
      ApiConfig.uri('/challenges/$id/finish'),
      headers: await _headers(),
      body: jsonEncode({'winner_ids': winners.toList()}),
    );
    return Challenge.fromJson(
      Map<String, dynamic>.from(
        _decode(response, 'No se pudo guardar el resultado.') as Map,
      ),
    );
  }
}
