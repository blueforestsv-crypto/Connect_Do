import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/models/application_model.dart';
import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/academic_options.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';

/// "Vas 67% con esta oferta", con lo que ya tienes y lo que te falta.
class OfferMatch extends StatelessWidget {
  final SkillMatch match;

  /// "esta oferta" o "este reto".
  final String what;

  const OfferMatch({super.key, required this.match, this.what = 'esta oferta'});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final complete = match.missing.isEmpty;
    final color =
        complete
            ? Brand.success
            : match.percent >= 50
            ? Brand.blue
            : Brand.warning;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: palette.isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(Brand.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: match.percent / 100,
                    strokeWidth: 4,
                    strokeCap: StrokeCap.round,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.18),
                  ),
                ),
                MediaQuery.withNoTextScaling(
                  child: Text(
                    '${match.percent}%',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: palette.title,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  complete
                      ? 'Cumples todo lo que piden'
                      : match.matched.isEmpty
                      ? 'Aún no coincides con $what'
                      : 'Vas ${match.percent}% con $what',
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.title,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (match.matched.isNotEmpty)
                      'Tienes: ${match.matched.join(', ')}',
                    if (!complete) 'Te falta: ${match.missing.join(', ')}',
                    if (match.matched.isEmpty)
                      'Si ya sabes algo de esto, agrégalo a tu perfil.',
                  ].join('\n'),
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 12.5,
                    height: 1.4,
                    color: palette.body,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Plazo de respuesta de una postulación. Nada si la oferta no prometía uno.
class ResponseDeadline extends StatelessWidget {
  final ApplicationModel application;

  /// Lo mira la empresa (cambia el texto).
  final bool forCompany;

  const ResponseDeadline({
    super.key,
    required this.application,
    this.forCompany = false,
  });

  static const _months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  @override
  Widget build(BuildContext context) {
    final deadline = application.respondBy;
    if (deadline == null) return const SizedBox.shrink();

    final day = '${deadline.day} ${_months[deadline.month - 1]}';
    final (String label, Color color, IconData icon) =
        application.respondedAt != null
            ? (
              forCompany ? 'Respondida' : 'Ya te respondieron',
              Brand.success,
              PhosphorIconsBold.check,
            )
            : deadline.isBefore(DateTime.now())
            ? (
              forCompany ? 'Plazo vencido' : 'No respondió a tiempo',
              Brand.danger,
              PhosphorIconsBold.clock,
            )
            : (
              forCompany
                  ? 'Responde antes del $day'
                  : 'Te responden antes del $day',
              Brand.blue,
              PhosphorIconsBold.clock,
            );

    return StatusPill(label: label, color: color, icon: icon);
  }
}

/// Habilidades y plazo de respuesta al publicar o editar una oferta.
class OfferFields extends StatefulWidget {
  static const maxSkills = 6;

  final List<String> skills;
  final int? responseDays;
  final bool enabled;
  final ValueChanged<List<String>> onSkills;

  /// null: no se pregunta (los retos tienen su propio plazo).
  final ValueChanged<int?>? onResponseDays;

  const OfferFields({
    super.key,
    required this.skills,
    this.responseDays,
    required this.onSkills,
    this.onResponseDays,
    this.enabled = true,
  });

  @override
  State<OfferFields> createState() => OfferFieldsState();
}

class OfferFieldsState extends State<OfferFields>
    with AutomaticKeepAliveClientMixin {
  // Al desplazar la pantalla no se pierde lo escrito.
  @override
  bool get wantKeepAlive => true;

  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      // Una coma agrega la habilidad, como si se tocara "listo".
      if (_controller.text.contains(',')) {
        _add(_controller.text);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _has(String skill) =>
      widget.skills.any((s) => s.toLowerCase() == skill.toLowerCase());

  /// Lo elegido más lo escrito en [text] (separado por comas).
  List<String> _merged(String text) {
    final result = [...widget.skills];
    for (final part in text.split(',')) {
      final skill = part.trim();
      if (skill.isEmpty || result.length >= OfferFields.maxSkills) continue;
      if (result.any((s) => s.toLowerCase() == skill.toLowerCase())) continue;
      result.add(skill.length > 50 ? skill.substring(0, 50) : skill);
    }
    return result;
  }

  /// Incluye lo que quedó escrito sin agregar.
  List<String> withPending() => _merged(_controller.text);

  void _add(String text) {
    widget.onSkills(_merged(text));
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = AuthPalette.of(context);
    final query = _controller.text.trim().toLowerCase();
    final suggestions =
        query.isEmpty
            ? const <String>[]
            : AcademicOptions.suggestedSkills
                .where((s) => s.toLowerCase().contains(query) && !_has(s))
                .take(5)
                .toList();

    Widget hint(String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: Brand.displayFont,
          fontSize: 12.5,
          height: 1.35,
          color: palette.muted,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.skills.length < OfferFields.maxSkills)
          AuthTextField(
            controller: _controller,
            label: 'Habilidades que buscas (opcional)',
            hint: 'Ej. Excel, Flutter, Inglés',
            icon: PhosphorIconsRegular.lightning,
            textInputAction: TextInputAction.done,
            enabled: widget.enabled,
            onSubmitted: _add,
          )
        else
          const AuthFieldLabel('Habilidades que buscas'),
        if (suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final skill in suggestions)
                  ActionChip(
                    avatar: const Icon(PhosphorIconsRegular.plus, size: 14),
                    label: Text(skill),
                    onPressed: widget.enabled ? () => _add(skill) : null,
                  ),
              ],
            ),
          ),
        if (widget.skills.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final skill in widget.skills)
                  InputChip(
                    label: Text(skill),
                    onDeleted:
                        widget.enabled
                            ? () => widget.onSkills([
                              ...widget.skills.where((s) => s != skill),
                            ])
                            : null,
                  ),
              ],
            ),
          ),
        hint('Cada estudiante verá qué tanto coincide.'),
        if (widget.onResponseDays != null) ...[
          const SizedBox(height: 16),
          const AuthFieldLabel('¿En cuánto respondes? (opcional)'),
          Wrap(
            spacing: 8,
            children: [
              for (final days in const [3, 7, 14])
                ChoiceChip(
                  label: Text('$days días'),
                  selected: widget.responseDays == days,
                  onSelected:
                      widget.enabled
                          ? (on) => widget.onResponseDays!(on ? days : null)
                          : null,
                ),
            ],
          ),
          hint(
            'Se muestra en la oferta. Responder es contactar, entrevistar, '
            'seleccionar o descartar a cada postulante.',
          ),
        ],
      ],
    );
  }
}
