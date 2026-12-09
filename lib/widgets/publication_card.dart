import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/widgets/ads/sponsored_post.dart';
import 'package:connect_do/widgets/feed/challenge_card.dart';
import 'package:connect_do/widgets/feed/feed_card_shell.dart';
import 'package:connect_do/widgets/feed/opportunity_card.dart';
import 'package:connect_do/widgets/feed/publication_actions.dart';
import 'package:connect_do/widgets/feed/publication_content.dart';
import 'package:connect_do/widgets/feed/publication_header.dart';
import 'package:connect_do/widgets/feed/publication_media.dart';
import 'package:connect_do/widgets/feed/shared_post_box.dart';

class PublicationCard extends StatefulWidget {
  final PublicationModel post;
  final VoidCallback? onDelete;
  final VoidCallback? onHide;
  final VoidCallback? onSavedChanged;
  final ValueChanged<PublicationModel>? onChanged;
  final int index;

  const PublicationCard({
    super.key,
    required this.post,
    this.onDelete,
    this.onHide,
    this.onSavedChanged,
    this.onChanged,
    this.index = 0,
  });

  @override
  State<PublicationCard> createState() => _PublicationCardState();
}

class _PublicationCardState extends State<PublicationCard>
    with SingleTickerProviderStateMixin {
  /// Publicaciones que ya hicieron su animación de entrada: al volver a
  /// desplazarse hacia ellas aparecen directamente.
  static final Set<String> _alreadyShown = {};

  // El escalonado se hace con un Interval dentro de la misma animación,
  // sin temporizadores.
  late final int _staggerMs = (widget.index * 50).clamp(0, 250);

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 380 + _staggerMs),
  );

  late final Animation<double> _animation = CurvedAnimation(
    parent: _entrance,
    curve: Interval(
      _staggerMs / (380 + _staggerMs),
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  void initState() {
    super.initState();

    if (_alreadyShown.add(widget.post.id)) {
      _entrance.forward();
    } else {
      _entrance.value = 1;
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  final _actionsKey = GlobalKey<PublicationActionsState>();

  /// Versión editada por el autor (se muestra sin recargar el feed).
  PublicationModel? _edited;

  void _onEdited(PublicationModel updated) {
    setState(() => _edited = updated);
    widget.onChanged?.call(updated);
  }

  @override
  void didUpdateWidget(covariant PublicationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) _edited = null;
  }

  @override
  Widget build(BuildContext context) {
    final animation = _animation;
    final post = _edited ?? widget.post;

    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(animation),
        child:
            post.isChallenge
                ? ChallengeCard(
                  post: post,
                  onDelete: widget.onDelete,
                  onHide: widget.onHide,
                  onSavedChanged: widget.onSavedChanged,
                  onChanged: widget.onChanged,
                  onEdited: _onEdited,
                )
                : post.isOpportunity
                ? OpportunityCard(
                  post: post,
                  onDelete: widget.onDelete,
                  onHide: widget.onHide,
                  onSavedChanged: widget.onSavedChanged,
                  onChanged: widget.onChanged,
                  onEdited: _onEdited,
                )
                : FeedCardShell(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 6, 0),
                        child: PublicationHeader(
                          post: post,
                          onDelete: widget.onDelete,
                          onHide: widget.onHide,
                          onEdited: _onEdited,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: PublicationContent(post: post),
                      ),
                      if (post.isShare)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                          child: SharedPostBox(post: post.shared),
                        ),
                      if (PublicationMedia.hasGallery(post)) ...[
                        const SizedBox(height: 12),
                        // De borde a borde; doble toque = me gusta.
                        _DoubleTapLike(
                          onDoubleTap:
                              () =>
                                  _actionsKey.currentState?.likeFromDoubleTap(),
                          child: PublicationMedia(post: post, radius: 0),
                        ),
                      ] else if (post.hasAnyMedia)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: PublicationMedia(post: post),
                        ),
                      if (post.ad != null) ...[
                        const SizedBox(height: 10),
                        SponsoredCta(post: post),
                      ],
                      Padding(
                        padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
                        child: PublicationActions(
                          key: _actionsKey,
                          post: post,
                          onSavedChanged: widget.onSavedChanged,
                          onChanged: widget.onChanged,
                        ),
                      ),
                    ],
                  ),
                ),
      ),
    );
  }
}

/// Doble toque sobre la foto: corazón que aparece y se desvanece.
class _DoubleTapLike extends StatefulWidget {
  final Widget child;
  final VoidCallback onDoubleTap;

  const _DoubleTapLike({required this.child, required this.onDoubleTap});

  @override
  State<_DoubleTapLike> createState() => _DoubleTapLikeState();
}

class _DoubleTapLikeState extends State<_DoubleTapLike>
    with SingleTickerProviderStateMixin {
  late final AnimationController _heart = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.3,
        end: 1.15,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 35,
    ),
    TweenSequenceItem(tween: Tween(begin: 1.15, end: 1), weight: 15),
    TweenSequenceItem(tween: ConstantTween(1), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 1, end: 1.25), weight: 20),
  ]).animate(_heart);

  late final Animation<double> _opacity = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 20),
    TweenSequenceItem(tween: ConstantTween(1), weight: 60),
    TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: 20),
  ]).animate(_heart);

  @override
  void dispose() {
    _heart.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: () {
        widget.onDoubleTap();
        _heart.forward(from: 0);
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          widget.child,
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _heart,
              builder:
                  (_, __) =>
                      _heart.isAnimating
                          ? Opacity(
                            opacity: _opacity.value,
                            child: Transform.scale(
                              scale: _scale.value,
                              child: const Icon(
                                PhosphorIconsFill.heart,
                                size: 96,
                                color: Colors.white,
                                shadows: [
                                  Shadow(
                                    color: Color(0x66000000),
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                            ),
                          )
                          : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}
