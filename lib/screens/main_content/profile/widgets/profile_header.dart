import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/widgets/social/highlights_row.dart';
import 'package:connect_do/services/song_service.dart';
import 'package:connect_do/widgets/songs/profile_song.dart';
import 'package:connect_do/screens/people/follow_list_screen.dart';
import 'package:connect_do/screens/people/profile_views_screen.dart';
import 'package:connect_do/screens/jobs/jobs_screen.dart';
import 'package:connect_do/helpers/profile_completion.dart';
import 'package:connect_do/services/profile_service.dart';
import 'package:connect_do/services/user_service.dart';
import 'package:connect_do/screens/applications/my_applications_screen.dart';
import 'package:connect_do/screens/applications/received_applications_screen.dart';
import 'package:connect_do/screens/main_content/publication/newpublication_screen.dart';
import 'package:connect_do/utils/connect_it.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/academic_options.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';

/// Tarjeta superior del perfil: foto, nombre, estudios y avance del perfil.
class ProfileHeader extends StatefulWidget {
  /// Cambia cada vez que el perfil se edita, para volver a leer los datos.
  final int refreshKey;
  final VoidCallback onEditProfile;
  final VoidCallback onOpenSettings;

  const ProfileHeader({
    super.key,
    required this.refreshKey,
    required this.onEditProfile,
    required this.onOpenSettings,
  });

  @override
  State<ProfileHeader> createState() => _ProfileHeaderState();
}

class _ProfileHeaderState extends State<ProfileHeader> {
  final ImagePicker _picker = ImagePicker();

  Map<String, dynamic> _user = {};
  bool _isUploadingPhoto = false;
  int? _followers;
  DailySong? _song;
  int? _following;

  /// Cuántos de los que sigo son empresas (null: el servidor no lo dice).
  int? _followingCompanies;

  /// "Tecnología · 11-50 personas · San Salvador" (cuentas de empresa).
  String _companyLine = '';

