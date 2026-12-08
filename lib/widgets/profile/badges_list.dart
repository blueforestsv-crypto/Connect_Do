import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/screens/challenges/challenge_screen.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/feed/challenge_card.dart';

/// Insignias por ganar retos: "Diseña nuestro logo · Tech SV · 2026".
class BadgesList extends StatelessWidget {
  /// Tal como vienen en el perfil público ("badges").
  final List<dynamic> badges;

  const BadgesList({super.key, required this.badges});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Column(
      children: [
        for (final badge in badges.whereType<Map>())
          InkWell(
            onTap:
                badge['challenge_id'] == null
                    ? null
                    : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => ChallengeScreen(
                              challengeId: badge['challenge_id'].toString(),
                            ),
                      ),
                    ),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: challengeColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      PhosphorIconsFill.trophy,
                      color: challengeColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          badge['title']?.toString() ?? 'Reto',
                          style: TextStyle(
                            fontFamily: Brand.displayFont,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: palette.title,
                          ),
                        ),
                        Text(
                          [
                            'Ganó el reto de ${badge['company'] ?? 'la empresa'}',
                            if (DateTime.tryParse('${badge['date']}')
                                case final date?)
                              '${date.year}',
                          ].join(' · '),
                          style: TextStyle(
                            fontFamily: Brand.displayFont,
                            fontSize: 12.5,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
