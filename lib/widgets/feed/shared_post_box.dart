import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/main_content/home/publication_detail_screen.dart';
import 'package:connect_do/screens/people/user_profile_screen.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/common/verified_badge.dart';
import 'package:connect_do/widgets/feed/publication_media.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';

/// La publicación original dentro de una compartida. Sin [post], ya no se
/// puede ver (la borraron o no es pública).
class SharedPostBox extends StatelessWidget {
  final PublicationModel? post;
  final bool showMedia;

  const SharedPostBox({super.key, required this.post, this.showMedia = true});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final post = this.post;
    final border = BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: palette.cardBorder),
    );

    if (post == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: border,
        child: Row(
          children: [
            Icon(
              PhosphorIconsRegular.lockSimple,
              size: 20,
              color: palette.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Esta publicación ya no está disponible.',
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 13.5,
                  color: palette.muted,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final description = post.description.trim();
    // En las ofertas y retos el título dice lo importante.
    final title =
        post.isOpportunity || post.isChallenge || description.isEmpty
            ? post.title.trim()
            : '';

    void open(Widget screen) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => open(PublicationDetailScreen(publicationId: post.id)),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => open(UserProfileScreen(userId: post.authorId)),
                    child: Row(
                      children: [
                        UserAvatar(
                          name: post.userName,
                          photo: post.userPhoto,
                          radius: 14,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            post.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: Brand.displayFont,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: palette.title,
                            ),
                          ),
                        ),
                        if (post.authorIsCompany) ...[
                          const SizedBox(width: 4),
                          VerifiedBadge(verified: post.authorVerified),
                        ],
                        const SizedBox(width: 8),
                        Text(
                          timeAgo(post.createdAt),
                          style: TextStyle(
                            fontFamily: Brand.displayFont,
                            fontSize: 12,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (post.isOpportunity || post.isChallenge) ...[
                    const SizedBox(height: 8),
                    Text(
                      post.typeLabel,
                      style: const TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Brand.blue,
                      ),
                    ),
                  ],
                  if (title.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.title,
                      ),
                    ),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      description,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: palette.label,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (showMedia && PublicationMedia.hasGallery(post))
              PublicationMedia(post: post, radius: 0),
          ],
        ),
      ),
    );
  }
}
