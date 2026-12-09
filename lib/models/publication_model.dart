class PublicationMediaItem {
  final String type;

  /// Enlace de Cloudinary (publicaciones nuevas).
  final String url;

  /// Imagen en base64 (publicaciones antiguas).
  final String base64;
  final int? width;
  final int? height;
  final double? duration;
  final String? fileName;
  final String? mimeType;
  final int? sizeBytes;

  PublicationMediaItem({
    required this.type,
    this.url = '',
    this.base64 = '',
    this.width,
    this.height,
    this.duration,
    this.fileName,
    this.mimeType,
    this.sizeBytes,
  });

  bool get isImage => type.toLowerCase() == 'image';

  bool get isVideo => type.toLowerCase() == 'video';

  bool get hasUrl => url.isNotEmpty;

  /// Alto / ancho, para reservar el espacio antes de que cargue.
  double? get aspectRatio =>
      (width != null && height != null && width! > 0 && height! > 0)
          ? width! / height!
          : null;

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      if (url.isNotEmpty) 'url': url,
      if (base64.isNotEmpty) 'base64': base64,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (duration != null) 'duration': duration,
      'file_name': fileName,
      'mime_type': mimeType,
      'size_bytes': sizeBytes,
    };
  }

  factory PublicationMediaItem.fromJson(Map<String, dynamic> json) {
    return PublicationMediaItem(
      type: json['type']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      base64: json['base64']?.toString() ?? '',
      width: _parseNullableInt(json['width']),
      height: _parseNullableInt(json['height']),
      duration: double.tryParse(json['duration']?.toString() ?? ''),
      fileName: json['file_name']?.toString() ?? json['fileName']?.toString(),
      mimeType: json['mime_type']?.toString() ?? json['mimeType']?.toString(),
      sizeBytes: _parseNullableInt(json['size_bytes'] ?? json['sizeBytes']),
    );
  }

  static int? _parseNullableInt(dynamic value) {
    if (value == null) return null;

    if (value is int) return value;

    return int.tryParse(value.toString());
  }
}

/// Qué tanto cumplo lo que pide una oferta.
class SkillMatch {
  final int percent;
  final List<String> matched;
  final List<String> missing;

  const SkillMatch({
    required this.percent,
    required this.matched,
    required this.missing,
  });

  static SkillMatch? fromJson(dynamic json) {
    if (json is! Map) return null;
    return SkillMatch(
      percent: ((json['percent'] as num?)?.toInt() ?? 0).clamp(0, 100),
      matched: PublicationModel._strings(json['matched']),
      missing: PublicationModel._strings(json['missing']),
    );
  }
}

enum ChallengeState { open, judging, finished }

/// Un anuncio: su id (para contar clics), el objetivo y el texto del botón.
class SponsoredInfo {
  final String id;
  final String objective;
  final String cta;

  const SponsoredInfo({
    required this.id,
    required this.objective,
    required this.cta,
  });

  static SponsoredInfo? fromJson(dynamic json) {
    if (json is! Map || json['id'] == null) return null;
    return SponsoredInfo(
      id: json['id'].toString(),
      objective: json['objective']?.toString() ?? 'reach',
      cta: json['cta']?.toString() ?? 'Ver más',
    );
  }
}

class PublicationModel {
  final String id;

  // Datos del autor
  final String userName;
  final String userPhoto;

  // Datos principales
  final String title;
  final String description;
  final String type;
  final String? location;
  final String? modality;
  final String visibility;

  // Imagen antigua / compatibilidad
  final String? imagePath;

  // Multimedia nueva
  final List<PublicationMediaItem> mediaItems;

  // Archivo / video / documento antiguo
  final String? filePath;
  final String? fileName;
  final String? fileType;

  final DateTime createdAt;
  final int likes;
  final int comments;

  // Interacciones calculadas por el backend para el usuario actual.
  final String authorId;
  final bool likedByMe;
  final bool savedByMe;
  final bool isMine;

