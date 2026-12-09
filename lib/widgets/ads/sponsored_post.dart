import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/main_content/home/publication_detail_screen.dart';
import 'package:connect_do/screens/people/user_profile_screen.dart';
import 'package:connect_do/services/ads_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/publication_card.dart';

/// Un anuncio en el inicio o en Empleos: la publicación con "Patrocinado".
/// El primer toque en cualquier parte cuenta como clic (como "Clics (todos)"
/// de Meta).
class SponsoredPost extends StatefulWidget {
  final PublicationModel post;
  final VoidCallback? onHide;
  final int index;

  const SponsoredPost({
    super.key,
    required this.post,
    this.onHide,
    this.index = 0,
  });

  @override
  State<SponsoredPost> createState() => _SponsoredPostState();
}

class _SponsoredPostState extends State<SponsoredPost> {
  bool _counted = false;
  Offset? _down;
  DateTime? _downAt;

  void _count() {
    final ad = widget.post.ad;
    if (_counted || ad == null) return;
    _counted = true;
    AdsService.click(ad.id);
  }

  /// Solo toques, no desplazamientos.
  void _onUp(PointerUpEvent event) {
    final down = _down;
    final downAt = _downAt;
    if (down == null || downAt == null) return;
    final quick = DateTime.now().difference(downAt).inMilliseconds < 600;
    if (quick && (event.position - down).distance < 18) _count();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        _down = event.position;
        _downAt = DateTime.now();
      },
      onPointerUp: _onUp,
      child: PublicationCard(
        post: widget.post,
        index: widget.index,
        onHide: widget.onHide,
      ),
    );
  }
}

/// El botón del anuncio (Ver más / Ver perfil). Las ofertas ya traen su
/// propio "Postularme".
class SponsoredCta extends StatelessWidget {
  final PublicationModel post;

  const SponsoredCta({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final ad = post.ad;
    if (ad == null) return const SizedBox.shrink();
    final palette = AuthPalette.of(context);

    return Material(
      color: Brand.blue.withValues(alpha: 0.08),
      child: InkWell(
        onTap:
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (_) =>
                        ad.objective == 'followers'
                            ? UserProfileScreen(userId: post.authorId)
                            : PublicationDetailScreen(publicationId: post.id),
              ),
            ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  post.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 13.5,
                    color: palette.muted,
                  ),
                ),
              ),
              Text(
                ad.cta,
                style: const TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Brand.blue,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                PhosphorIconsBold.caretRight,
                size: 14,
                color: Brand.blue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
