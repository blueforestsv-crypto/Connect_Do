import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/services/daily_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';

/// Universidades con más actividad esta semana (se reinicia cada lunes).
class RankingScreen extends StatefulWidget {
  const RankingScreen({super.key});

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  UniversityRanking? _ranking;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ranking = await DailyService.ranking();
      if (mounted) setState(() => (_ranking = ranking, _error = null));
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  static const _medals = ['🥇', '🥈', '🥉'];

  static const _how = {
    'challenge': 'Entregar un reto',
    'application': 'Postularse',
    'publication': 'Publicar',
    'comment': 'Comentar',
    'daily': 'Responder La del día',
  };

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final ranking = _ranking;
    final text = TextStyle(
      fontFamily: Brand.displayFont,
      fontSize: 14,
      color: palette.body,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: brandAppBar(context, 'Ranking de universidades'),
      body:
          ranking == null
              ? _error != null
                  ? EmptyState(
                    icon: PhosphorIconsRegular.cloudSlash,
                    title: 'No se pudo cargar',
                    subtitle: _error!,
                  )
                  : const Center(
                    child: CircularProgressIndicator(color: Brand.blue),
                  )
              : RefreshIndicator(
                color: Brand.blue,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    Text(
                      'Esta semana · se reinicia cada lunes',
                      style: text.copyWith(color: palette.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    if (ranking.mine case final mine?)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: Brand.gradient,
                          borderRadius: BorderRadius.circular(Brand.radiusLg),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mine.university,
                              style: const TextStyle(
                                fontFamily: Brand.displayFont,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              mine.points == 0
                                  ? 'Todavía sin puntos esta semana'
                                  : 'Va en el puesto #${mine.rank} con '
                                      '${mine.points} puntos',
                              style: const TextStyle(
                                fontFamily: Brand.displayFont,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ranking.myPoints == 0
                                  ? 'Suma puntos para tu universidad: responde La '
                                      'del día o postúlate a una oferta.'
                                  : 'Tú aportaste ${ranking.myPoints} '
                                      '${ranking.myPoints == 1 ? 'punto' : 'puntos'}.',
                              style: TextStyle(
                                fontFamily: Brand.displayFont,
                                fontSize: 13.5,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (ranking.entries.isEmpty)
                      const SizedBox(
                        height: 220,
                        child: EmptyState(
                          icon: PhosphorIconsRegular.trophy,
                          title: 'Nadie suma puntos todavía',
                          subtitle: '¡Sé el primero de tu universidad!',
                        ),
                      ),
                    for (final entry in ranking.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: BrandCard(
                          child: Row(
                            children: [
                              SizedBox(
                                width: 36,
                                child: Text(
                                  entry.rank <= 3
                                      ? _medals[entry.rank - 1]
                                      : '#${entry.rank}',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: Brand.displayFont,
                                    fontSize: entry.rank <= 3 ? 22 : 15,
                                    fontWeight: FontWeight.w700,
                                    color: palette.muted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.university,
                                      style: TextStyle(
                                        fontFamily: Brand.displayFont,
                                        fontSize: 15,
                                        fontWeight:
                                            entry.university ==
                                                    ranking.mine?.university
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                        color: palette.title,
                                      ),
                                    ),
                                    Text(
                                      '${entry.students} '
                                      '${entry.students == 1 ? 'estudiante activo' : 'estudiantes activos'}',
                                      style: text.copyWith(
                                        fontSize: 12.5,
                                        color: palette.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${entry.points} pts',
                                style: const TextStyle(
                                  fontFamily: Brand.displayFont,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Brand.blue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      'Cómo se suman puntos',
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.title,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final entry in _how.entries)
                      if (ranking.points[entry.key] case final value?)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(child: Text(entry.value, style: text)),
                              Text(
                                '+$value',
                                style: text.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
    );
  }
}
