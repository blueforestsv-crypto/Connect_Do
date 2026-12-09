import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/screens/main_content/home/publication_detail_screen.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/links.dart';
import 'package:connect_do/widgets/social/share_to_chat.dart';

/// Texto de un mensaje: los enlaces se pueden tocar; una publicación
/// compartida o un post de otra red se ven como tarjeta.
class MessageText extends StatefulWidget {
  final String text;

  /// Burbuja azul (mía): texto blanco.
  final bool onDark;

  const MessageText({super.key, required this.text, required this.onDark});

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final text = widget.text;

    final shared = sharedPostPattern.firstMatch(text);
    if (shared != null) {
      return SharedPostCard(
        postId: shared.group(1)!,
        title: (shared.group(2) ?? '').trim(),
        onDark: widget.onDark,
      );
    }

    final links = findLinks(text);
    final fg = widget.onDark ? Colors.white : AuthPalette.of(context).title;
    final style = TextStyle(
      fontFamily: Brand.displayFont,
      fontSize: 15,
      height: 1.35,
      color: fg,
    );
    if (links.isEmpty) return Text(text, style: style);

    final first = text.substring(links.first.start, links.first.end);
    final postId = postIdFromLink(first);
    final network = SocialNetwork.of(first);
    final card =
        postId != null
            ? SharedPostCard(postId: postId, title: '', onDark: widget.onDark)
            : network != null
            ? LinkCard(url: first, network: network, onDark: widget.onDark)
            : null;
    // Si el mensaje es solo el enlace, basta la tarjeta.
    final onlyLink = text.trim() == first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (card != null)
          Padding(
            padding: EdgeInsets.only(bottom: onlyLink ? 0 : 6),
            child: card,
          ),
        if (card == null || !onlyLink)
          Text.rich(TextSpan(children: _spans(text, links)), style: style),
      ],
    );
  }

  List<InlineSpan> _spans(String text, List<({int start, int end})> links) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final link in links) {
      if (link.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, link.start)));
      }
      final url = text.substring(link.start, link.end);
      final recognizer =
          TapGestureRecognizer()..onTap = () => openLink(context, url);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: url,
          recognizer: recognizer,
          style: TextStyle(
            color: widget.onDark ? Colors.white : Brand.blue,
            decoration: TextDecoration.underline,
            decorationColor: widget.onDark ? Colors.white : Brand.blue,
          ),
        ),
      );
      cursor = link.end;
    }
    if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
    return spans;
  }
}

/// Caja de las tarjetas dentro de una burbuja.
class _CardBox extends StatelessWidget {
  final bool onDark;
  final VoidCallback onTap;
  final Widget child;

  const _CardBox({
    required this.onDark,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 230,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color:
              onDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Brand.blue.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
        ),
        child: child,
      ),
    );
  }
}

/// Publicación compartida por chat: la abre al tocarla.
class SharedPostCard extends StatelessWidget {
  final String postId;
  final String title;
  final bool onDark;

  const SharedPostCard({
    super.key,
    required this.postId,
    required this.title,
    required this.onDark,
  });

  @override
  Widget build(BuildContext context) {
    final fg = onDark ? Colors.white : AuthPalette.of(context).title;

    return _CardBox(
      onDark: onDark,
      onTap:
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PublicationDetailScreen(publicationId: postId),
            ),
          ),
      child: _CardRow(
        icon: PhosphorIconsFill.newspaper,
        iconColor: fg,
        label: 'Publicación compartida',
        title: title.isEmpty ? 'Ver publicación' : title,
        color: fg,
      ),
    );
  }
}

/// Post de otra red (YouTube, TikTok, Instagram…).
class LinkCard extends StatelessWidget {
  final String url;
  final SocialNetwork network;
  final bool onDark;

  const LinkCard({
    super.key,
    required this.url,
    required this.network,
    required this.onDark,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final fg = onDark ? Colors.white : palette.title;

    return _CardBox(
      onDark: onDark,
      onTap: () => openLink(context, url),
      child: FutureBuilder<LinkPreview?>(
        future: LinkPreview.load(url),
        builder: (context, snapshot) {
          final preview = snapshot.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (preview?.image case final image?)
                Image(
                  image: CachedNetworkImageProvider(image),
                  height: 130,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              _CardRow(
                icon: network.icon,
                iconColor:
                    onDark || palette.isDark ? Colors.white : network.color,
                label: network.name,
                title:
                    (preview?.title ?? '').isEmpty
                        ? 'Ver en ${network.name}'
                        : preview!.title,
                color: fg,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CardRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String title;
  final Color color;

  const _CardRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.title,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: color.withValues(alpha: 0.75),
                  ),
                ),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          Icon(PhosphorIconsRegular.caretRight, color: color, size: 16),
        ],
      ),
    );
  }
}
