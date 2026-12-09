import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/services/ads_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/app_sheet.dart';

/// "Promocionar" (como en Facebook): objetivo, público, presupuesto y
/// duración. El anuncio queda en revisión.
Future<void> showPromoteSheet(BuildContext context, PublicationModel post) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PromoteSheet(post: post),
    );

class PromoteSheet extends StatefulWidget {
  final PublicationModel post;

  const PromoteSheet({super.key, required this.post});

  @override
  State<PromoteSheet> createState() => _PromoteSheetState();
}

class _PromoteSheetState extends State<PromoteSheet> {
  static const _budgets = [100, 300, 500, 1000];
  static const _durations = [3, 7, 14];

  late String _objective = widget.post.isOpportunity ? 'applications' : 'reach';
  int _budget = 300;
  int _days = 7;
  final Set<String> _universities = {};
  final Set<String> _careers = {};

  AudienceEstimate? _estimate;
  List<String> _universityOptions = const [];
  List<String> _careerOptions = const [];
  Timer? _debounce;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _loadEstimate(first: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadEstimate({bool first = false}) async {
    try {
      final estimate = await AdsService.estimate(
        universities: _universities.toList(),
        careers: _careers.toList(),
      );
      if (!mounted) return;
      setState(() {
        _estimate = estimate;
        if (first) {
          _universityOptions = estimate.universities.take(12).toList();
          _careerOptions = estimate.careers.take(12).toList();
        }
      });
    } catch (_) {
      // El tamaño del público es una ayuda; sin él se puede promocionar.
    }
  }

  void _toggle(Set<String> values, String value) {
    setState(
      () => values.contains(value) ? values.remove(value) : values.add(value),
    );
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _loadEstimate);
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await AdsService.promote(
        post: widget.post,
        objective: _objective,
        dailyBudgetCents: _budget,
        days: _days,
        universities: _universities.toList(),
        careers: _careers.toList(),
      );
      if (!mounted) return;
      Navigator.pop(context);
      showAuthMessage(
        context,
        'Tu anuncio está en revisión. Te avisaremos cuando se publique.',
        type: AuthMessageType.success,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAuthMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final total = _budget * _days;
    final people = _estimate?.people;

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: Brand.displayFont,
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
          color: palette.title,
        ),
      ),
    );

    Widget chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: _sending ? null : (_) => onTap(),
      selectedColor: Brand.blue.withValues(alpha: 0.15),
      backgroundColor: palette.fieldFill,
      side: BorderSide(color: selected ? Brand.blue : palette.cardBorder),
      labelStyle: TextStyle(
        fontFamily: Brand.displayFont,
        fontWeight: FontWeight.w600,
        color: selected ? Brand.blue : palette.title,
      ),
      showCheckmark: false,
    );

    return Material(
      color: palette.card,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(Brand.radiusLg),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(PhosphorIconsFill.megaphone, color: Brand.blue),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Promocionar',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: palette.title,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.post.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 13.5,
                color: palette.muted,
              ),
            ),
            title('¿Qué quieres conseguir?'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in AdsService.objectives.entries)
                  if (entry.key != 'applications' || widget.post.isOpportunity)
                    chip(
                      entry.value,
                      _objective == entry.key,
                      () => setState(() => _objective = entry.key),
                    ),
              ],
            ),
            title('Público'),
            Text(
              people == null
                  ? 'Todos los estudiantes, si no eliges nada.'
                  : 'Tamaño estimado: $people '
                      '${people == 1 ? 'persona' : 'personas'}',
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 13,
                color: palette.muted,
              ),
            ),
            if (_universityOptions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final value in _universityOptions)
                    chip(
                      value,
                      _universities.contains(value),
                      () => _toggle(_universities, value),
                    ),
                ],
              ),
            ],
            if (_careerOptions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final value in _careerOptions)
                    chip(
                      value,
                      _careers.contains(value),
                      () => _toggle(_careers, value),
                    ),
                ],
              ),
            ],
            title('Presupuesto diario'),
            Wrap(
              spacing: 8,
              children: [
                for (final cents in _budgets)
                  chip(
                    AdsService.money(cents),
                    _budget == cents,
                    () => setState(() => _budget = cents),
                  ),
              ],
            ),
            title('Duración'),
            Wrap(
              spacing: 8,
              children: [
                for (final days in _durations)
                  chip(
                    '$days días',
                    _days == days,
                    () => setState(() => _days = days),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.fieldFill,
                borderRadius: BorderRadius.circular(Brand.radiusMd),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hasta ${AdsService.viewsFor(total)} vistas por '
                    '${AdsService.money(total)} en total',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: palette.title,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Gratis durante la fase de prueba. Antes de publicarse, '
                    'revisamos el anuncio.',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 12.5,
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GradientButton(
              text: 'Promocionar',
              isLoading: _sending,
              onPressed: _send,
            ),
          ],
        ),
      ),
    );
  }
}
