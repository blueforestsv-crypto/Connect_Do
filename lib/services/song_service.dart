import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/core/api/api_config.dart';

/// Una canción del catálogo (resultado de la búsqueda).
class SongTrack {
  final String title;
  final String artist;
  final String artworkUrl;
  final String appleUrl;

  const SongTrack({
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.appleUrl,
  });
}

class SongReactor {
  final String id;
  final String name;
  final String photo;
  final String emoji;

  const SongReactor({
    required this.id,
    required this.name,
    required this.photo,
    required this.emoji,
  });
}

/// La canción de hoy de alguien.
class DailySong {
  final String userId;
  final String name;
  final String photo;
  final bool isMe;
  final String title;
  final String artist;
  final String artworkUrl;
  final String appleUrl;
  final String? note;
  final Map<String, int> reactions;
  final String? myReaction;

  /// Quiénes reaccionaron (solo viene en la mía).
  final List<SongReactor> reactors;

  const DailySong({
    required this.userId,
    required this.name,
    required this.photo,
    required this.isMe,
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.appleUrl,
    required this.note,
    required this.reactions,
    required this.myReaction,
    required this.reactors,
  });

  static const emojis = ['🔥', '😍', '😭', '💃', '😂'];

  String get firstName => name.split(' ').first;

  /// El reproductor oficial de Apple Music, si la canción lo tiene.
  Uri? get playerUri {
    final uri = Uri.tryParse(appleUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'music.apple.com' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    // Sin el resto de los parámetros (rastreo de la búsqueda).
    final track = uri.queryParameters['i'];
    return Uri(
      scheme: 'https',
      host: 'embed.music.apple.com',
      path: uri.path,
      queryParameters: {if (track != null) 'i': track, 'l': 'es-MX'},
    );
  }

  /// Dónde escucharla completa: en la app de música de cada quien.
  List<({String label, Uri uri})> get links {
    final query = '$title $artist';
    return [
      (label: 'Apple Music', uri: Uri.parse(appleUrl)),
      (
        label: 'Spotify',
        uri: Uri(
          scheme: 'https',
          host: 'open.spotify.com',
          pathSegments: ['search', query],
        ),
      ),
      (
        label: 'YouTube',
        uri: Uri.https('www.youtube.com', '/results', {'search_query': query}),
      ),
    ];
  }

  static DailySong? fromJson(dynamic json) {
    if (json is! Map) return null;
    String text(String key) => json[key]?.toString() ?? '';
    return DailySong(
      userId: text('user_id'),
      name: text('name'),
      photo: text('photo'),
      isMe: json['is_me'] == true,
      title: text('title'),
      artist: text('artist'),
      artworkUrl: text('artwork_url'),
      appleUrl: text('apple_url'),
      note: text('note').isEmpty ? null : text('note'),
      reactions: {
        for (final e in (json['reactions'] as Map? ?? const {}).entries)
          e.key.toString(): (e.value as num).toInt(),
      },
      myReaction: json['my_reaction']?.toString(),
      reactors: [
        for (final r in json['reactors'] as List? ?? const [])
          SongReactor(
            id: r['id'].toString(),
            name: r['name']?.toString() ?? '',
            photo: r['photo']?.toString() ?? '',
            emoji: r['emoji']?.toString() ?? '',
          ),
      ],
    );
  }
}

/// Mi canción de hoy y las de mis amigos.
class SongService {
  const SongService._();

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
      return body.isEmpty ? null : jsonDecode(body);
    }
    var message = fallback;
    try {
      final data = jsonDecode(body);
      if (data is Map && data['detail'] is String) message = data['detail'];
    } catch (_) {}
    throw Exception(message);
  }

  static DailySong _song(http.Response response, String fallback) =>
      DailySong.fromJson(_decode(response, fallback))!;

  /// Busca en el catálogo de Apple Music (gratis y sin cuenta).
  static Future<List<SongTrack>> search(String query) async {
    final http.Response response;
    try {
      response = await http
          .get(
            Uri.https('itunes.apple.com', '/search', {
              'term': query,
              'media': 'music',
              'entity': 'song',
              'country': 'SV',
              'limit': '25',
            }),
          )
          .timeout(_timeout);
    } catch (_) {
      throw Exception('Revisa tu conexión e inténtalo de nuevo.');
    }
    // 403 o 429: demasiadas búsquedas seguidas.
    if (response.statusCode != 200) {
      throw Exception('El buscador está ocupado. Espera un momento.');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    return [
      for (final item in data['results'] as List? ?? const [])
        if ((item['trackName'] ?? '') != '' &&
            (item['trackViewUrl'] ?? '') != '')
          SongTrack(
            title: item['trackName'].toString(),
            artist: item['artistName']?.toString() ?? '',
            artworkUrl: (item['artworkUrl100']?.toString() ?? '').replaceFirst(
              '100x100',
              '400x400',
            ),
            appleUrl: item['trackViewUrl'].toString(),
          ),
    ];
  }

  static Future<List<DailySong>> today() async {
    final response = await http
        .get(_uri('/songs'), headers: await _headers())
        .timeout(_timeout);
    final data = _decode(response, 'No se pudieron cargar las canciones.');
    return [
      for (final item in data as List)
        if (DailySong.fromJson(item) case final song?) song,
    ];
  }

  /// El servidor acepta de 1 a 200 caracteres.
  static String _fit(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return 'Desconocido';
    return clean.runes.length <= 200
        ? clean
        : String.fromCharCodes(clean.runes.take(200));
  }

  static Future<DailySong> set(SongTrack track, String note) async {
    final response = await http.put(
      _uri('/songs/me'),
      headers: await _headers(),
      body: jsonEncode({
        'title': _fit(track.title),
        'artist': _fit(track.artist),
        'artwork_url': track.artworkUrl.isEmpty ? null : track.artworkUrl,
        'apple_url': track.appleUrl,
        'note': note,
      }),
    );
    return _song(response, 'No se pudo poner tu canción.');
  }

  static Future<void> remove() async {
    final response = await http.delete(
      _uri('/songs/me'),
      headers: await _headers(),
    );
    _decode(response, 'No se pudo quitar tu canción.');
  }

  /// [emoji] null quita la reacción.
  static Future<DailySong> react(String ownerId, String? emoji) async {
    final uri = _uri('/songs/$ownerId/reaction');
    final headers = await _headers();
    return _song(
      emoji == null
          ? await http.delete(uri, headers: headers)
          : await http.put(
            uri,
            headers: headers,
            body: jsonEncode({'emoji': emoji}),
          ),
      'No se pudo reaccionar.',
    );
  }
}
