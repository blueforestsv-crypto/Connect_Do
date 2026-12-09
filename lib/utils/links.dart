import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connect_do/core/api/api_config.dart';
import 'package:connect_do/screens/main_content/home/publication_detail_screen.dart';

/// Enlace de una publicación, para compartir en cualquier lado.
String postLink(String id) => '${ApiConfig.baseUrl}/p/$id';

final _postLink = RegExp(
  '^(?:${RegExp.escape(ApiConfig.baseUrl)}/p/|connectdo://p/)'
  r'([0-9a-fA-F]{8}-[0-9a-fA-F-]{27})/?(?:[?#].*)?$',
);

/// Id de la publicación si [url] es un enlace nuestro.
String? postIdFromLink(String url) =>
    _postLink.firstMatch(url.trim())?.group(1);

final _url = RegExp(r'(?:https?://|www\.)[^\s<>"]+', caseSensitive: false);

/// Dónde están los enlaces dentro de un texto.
List<({int start, int end})> findLinks(String text) => [
  for (final match in _url.allMatches(text))
    (
      start: match.start,
      // Sin el punto o paréntesis con que termina la frase.
      end:
          match.start +
          match.group(0)!.replaceFirst(RegExp(r'[.,;:!?)\]}»”]+$'), '').length,
    ),
];

Uri? linkUri(String url) {
  final uri = Uri.tryParse(
    url.toLowerCase().startsWith('www.') ? 'https://$url' : url,
  );
  return uri != null &&
          {'http', 'https'}.contains(uri.scheme) &&
          uri.host.isNotEmpty
      ? uri
      : null;
}

/// Abre un enlace: los nuestros dentro de la app y los demás afuera.
Future<void> openLink(BuildContext context, String url) async {
  final id = postIdFromLink(url);
  if (id != null) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PublicationDetailScreen(publicationId: id),
      ),
    );
    return;
  }
  final uri = linkUri(url);
  if (uri == null) return;
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Una red social cuyo enlace se muestra como tarjeta.
class SocialNetwork {
  final String name;
  final IconData icon;
  final Color color;
  final List<String> hosts;

  /// Dónde pedir título y portada (solo las que lo dan gratis).
  final String? oembed;

  const SocialNetwork(
    this.name,
    this.icon,
    this.color,
    this.hosts, [
    this.oembed,
  ]);

  static const all = [
    SocialNetwork(
      'YouTube',
      PhosphorIconsFill.youtubeLogo,
      Color(0xFFFF0000),
      ['youtube.com', 'youtu.be'],
      'https://www.youtube.com/oembed',
    ),
    SocialNetwork(
      'TikTok',
      PhosphorIconsFill.tiktokLogo,
      Color(0xFF111111),
      ['tiktok.com'],
      'https://www.tiktok.com/oembed',
    ),
    SocialNetwork(
      'Spotify',
      PhosphorIconsFill.spotifyLogo,
      Color(0xFF1DB954),
      ['open.spotify.com'],
      'https://open.spotify.com/oembed',
    ),
    SocialNetwork(
      'Instagram',
      PhosphorIconsFill.instagramLogo,
      Color(0xFFE1306C),
      ['instagram.com'],
    ),
    SocialNetwork(
      'Facebook',
      PhosphorIconsFill.facebookLogo,
      Color(0xFF1877F2),
      ['facebook.com', 'fb.watch'],
    ),
    SocialNetwork('X', PhosphorIconsFill.xLogo, Color(0xFF111111), [
      'x.com',
      'twitter.com',
    ]),
  ];

  static SocialNetwork? of(String url) {
    final host = linkUri(url)?.host.toLowerCase();
    if (host == null) return null;
    for (final network in all) {
      if (network.hosts.any((h) => host == h || host.endsWith('.$h'))) {
        return network;
      }
    }
    return null;
  }
}

class LinkPreview {
  final String title;
  final String? image;

  const LinkPreview(this.title, this.image);

  static final Map<String, Future<LinkPreview?>> _cache = {};

  /// Título y portada. Solo se le pregunta a la misma red del enlace, así
  /// nadie puede hacer que tu teléfono visite otra página.
  static Future<LinkPreview?> load(String url) =>
      _cache.putIfAbsent(url, () => _load(url));

  static Future<LinkPreview?> _load(String url) async {
    final endpoint = SocialNetwork.of(url)?.oembed;
    if (endpoint == null) return null;
    try {
      final response = await http
          .get(
            Uri.parse(endpoint).replace(
              queryParameters: {
                'url': linkUri(url).toString(),
                'format': 'json',
              },
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final title = data['title']?.toString().trim() ?? '';
      final image = data['thumbnail_url']?.toString() ?? '';
      if (title.isEmpty && image.isEmpty) return null;
      return LinkPreview(title, image.startsWith('https://') ? image : null);
    } catch (_) {
      return null;
    }
  }
}