  /// Personas mencionadas con @: [{id, name}].
  final List<Map<String, String>> mentions;

  /// El autor es una empresa (y si está verificada: insignia ✓).
  final bool authorIsCompany;
  final bool authorVerified;

  /// Oferta cerrada: ya no recibe postulaciones.
  final bool isClosed;

  /// Ofertas: habilidades que piden, días en que prometen responder y mi
  /// compatibilidad.
  final List<String> skills;
  final int? responseDays;
  final SkillMatch? match;

  /// Retos de empresas.
  final DateTime? deadlineAt;
  final String? prize;
  final int participantsCount;
  final bool participating;

  /// Compartida: id de la original, que va en [shared] (null si ya no se
  /// puede ver).
  final String? sharedId;
  final PublicationModel? shared;
  final int sharesCount;

  bool get isShare => sharedId != null;

  /// Si es un anuncio: sus datos (null en una publicación normal).
  final SponsoredInfo? ad;

  PublicationModel({
    required this.id,
    required this.userName,
    required this.userPhoto,
    required this.description,
    this.title = '',
    this.type = 'general',
    this.location,
    this.modality,
    this.visibility = 'contacts',
    this.imagePath,
    this.mediaItems = const [],
    this.filePath,
    this.fileName,
    this.fileType,
    required this.createdAt,
    this.likes = 0,
    this.comments = 0,
    this.authorId = '',
    this.likedByMe = false,
    this.savedByMe = false,
    this.isMine = false,
    this.authorIsCompany = false,
    this.authorVerified = false,
    this.isClosed = false,
    this.skills = const [],
    this.responseDays,
    this.match,
    this.deadlineAt,
    this.prize,
    this.participantsCount = 0,
    this.participating = false,
    this.mentions = const [],
    this.sharedId,
    this.shared,
    this.sharesCount = 0,
    this.ad,
  });

  PublicationModel copyWith({
    int? likes,
    int? comments,
    bool? likedByMe,
    bool? savedByMe,
    int? sharesCount,
  }) {
    return PublicationModel(
      id: id,
      userName: userName,
      userPhoto: userPhoto,
      description: description,
      title: title,
      type: type,
      location: location,
      modality: modality,
      visibility: visibility,
      imagePath: imagePath,
      mediaItems: mediaItems,
      filePath: filePath,
      fileName: fileName,
      fileType: fileType,
      createdAt: createdAt,
      likes: likes ?? this.likes,
      comments: comments ?? this.comments,
      authorId: authorId,
      likedByMe: likedByMe ?? this.likedByMe,
      savedByMe: savedByMe ?? this.savedByMe,
      isMine: isMine,
      authorIsCompany: authorIsCompany,
      authorVerified: authorVerified,
      isClosed: isClosed,
      skills: skills,
      responseDays: responseDays,
      match: match,
      deadlineAt: deadlineAt,
      prize: prize,
      participantsCount: participantsCount,
      participating: participating,
      mentions: mentions,
      sharedId: sharedId,
      shared: shared,
      sharesCount: sharesCount ?? this.sharesCount,
      ad: ad,
    );
  }

  String get displayTitle {
    if (title.trim().isNotEmpty) {
      return title.trim();
    }

    return description;
  }

  String get typeLabel {
    switch (type) {
      case 'internship':
        return 'Pasantía';
      case 'job':
        return 'Empleo';
      case 'social_service':
        return 'Servicio social';
      case 'freelance':
        return 'Freelance';
      case 'announcement':
        return 'Convocatoria';
      case 'challenge':
        return 'Reto';
      case 'general':
        return 'General';
      default:
        return 'Publicación';
    }
  }

  String get modalityLabel {
    switch (modality) {
      case 'remote':
        return 'Remoto';
      case 'onsite':
        return 'Presencial';
      case 'hybrid':
        return 'Híbrido';
      default:
        return modality ?? '';
    }
  }

