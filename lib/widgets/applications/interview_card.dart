import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connect_do/models/application_model.dart';
import 'package:connect_do/models/interview_model.dart';
import 'package:connect_do/services/application_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';

const _purple = Color(0xFF8B5CF6);

/// La entrevista dentro de una postulación. El estudiante elige su horario;
/// la empresa ([forCompany]) solo ve en qué va.
class InterviewCard extends StatefulWidget {
  final ApplicationModel application;
  final bool forCompany;

  /// La postulación ya actualizada por el servidor.
  final ValueChanged<ApplicationModel>? onChanged;

  const InterviewCard({
    super.key,
    required this.application,
    this.forCompany = false,
    this.onChanged,
  });

  @override
  State<InterviewCard> createState() => _InterviewCardState();
}

class _InterviewCardState extends State<InterviewCard> {
  bool _busy = false;

  ApplicationModel get _app => widget.application;

  Future<void> _answer({DateTime? slot, String? reply}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await ApplicationService.answerInterview(
        _app.id,
        slot: slot,
        reply: reply,
      );
      widget.onChanged?.call(updated);
      if (!mounted) return;
      showAuthMessage(
        context,
        slot == null
            ? 'Le avisamos a la empresa'
            : '¡Entrevista confirmada! Le avisamos a la empresa',
        type: AuthMessageType.success,
      );
    } catch (error) {
      if (mounted) {
        showAuthMessage(
          context,
          error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(DateTime slot) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('¿Confirmar entrevista?'),
            content: Text(InterviewModel.format(slot)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Confirmar'),
              ),
            ],
          ),
    );
    if (confirmed == true) await _answer(slot: slot);
  }

  Future<void> _decline() async {
    final reply = await showDialog<String>(
      context: context,
      builder: (_) => const _DeclineDialog(),
    );
    if (reply != null) await _answer(reply: reply);
  }

  Future<void> _launch(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) showAuthMessage(context, 'No se pudo abrir.');
  }

  @override
  Widget build(BuildContext context) {
    final interview = _app.interview;
    if (interview == null) return const SizedBox.shrink();
    final palette = AuthPalette.of(context);
    final forCompany = widget.forCompany;
    final confirmed = interview.isConfirmed;
    final color = confirmed ? Brand.success : _purple;

    final title = switch (interview.status) {
      'confirmed' => InterviewModel.format(
        interview.startsAt ?? DateTime.now(),
      ),
      'proposed' =>
        forCompany ? 'Esperando que elija horario' : 'Elige tu horario',
      'declined' =>
        forCompany
            ? 'No puede en esos horarios'
            : 'Avisaste que no puedes. Espera nuevos horarios',
      _ => 'Entrevista cancelada',
    };
    final active = confirmed || interview.isProposed;
    final small = TextStyle(
      fontFamily: Brand.displayFont,
      fontSize: 13,
      height: 1.4,
      color: palette.muted,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIconsFill.calendarCheck, size: 19, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: palette.title,
                  ),
                ),
              ),
            ],
          ),
          if (active) ...[
            const SizedBox(height: 6),
            Text(
              '${interview.modeLabel} · ${interview.durationMinutes} min',
              style: small,
            ),
            if (interview.place != null && interview.link == null)
              Text(interview.place!, style: small),
            if (interview.note != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(interview.note!, style: small),
              ),
          ],
          if (interview.isProposed && !forCompany) ...[
            const SizedBox(height: 10),
            for (final slot in interview.slots)
              if (slot.isAfter(DateTime.now()))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlineActionButton(
                    text: InterviewModel.format(slot),
                    icon: PhosphorIconsRegular.clock,
                    onPressed: _busy ? null : () => _choose(slot),
                  ),
                ),
          ],
          if (confirmed && !forCompany && !interview.isOver) ...[
            const SizedBox(height: 10),
            if (interview.link != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlineActionButton(
                  text: 'Entrar a la videollamada',
                  icon: PhosphorIconsRegular.videoCamera,
                  onPressed: () => _launch(interview.link!),
                ),
              ),
            OutlineActionButton(
              text: 'Agregar a mi calendario',
              icon: PhosphorIconsRegular.calendarPlus,
              onPressed:
                  () => _launch(
                    interview.calendarUri('Entrevista con ${_app.companyName}'),
                  ),
            ),
          ],
          if (active && !forCompany && !interview.isOver)
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: _busy ? null : _decline,
                style: TextButton.styleFrom(foregroundColor: palette.muted),
                child: Text(
                  confirmed ? 'No podré asistir' : 'Ninguno me queda',
                  style: const TextStyle(
                    fontFamily: Brand.displayFont,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Devuelve el mensaje para la empresa (puede ir vacío) o null si se arrepiente.
class _DeclineDialog extends StatefulWidget {
  const _DeclineDialog();

  @override
  State<_DeclineDialog> createState() => _DeclineDialogState();
}

class _DeclineDialogState extends State<_DeclineDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Avisar que no puedo'),
      content: TextField(
        controller: _controller,
        maxLength: 500,
        minLines: 1,
        maxLines: 4,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: '¿Qué días te quedan mejor? (opcional)',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Avisar'),
        ),
      ],
    );
  }
}
