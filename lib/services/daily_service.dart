import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/core/api/api_config.dart';

class DailyFriend {
  final String id;
  final String name;
  final String photo;
  final int option;

  const DailyFriend({
    required this.id,
    required this.name,
    required this.photo,
    required this.option,
  });
}

/// La pregunta de hoy, mi respuesta, cómo votaron todos y mi racha.
class DailyQuestion {
  final String question;
  final List<String> options;
  final int? myAnswer;
  final List<int>? results;
  final int total;
  final List<DailyFriend> friends;
  final int streak;
  final int bestStreak;

  /// Si hoy no responde, mañana la racha vuelve a cero.
  final bool streakAtRisk;

  const DailyQuestion({
    required this.question,
    required this.options,
    required this.myAnswer,
    required this.results,
    required this.total,
    required this.friends,
    required this.streak,
    required this.bestStreak,
    required this.streakAtRisk,
  });

  bool get answered => myAnswer != null;

  /// Porcentaje (0–100) de una opción.
  int percent(int option) {
    final counts = results;
    if (counts == null || total == 0) return 0;
    return (counts[option] * 100 / total).round();
  }

  factory DailyQuestion.fromJson(Map<String, dynamic> json) {
    final streak = json['streak'] as Map? ?? const {};
    return DailyQuestion(
      question: json['question']?.toString() ?? '',
      options: [
        for (final option in json['options'] as List? ?? const [])
          option.toString(),
      ],
      myAnswer: (json['my_answer'] as num?)?.toInt(),
      results:
          json['results'] is List
              ? [for (final n in json['results'] as List) (n as num).toInt()]
              : null,
      total: (json['total'] as num?)?.toInt() ?? 0,
      friends: [
        for (final f in json['friends'] as List? ?? const [])
          DailyFriend(
            id: f['id'].toString(),
            name: f['name']?.toString() ?? '',
            photo: f['photo']?.toString() ?? '',
            option: (f['option'] as num).toInt(),
          ),
      ],
      streak: (streak['current'] as num?)?.toInt() ?? 0,
      bestStreak: (streak['best'] as num?)?.toInt() ?? 0,
      streakAtRisk: streak['at_risk'] == true,
    );
  }
}

class RankingEntry {
  final int rank;
  final String university;
  final int points;
  final int students;

  const RankingEntry({
    required this.rank,
    required this.university,
    required this.points,
    required this.students,
  });

  static RankingEntry fromJson(Map json) => RankingEntry(
    rank: (json['rank'] as num).toInt(),
    university: json['university']?.toString() ?? '',
    points: (json['points'] as num).toInt(),
    students: (json['students'] as num?)?.toInt() ?? 0,
  );
}

class UniversityRanking {
  final List<RankingEntry> entries;
  final RankingEntry? mine;
  final int myPoints;
  final Map<String, int> points;

  const UniversityRanking({
    required this.entries,
    required this.mine,
    required this.myPoints,
    required this.points,
  });
}

/// La del día y el ranking de universidades.
class DailyService {
  const DailyService._();

  static const _timeout = Duration(seconds: 15);

  static Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token') ?? '';
    if (token.isEmpty) throw Exception('Tu sesión expiró.');
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static Uri _uri(String path) => Uri.parse('${ApiConfig.baseUrl}$path');

  static dynamic _decode(http.Response response, String fallback) {
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(body);
    }
    var message = fallback;
    try {
      final data = jsonDecode(body);
      if (data is Map && data['detail'] is String) message = data['detail'];
    } catch (_) {}
    throw Exception(message);
  }

  static Future<DailyQuestion> today() async {
    final response = await http
        .get(_uri('/daily'), headers: await _headers())
        .timeout(_timeout);
    return DailyQuestion.fromJson(
      Map<String, dynamic>.from(
        _decode(response, 'No se pudo cargar la pregunta.') as Map,
      ),
    );
  }

  static Future<DailyQuestion> answer(int option) async {
    final response = await http
        .post(
          _uri('/daily/answer'),
          headers: await _headers(),
          body: jsonEncode({'option': option}),
        )
        .timeout(_timeout);
    return DailyQuestion.fromJson(
      Map<String, dynamic>.from(
        _decode(response, 'No se pudo guardar tu respuesta.') as Map,
      ),
    );
  }

  static Future<UniversityRanking> ranking() async {
    final response = await http
        .get(_uri('/rankings/universities'), headers: await _headers())
        .timeout(_timeout);
    final data =
        _decode(response, 'No se pudo cargar el ranking.')
            as Map<String, dynamic>;
    final mine = data['mine'] as Map?;
    return UniversityRanking(
      entries: [
        for (final e in data['entries'] as List? ?? const [])
          RankingEntry.fromJson(e as Map),
      ],
      mine: mine == null ? null : RankingEntry.fromJson(mine),
      myPoints: (mine?['my_points'] as num?)?.toInt() ?? 0,
      points: {
        for (final e in (data['points'] as Map? ?? const {}).entries)
          e.key.toString(): (e.value as num).toInt(),
      },
    );
  }
}
