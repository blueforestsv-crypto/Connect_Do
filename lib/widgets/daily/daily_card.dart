import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/screens/daily/ranking_screen.dart';
import 'package:connect_do/services/daily_service.dart';
import 'package:connect_do/services/user_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/feed/feed_card_shell.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';

/// "La del día": una pregunta rápida al día, con racha. Arriba del inicio.
/// Si no hay conexión (o es una empresa), no ocupa espacio.
class DailyCard extends StatefulWidget {
  /// Cambia al refrescar el inicio.
  final int refreshKey;

  const DailyCard({super.key, this.refreshKey = 0});

  @override
  State<DailyCard> createState() => _DailyCardState();
}

class _DailyCardState extends State<DailyCard> {
  DailyQuestion? _daily;
  int? _sending;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DailyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) _load();
  }

  Future<void> _load() async {
    try {
      final user = await UserService.getUser();
      if (user['account_type'] == 'company') return;
      final daily = await DailyService.today();
      if (mounted) setState(() => _daily = daily);
    } catch (_) {
      // Es un extra: sin conexión simplemente no aparece.
    }
  }

  Future<void> _answer(int option) async {
    if (_sending != null) return;
    HapticFeedback.selectionClick();
    setState(() => _sending = option);
    try {
      final daily = await DailyService.answer(option);
      if (mounted) setState(() => _daily = daily);
    } catch (error) {
      if (mounted) {
        showAuthMessage(
          context,
          error.toString().replaceFirst('Exception: ', ''),
        );
        // Pudo responder en otro teléfono.
        await _load();
      }
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final daily = _daily;
    if (daily == null || daily.options.isEmpty) return const SizedBox.shrink();
    final palette = AuthPalette.of(context);

    return FeedCardShell(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Wrap: con letra grande, la racha baja a otra línea.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                'La del día',
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: Brand.blue,
                ),
              ),
              if (daily.streak > 0)
                Tooltip(
                  message: 'Tu mejor racha: ${daily.bestStreak} días',
                  child: Text(
                    '🔥 ${daily.streak} '
                    '${daily.streak == 1 ? 'día' : 'días'}',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: palette.title,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            daily.question,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: palette.title,
            ),
          ),
          if (!daily.answered && daily.streakAtRisk) ...[
            const SizedBox(height: 2),
            Text(
              'Responde para no perder tu racha de ${daily.streak} '
              '${daily.streak == 1 ? 'día' : 'días'}.',
              style: const TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 13,
                color: Brand.warning,
              ),
            ),
          ],
          const SizedBox(height: 12),
          for (var i = 0; i < daily.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Option(
                label: daily.options[i],
                answered: daily.answered,
                mine: daily.myAnswer == i,
                percent: daily.percent(i),
                loading: _sending == i,
                friends: [
                  for (final f in daily.friends)
                    if (f.option == i) f,
                ],
                onTap: daily.answered ? null : () => _answer(i),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  daily.answered
                      ? '${daily.total} '
                          '${daily.total == 1 ? 'persona respondió' : 'personas respondieron'}'
                          ' · mañana hay otra'
                      : 'Responde para ver qué dicen los demás',
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 12.5,
                    color: palette.muted,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const RankingScreen()),
                    ),
                icon: const Icon(PhosphorIconsFill.trophy, size: 16),
                label: const Text('Ranking'),
                style: TextButton.styleFrom(
                  foregroundColor: Brand.blue,
                  textStyle: const TextStyle(
                    fontFamily: Brand.displayFont,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  final String label;
  final bool answered;
  final bool mine;
  final int percent;
  final bool loading;
  final List<DailyFriend> friends;
  final VoidCallback? onTap;

  const _Option({
    required this.label,
    required this.answered,
    required this.mine,
    required this.percent,
    required this.loading,
    required this.friends,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final color = mine ? Brand.blue : palette.title;

    return Semantics(
      button: !answered,
      selected: mine,
      label: answered ? '$label, $percent por ciento' : label,
      excludeSemantics: true,
      child: Material(
        color: palette.fieldFill,
        borderRadius: BorderRadius.circular(Brand.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              // La barra del porcentaje, detrás del texto.
              if (answered)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: percent / 100),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder:
                          (_, value, __) => FractionallySizedBox(
                            widthFactor: value,
                            child: Container(
                              color: (mine ? Brand.blue : palette.muted)
                                  .withValues(alpha: mine ? 0.18 : 0.12),
                            ),
                          ),
                    ),
                  ),
                ),
              Container(
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Brand.radiusMd),
                  border: Border.all(
                    color: mine ? Brand.blue : palette.cardBorder,
                    width: mine ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontFamily: Brand.displayFont,
                          fontSize: 15,
                          fontWeight: mine ? FontWeight.w700 : FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                    if (loading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    if (answered) ...[
                      for (final friend in friends.take(3))
                        Padding(
                          padding: const EdgeInsets.only(left: 2),
                          child: Tooltip(
                            message: friend.name,
                            child: UserAvatar(
                              name: friend.name,
                              photo: friend.photo,
                              radius: 10,
                            ),
                          ),
                        ),
                      const SizedBox(width: 8),
                      Text(
                        '$percent%',
                        style: TextStyle(
                          fontFamily: Brand.displayFont,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