  bool get _isCompany => _user['account_type'] == 'company';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProfileHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) _load();
  }

  Future<void> _load() async {
    final user = await UserService.getUser();
    if (mounted) setState(() => _user = user);
    final id = user['id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      final me = await ProfileService.getPublicProfile(id);
      if (!mounted) return;
      setState(() {
        _followers = (me['followers_count'] as num?)?.toInt();
        _song = DailySong.fromJson(me['song']);
        _following = (me['following_count'] as num?)?.toInt();
        _followingCompanies =
            (me['following_companies_count'] as num?)?.toInt();
        final size = me['company_size']?.toString() ?? '';
        _companyLine = [
          me['company_sector']?.toString() ?? '',
          if (size.isNotEmpty) '$size personas',
          me['company_location']?.toString() ?? '',
        ].where((part) => part.isNotEmpty).join(' · ');
      });
    } catch (_) {}
  }

  void _openFollows({required bool followers, bool companies = false}) {
    final id = _str('id');
    if (id.isEmpty) return;
    _push(
      FollowListScreen(userId: id, followers: followers, companies: companies),
    );
  }

  String _str(String key) => _user[key]?.toString().trim() ?? '';

  String get _name {
    final name =
        '${_str('firstName').isNotEmpty ? _str('firstName') : _str('first_name')} '
                '${_str('lastName').isNotEmpty ? _str('lastName') : _str('last_name')}'
            .trim();
    if (name.isNotEmpty) return name;
    final email = _str('email');
    return email.isEmpty ? 'Usuario' : email.split('@').first;
  }

  String get _photo {
    final base64Photo = _str('profile_image_base64');
    return base64Photo.isNotEmpty ? base64Photo : _str('google_photo_url');
  }

  /// "Ingenierías · UTEC" o lo que haya disponible.
  String? get _studies {
    final university = AcademicOptions.normalizeUniversity(_str('university'));
    final parts = [
      if (_str('career').isNotEmpty) _str('career'),
      if (university != null) university,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  // ===============================
  // CAMBIAR FOTO
  // ===============================
  Future<void> _changePhoto() async {
    if (_isUploadingPhoto) return;

    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 900,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();

      // Se muestra y se guarda en el teléfono de inmediato.
      final updated = Map<String, dynamic>.from(_user)
        ..['profile_image_base64'] = base64Encode(bytes);
      await UserService.saveUser(updated);
      if (!mounted) return;
      setState(() {
        _user = updated;
        _isUploadingPhoto = true;
      });

      // En el servidor queda el enlace de Cloudinary (más liviano).
      final stored = await ProfileService.uploadProfilePhoto(
        bytes,
        picked.name,
      );
      final synced = Map<String, dynamic>.from(_user)
        ..['profile_image_base64'] = stored;
      await UserService.saveUser(synced);
      if (!mounted) return;
      setState(() => _user = synced);
      showAuthMessage(
        context,
        'Foto de perfil actualizada',
        type: AuthMessageType.success,
      );
    } catch (_) {
      if (!mounted) return;
      showAuthMessage(
        context,
        'La foto se guardó en tu teléfono, pero no se pudo subir. '
        'Inténtalo más tarde.',
        type: AuthMessageType.info,
      );
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  // ===============================
  // UI
  // ===============================
  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final companies = _followingCompanies;
    final percent = ProfileCompletion.percent(_user);
    final studies =
        _isCompany ? (_companyLine.isEmpty ? null : _companyLine) : _studies;
    final email = _str('email');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Perfil',
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: palette.title,
                ),
              ),
              const Spacer(),
              _CircleIconButton(
                icon: PhosphorIconsRegular.gearSix,
                tooltip: 'Configuración',
                onTap: widget.onOpenSettings,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(Brand.radiusLg),
              border: Border.all(color: palette.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _buildAvatar(palette),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: Brand.displayFont,
                              fontSize: 20,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: palette.title,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                _isCompany
                                    ? PhosphorIconsRegular.buildings
                                    : PhosphorIconsRegular.student,
                                size: 15,
                                color:
                                    studies == null
                                        ? palette.muted
                                        : Brand.blue,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  studies ??
                                      (_isCompany
                                          ? 'Página de empresa'
                                          : 'Agrega tu carrera'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: Brand.displayFont,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        studies == null
                                            ? palette.muted
                                            : palette.label,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: Brand.displayFont,
                                fontSize: 12.5,
                                color: palette.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (percent < 100) ...[
                  const SizedBox(height: 16),
                  _CompletionBar(
                    percent: percent,
                    isCompany: _isCompany,
                    onTap: widget.onEditProfile,
                  ),
                ],
                if (_followers != null) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 18,
                    runSpacing: 6,
                    children: [
                      _Count(
                        value: _followers!,
                        label: _followers == 1 ? 'seguidor' : 'seguidores',
                        onTap: () => _openFollows(followers: true),
                      ),
                      // Solo personas: las empresas tienen su columna.
                      _Count(
                        value: (_following ?? 0) - (companies ?? 0),
                        label: 'siguiendo',
                        onTap: () => _openFollows(followers: false),
                      ),
                      if (companies != null)
                        _Count(
                          value: companies,
                          label: companies == 1 ? 'empresa' : 'empresas',
                          onTap:
                              () => _openFollows(
                                followers: false,
                                companies: true,
                              ),
                        ),
                    ],
                  ),
                ],
                if (_song case final song?) ...[
                  const SizedBox(height: 14),
                  ProfileSong(song: song, onClosed: _load),
                ],
                if (_str('id').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: HighlightsRow(
                      key: ValueKey('highlights-${widget.refreshKey}'),
                      userId: _str('id'),
                      userName: _name,
                      userPhoto: _photo,
                      isMe: true,
                    ),
                  ),
                const SizedBox(height: 16),
                OutlineActionButton(
                  text: _isCompany ? 'Editar página' : 'Editar perfil',
                  icon: PhosphorIconsRegular.pencilSimple,
                  onPressed: widget.onEditProfile,
                ),
                const SizedBox(height: 10),
                _linkRow(
                  _isCompany
                      ? _QuickLink(
                        icon: PhosphorIconsRegular.tray,
                        label: 'Candidatos',
                        onTap: () => _push(const ReceivedApplicationsScreen()),
                      )
                      : _QuickLink(
                        icon: PhosphorIconsRegular.paperPlaneTilt,
                        label: 'Mis postulaciones',
                        onTap: () => _push(const MyApplicationsScreen()),
                      ),
                  _isCompany
                      ? _QuickLink(
                        icon: PhosphorIconsRegular.megaphone,
                        label: 'Publicar oferta',
                        onTap:
                            () => _push(
                              Builder(
                                builder:
                                    (routeContext) => NewPublicationScreen(
                                      initialType: 'job',
                                      onBackToFeed:
                                          () => Navigator.pop(routeContext),
                                    ),
                              ),
                            ),
                      )
                      : _QuickLink(
                        icon: PhosphorIconsRegular.tray,
                        label: 'Recibidas',
                        onTap: () => _push(const ReceivedApplicationsScreen()),
                      ),
                ),
                const SizedBox(height: 10),
                _linkRow(
                  _QuickLink(
                    icon: PhosphorIconsRegular.eye,
                    label: 'Quién me vio',
                    onTap: () => _push(const ProfileViewsScreen()),
                  ),
                  _isCompany
                      ? _QuickLink(
                        icon: PhosphorIconsRegular.desktop,
                        label: 'Connect It',
                        onTap: () => openConnectIt(context),
                      )
                      : _QuickLink(
                        icon: PhosphorIconsRegular.briefcase,
                        label: 'Empleos',
                        onTap: () => _push(const JobsScreen()),
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _linkRow(Widget left, Widget right) => Row(
    children: [
      Expanded(child: left),
      const SizedBox(width: 10),
      Expanded(child: right),
    ],
  );

  void _push(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Widget _buildAvatar(AuthPalette palette) {
    return Semantics(
      button: true,
      label: 'Cambiar foto de perfil',
      child: GestureDetector(
        onTap: _changePhoto,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Brand.blue, Brand.green],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.card,
                ),
                child: UserAvatar(name: _name, photo: _photo, radius: 36),
              ),
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Brand.blue,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.card, width: 2),
                ),
                child:
                    _isUploadingPhoto
                        ? const Padding(
                          padding: EdgeInsets.all(6),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Icon(
                          PhosphorIconsRegular.camera,
                          size: 14,
                          color: Colors.white,
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletionBar extends StatelessWidget {
  final int percent;
  final bool isCompany;
  final VoidCallback onTap;

  const _CompletionBar({
    required this.percent,
    required this.isCompany,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Brand.radiusMd),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: Brand.blue.withValues(alpha: palette.isDark ? 0.14 : 0.06),
          borderRadius: BorderRadius.circular(Brand.radiusMd),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isCompany
                        ? 'Tu página está al $percent%'
                        : 'Tu perfil está al $percent%',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: palette.label,
                    ),
                  ),
                ),
                const Text(
                  'Completar',
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Brand.blue,
                  ),
                ),
                const Icon(
                  PhosphorIconsRegular.caretRight,
                  size: 14,
                  color: Brand.blue,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  Container(height: 6, color: palette.fieldBorder),
                  FractionallySizedBox(
                    widthFactor: percent / 100,
                    child: Container(
                      height: 6,
                      decoration: const BoxDecoration(gradient: Brand.gradient),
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

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: palette.card,
        shape: CircleBorder(side: BorderSide(color: palette.cardBorder)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, size: 21, color: palette.title),
          ),
        ),
      ),
    );
  }
}

class _QuickLink extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Material(
      color: Brand.blue.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(Brand.radiusMd),
      child: InkWell(
        borderRadius: BorderRadius.circular(Brand.radiusMd),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: Brand.blue),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.title,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  final int value;
  final String label;
  final VoidCallback onTap;

  const _Count({required this.value, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$value ',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: palette.title,
              ),
            ),
            TextSpan(text: label),
          ],
        ),
        style: TextStyle(
          fontFamily: Brand.displayFont,
          fontSize: 14,
          color: palette.muted,
        ),
      ),
    );
  }
}
