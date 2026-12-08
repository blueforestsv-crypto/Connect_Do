/// Entrevista de una postulación: la empresa propone y el estudiante elige.
class InterviewModel {
  /// proposed | confirmed | declined | cancelled
  final String status;

  /// Horarios propuestos, en la hora del teléfono.
  final List<DateTime> slots;
  final DateTime? startsAt;
  final int durationMinutes;

  /// video | in_person | phone
  final String mode;

  /// Enlace, dirección o teléfono.
  final String? place;
  final String? note;

  const InterviewModel({
    required this.status,
    required this.slots,
    required this.startsAt,
    required this.durationMinutes,
    required this.mode,
    this.place,
    this.note,
  });

  static InterviewModel? fromJson(dynamic json) {
    if (json is! Map) return null;
    DateTime? date(dynamic value) =>
        DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    String? text(dynamic value) {
      final clean = value?.toString().trim() ?? '';
      return clean.isEmpty ? null : clean;
    }

    return InterviewModel(
      status: json['status']?.toString() ?? '',
      slots: [
        for (final slot in (json['slots'] as List? ?? []))
          if (date(slot) case final value?) value,
      ],
      startsAt: date(json['starts_at']),
      durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 30,
      mode: json['mode']?.toString() ?? '',
      place: text(json['place']),
      note: text(json['note']),
    );
  }

  bool get isProposed => status == 'proposed';
  bool get isConfirmed => status == 'confirmed' && startsAt != null;

  bool get isOver =>
      startsAt != null &&
      startsAt!
          .add(Duration(minutes: durationMinutes))
          .isBefore(DateTime.now());

  String get modeLabel => switch (mode) {
    'video' => 'Videollamada',
    'in_person' => 'Presencial',
    'phone' => 'Llamada telefónica',
    _ => 'Entrevista',
  };

  /// El enlace de la videollamada, si es uno válido.
  Uri? get link {
    final uri = Uri.tryParse(place ?? '');
    return mode == 'video' &&
            uri != null &&
            {'http', 'https'}.contains(uri.scheme) &&
            uri.host.isNotEmpty
        ? uri
        : null;
  }

  /// Para agregarla a Google Calendar.
  Uri calendarUri(String title) {
    String stamp(DateTime d) =>
        '${d.toUtc().toIso8601String().split('.').first.replaceAll(RegExp('[-:]'), '')}Z';
    final start = startsAt!;
    final end = start.add(Duration(minutes: durationMinutes));
    return Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': title,
      'dates': '${stamp(start)}/${stamp(end)}',
      if (place != null) 'location': place!,
    });
  }

  static const _days = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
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

  /// "mar 9 dic, 3:00 p. m."
  static String format(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}, '
        '$hour:$minute ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
  }
}
