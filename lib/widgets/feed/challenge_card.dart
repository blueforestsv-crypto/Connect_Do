import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/challenges/challenge_screen.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';
import 'package:connect_do/widgets/feed/expandable_text.dart';
import 'package:connect_do/widgets/feed/feed_card_shell.dart';
import 'package:connect_do/widgets/feed/offer_extras.dart';
import 'package:connect_do/widgets/feed/publication_actions.dart';
import 'package:connect_do/widgets/feed/publication_header.dart';
import 'package:connect_do/widgets/feed/publication_media.dart';

const challengeColor = Color(0xFFD97706);

/// Etiquetas de un reto: cuánto queda, qué se gana y cuántos participan.
class ChallengeFacts extends StatelessWidget {
  final PublicationModel post;

  const ChallengeFacts({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final muted = AuthPalette.of(context).muted;
    final open = post.challengeState == ChallengeState.open;
    final count = post.participantsCount;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        const StatusPill(
          label: 'Reto',
          color: challengeColor,
          icon: PhosphorIconsBold.trophy,
        ),
        StatusPill(
          label: post.challengeTimeLabel,
          color: open ? Brand.blue : muted,
          icon: PhosphorIconsBold.clock,
        ),
        if (post.prize != null)
          StatusPill(
            label: 'Premio: ${post.prize}',
            color: Brand.success,
            icon: PhosphorIconsBold.gift,
          ),
        if (count > 0)
          StatusPill(
            label: count == 1 ? '1 participante' : '$count participantes',
            color: muted,
            icon: PhosphorIconsBold.usersThree,
          ),
      ],
    );
  }
}

/// Reto de una empresa en el feed.
class ChallengeCard extends StatefulWidget {
  final PublicationModel post;
  final VoidCallback? onDelete;
  final VoidCallback? onHide;
  final VoidCallback? onSavedChanged;
  final ValueChanged<PublicationModel>? onChanged;
  final ValueChanged<PublicationModel>? onEdited;

  const ChallengeCard({
    super.key,
    required this.post,
    this.onDelete,
    this.onHide,
    this.onSavedChanged,
    this.onChanged,
    this.onEdited,
  });

  @override
  State<ChallengeCard> createState() => _ChallengeCardState();
}

class _ChallengeCardState extends State<ChallengeCard> {
  late PublicationModel _post = widget.post;

  @override
  void didUpdateWidget(covariant ChallengeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post != widget.post) _post = widget.post;
  }

  Future<void> _open() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => ChallengeScreen(
              challengeId: _post.id,
              // Lo que cambie adentro se ve al volver.
              onChanged: (updated) {
                if (mounted) setState(() => _post = updated);
              },
            ),
      ),
    );
  }

  String get _action {
    if (_post.isMine) {
      return switch (_post.challengeState) {
        ChallengeState.judging => 'Elegir ganadores',
        ChallengeState.finished => 'Ver resultado',
        ChallengeState.open => 'Ver trabajos',
      };
    }
    return switch (_post.challengeState) {
      ChallengeState.finished => 'Ver ganadores',
      ChallengeState.judging => 'Ver reto',
      ChallengeState.open =>
        _post.participating ? 'Ver mi trabajo' : 'Participar',
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final post = _post;
    final open = post.challengeState == ChallengeState.open;
    final highlight =
        post.isMine
            ? post.challengeState == ChallengeState.judging
            : open && !post.participating;

    return FeedCardShell(
      accent: challengeColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PublicationHeader(
            post: post,
            onDelete: widget.onDelete,
            onHide: widget.onHide,
            onEdited: widget.onEdited,
          ),
          const SizedBox(height: 14),
          ChallengeFacts(post: post),
          const SizedBox(height: 10),
          Text(
            post.title,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontSize: 19,
              height: 1.25,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: palette.title,
            ),
          ),
          const SizedBox(height: 8),
          ExpandableText(
            text: post.description,
            textColor: palette.label,
            mentions: post.mentions,
          ),
          if (post.hasAnyMedia) ...[
            const SizedBox(height: 14),
            PublicationMedia(post: post),
          ],
          if (post.match != null && open && !post.participating) ...[
            const SizedBox(height: 14),
            OfferMatch(match: post.match!, what: 'este reto'),
          ],
          const SizedBox(height: 16),
          if (highlight)
            GradientButton(
              text: _action,
              trailingIcon: PhosphorIconsRegular.trophy,
              onPressed: _open,
            )
          else
            OutlineActionButton(
              text: _action,
              icon: PhosphorIconsRegular.trophy,
              onPressed: _open,
            ),
          const SizedBox(height: 12),
          PublicationActions(
            post: post,
            onSavedChanged: widget.onSavedChanged,
            onChanged: widget.onChanged,
          ),
        ],
      ),
    );
  }
}