  String get visibilityLabel {
    switch (visibility) {
      case 'public':
        return 'Pública';
      case 'contacts':
        return 'Contactos';
      case 'private':
        return 'Privada';
      default:
        return 'Contactos';
    }
  }

  bool get hasLocation {
    return location != null && location!.trim().isNotEmpty;
  }

  bool get hasModality {
    return modalityLabel.trim().isNotEmpty;
  }

  bool get hasUserPhoto {
    return userPhoto.trim().isNotEmpty;
  }

  bool get hasMedia {
    return mediaItems.isNotEmpty;
  }

  bool get hasLegacyMedia {
    if (imagePath != null && imagePath!.trim().isNotEmpty) {
      return true;
    }

    return filePath != null && filePath!.trim().isNotEmpty;
  }

  bool get hasAnyMedia {
    return hasMedia || hasLegacyMedia;
  }

  bool get isOpportunity {
    return type == 'job' ||
        type == 'internship' ||
        type == 'social_service' ||
        type == 'freelance';
  }

  bool get isChallenge => type == 'challenge';

  ChallengeState get challengeState {
    if (isClosed) return ChallengeState.finished;
    final ended = deadlineAt != null && deadlineAt!.isBefore(DateTime.now());
    return ended ? ChallengeState.judging : ChallengeState.open;
  }

  /// "Quedan 5 días", "En evaluación", "Terminado"
  String get challengeTimeLabel {
    switch (challengeState) {
      case ChallengeState.finished:
        return 'Terminado';
      case ChallengeState.judging:
        return 'En evaluación';
      case ChallengeState.open:
        if (deadlineAt == null) return 'Abierto';
        final left = deadlineAt!.difference(DateTime.now());
        if (left.inDays >= 1) {
          return left.inDays == 1
              ? 'Queda 1 día'
              : 'Quedan ${left.inDays} días';
        }
        if (left.inHours >= 2) return 'Quedan ${left.inHours} horas';
        return 'Termina pronto';
    }
  }

  /// Solo los empleos y pasantías se cierran y reabren.
  bool get canBeClosed => type == 'job' || type == 'internship';

  PublicationMediaItem? get firstMedia {
    if (mediaItems.isEmpty) {
      return null;
    }

    return mediaItems.first;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userName': userName,
      'userPhoto': userPhoto,
      'title': title,
      'description': description,
      'type': type,
      'location': location,
      'modality': modality,
      'visibility': visibility,
      'imagePath': imagePath,
      'media_items': mediaItems.map((item) => item.toJson()).toList(),
      'filePath': filePath,
      'fileName': fileName,
      'fileType': fileType,
      'createdAt': createdAt.toIso8601String(),
      'likes': likes,
      'comments': comments,
      'author_id': authorId,
      'liked_by_me': likedByMe,
      'saved_by_me': savedByMe,
      'is_mine': isMine,
      'is_closed': isClosed,
    };
  }

  factory PublicationModel.fromJson(Map<String, dynamic> json) {
    final author = json['author'];

    String resolvedUserName = json['userName']?.toString() ?? '';
    String resolvedUserPhoto = json['userPhoto']?.toString() ?? '';

    if (author is Map<String, dynamic>) {
      final firstName =
          author['first_name']?.toString() ??
          author['firstName']?.toString() ??
          '';

      final lastName =
          author['last_name']?.toString() ??
          author['lastName']?.toString() ??
          '';

      final email = author['email']?.toString() ?? '';

      resolvedUserName = '$firstName $lastName'.trim();

      if (resolvedUserName.isEmpty) {
        resolvedUserName = email;
      }

      resolvedUserPhoto =
          author['profile_image_base64']?.toString() ??
          author['profileImageBase64']?.toString() ??
          author['avatar_url']?.toString() ??
          author['avatarUrl']?.toString() ??
          resolvedUserPhoto;
    }

    if (resolvedUserName.isEmpty) {
      resolvedUserName = 'Usuario de Connect Do';
    }

    final List<PublicationMediaItem> parsedMediaItems = _parseMediaItems(
      json['media_items'] ?? json['mediaItems'],
    );

    return PublicationModel(
      id: json['id']?.toString() ?? '',
      userName: resolvedUserName,
      userPhoto: resolvedUserPhoto,
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      type: json['type']?.toString() ?? 'general',
      location: _parseNullableString(json['location']),
      modality: _parseNullableString(json['modality']),
      visibility: json['visibility']?.toString() ?? 'contacts',

      // Backend usa image_url, local usaba imagePath
      imagePath:
          _parseNullableString(json['image_url']) ??
          _parseNullableString(json['imagePath']),

      mediaItems: parsedMediaItems,

      filePath: _parseNullableString(json['filePath']),
      fileName: _parseNullableString(json['fileName']),
      fileType: _parseNullableString(json['fileType']),

      // Backend usa created_at, local usaba createdAt
      createdAt: _parseDateTime(json['created_at'] ?? json['createdAt']),

      likes: _parseInt(json['likes_count'] ?? json['likes']),
      comments: _parseInt(json['comments_count'] ?? json['comments']),
      authorId: json['author_id']?.toString() ?? '',
      likedByMe: json['liked_by_me'] == true,
      savedByMe: json['saved_by_me'] == true,
      isMine: json['is_mine'] == true,
      isClosed: json['is_closed'] == true,
      skills: _strings(json['skills']),
      responseDays: (json['response_days'] as num?)?.toInt(),
      match: SkillMatch.fromJson(json['match']),
      deadlineAt: DateTime.tryParse(json['deadline_at']?.toString() ?? ''),
      prize: _parseNullableString(json['prize']),
      participantsCount: _parseInt(json['participants_count']),
      participating: json['participating'] == true,
      sharedId: _parseNullableString(json['shared_id']),
      shared:
          json['shared'] is Map
              ? PublicationModel.fromJson(
                Map<String, dynamic>.from(json['shared'] as Map),
              )
              : null,
      sharesCount: _parseInt(json['shares_count']),
      ad: SponsoredInfo.fromJson(json['ad']),
      authorIsCompany:
          json['author'] is Map &&
          (json['author'] as Map)['account_type'] == 'company',
      authorVerified:
          json['author'] is Map &&
          (json['author'] as Map)['company_verified'] == true,
      mentions: [
        if (json['mentions'] is List)
          for (final m in json['mentions'] as List)
            if (m is Map)
              {
                'id': m['id']?.toString() ?? '',
                'name': m['name']?.toString() ?? '',
              },
      ],
    );
  }

  static List<PublicationMediaItem> _parseMediaItems(dynamic value) {
    if (value == null) {
      return [];
    }

    if (value is! List) {
      return [];
    }

    return value
        .whereType<Map>()
        .map((item) {
          return PublicationMediaItem.fromJson(Map<String, dynamic>.from(item));
        })
        .where((item) {
          // Vale si trae enlace (Cloudinary) o la imagen antigua en base64.
          return item.type.trim().isNotEmpty &&
              (item.hasUrl || item.base64.trim().isNotEmpty);
        })
        .toList();
  }

  static List<String> _strings(dynamic value) =>
      value is List ? [for (final item in value) item.toString()] : const [];

  static String? _parseNullableString(dynamic value) {
    if (value == null) return null;

    final text = value.toString();

    if (text.trim().isEmpty || text == 'null') {
      return null;
    }

    return text;
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value == null) return DateTime.now();

    try {
      return DateTime.parse(value.toString());
    } catch (_) {
      return DateTime.now();
    }
  }

  static int _parseInt(dynamic value) {
    if (value == null) return 0;

    if (value is int) return value;

    return int.tryParse(value.toString()) ?? 0;
  }
}
