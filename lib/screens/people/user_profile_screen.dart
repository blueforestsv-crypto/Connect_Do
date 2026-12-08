import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connect_do/widgets/social/highlights_row.dart';
import 'package:connect_do/services/social_service.dart';
import 'package:connect_do/services/song_service.dart';
import 'package:connect_do/widgets/songs/profile_song.dart';
import 'package:connect_do/screens/people/follow_list_screen.dart';
import 'package:connect_do/widgets/profile/badges_list.dart';
import 'package:connect_do/widgets/profile/profile_entries_section.dart';
import 'package:connect_do/widgets/common/verified_badge.dart';
import 'package:connect_do/services/professional_service.dart';
import 'package:connect_do/widgets/safety/report_sheet.dart';
import 'package:connect_do/screens/main_content/chats/individual_chat_screen.dart';
import 'package:connect_do/screens/people/user_posts_screen.dart';
import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/main_content/home/publication_detail_screen.dart';
import 'package:connect_do/services/contact_service.dart';
import 'package:connect_do/services/publication_api_service.dart';
import 'package:connect_do/widgets/feed/opportunity_card.dart';
import 'package:connect_do/services/profile_service.dart';
import 'package:connect_do/services/user_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/responsive_helper.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';

/// Perfil de cualquier persona (también el propio, "como lo ven los demás").
class UserProfileScreen extends StatefulWidget {
  final String userId;

  const UserProfileScreen({super.key, required this.userId});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  Map<String, dynamic>? _profile;
  String? _error;
  bool _busy = false;

  /// Empleos abiertos de la página de una empresa.
  List<PublicationModel> _jobs = [];

  /// Quien mira es una empresa (tampoco conecta con nadie).
  bool _iAmCompany = false;

  @override
  void initState() {
    super.initState();
    _load();
    UserService.getUser().then((user) {
      if (mounted && user['account_type'] == 'company') {
        setState(() => _iAmCompany = true);
      }
    });
  }

  /// Con empresas no hay conexiones: son páginas que se siguen.
  bool get _followOnly => _iAmCompany || _profile?['account_type'] == 'company';

  bool get _canMessage =>
      _status == 'accepted' || _profile?['accepts_messages'] == true;

  Future<void> _load() async {
    try {
      final profile = await ProfileService.getPublicProfile(widget.userId);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _error = null;
      });
      if (profile['account_type'] == 'company') _loadJobs();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _loadJobs() async {
    try {
      final jobs = await PublicationApiService().getPublications(
        authorId: widget.userId,
        opportunities: true,
      );
      if (mounted) {
        setState(() => _jobs = jobs.where((job) => !job.isClosed).toList());
      }
    } catch (_) {}
  }

  String _text(String key) {
    final value = _profile?[key]?.toString().trim() ?? '';
    return value == 'null' ? '' : value;
  }

  String get _name => '${_text('first_name')} ${_text('last_name')}'.trim();
  List<dynamic> get _badges => _profile?['badges'] as List? ?? const [];
  String get _status => _text('contact_status');

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
      if (mounted) {
        showAuthMessage(context, success, type: AuthMessageType.success);
      }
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

  Future<void> _toggleEndorse(SkillDetail skill) async {
    final endorse = !skill.endorsedByMe;
    setState(() {
      skill.endorsedByMe = endorse;
      skill.count += endorse ? 1 : -1;
    });
    try {
      final updated = await ProfessionalService.endorse(
        widget.userId,
        skill.name,
        endorse: endorse,
      );
      if (!mounted) return;
      setState(() {
        _profile!['skill_details'] = [
          for (final s in updated)
            {
              'name': s.name,
              'count': s.count,
              'endorsed_by_me': s.endorsedByMe,
            },
        ];
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        skill.endorsedByMe = !endorse;
        skill.count += endorse ? -1 : 1;
      });
      showAuthMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  void _openFollowList({required bool followers, bool companies = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => FollowListScreen(
              userId: widget.userId,
              followers: followers,
              companies: companies,
            ),
      ),
    );
  }

  Future<void> _toggleFollow() async {
    final follow = _profile!['is_following'] != true;
    final count = (_profile!['followers_count'] as num?)?.toInt() ?? 0;
    setState(() {
      _profile!['is_following'] = follow;
      _profile!['followers_count'] = count + (follow ? 1 : -1);
    });
    try {
      await SocialService.setFollowing(widget.userId, follow: follow);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _profile!['is_following'] = !follow;
        _profile!['followers_count'] = count;
      });
      showAuthMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  void _connect() => _run(
    () => ContactService.sendContactRequest(receiverId: widget.userId),
    'Solicitud enviada',
  );

  void _accept() => _run(
    () => ContactService.acceptRequest(_text('contact_request_id')),
    '¡Ahora son contactos!',
  );

  Future<void> _openCv() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ProfileService.openCv(widget.userId);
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

  void _message() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => IndividualChatScreen(
              chatId: widget.userId,
              chatName: _name,
              chatAvatar: _text('profile_image_base64'),
            ),
      ),
    );
  }

  Future<void> _openLink(String value) async {
    final uri = Uri.tryParse(
      value.startsWith('http') ? value : 'https://$value',
    );
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) showAuthMessage(context, 'No se pudo abrir el enlace.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: brandAppBar(
        context,
        _profile == null ? 'Perfil' : _name,
        actions: [
          if (_profile != null && _profile!['is_me'] != true)
            PopupMenuButton<String>(
              tooltip: 'Más opciones',
              icon: Icon(
                PhosphorIconsRegular.dotsThreeVertical,
                color: palette.title,
              ),
              onSelected: (value) async {
                if (value == 'report') {
                  showReportSheet(
                    context,
                    targetType: 'user',
                    targetId: widget.userId,
                  );
                } else if (value == 'block') {
                  final blocked = await confirmBlock(
                    context,
                    userId: widget.userId,
                    name: _name,
                  );
                  if (blocked && context.mounted) Navigator.pop(context);
                }
              },
              itemBuilder:
                  (_) => const [
                    PopupMenuItem(value: 'report', child: Text('Reportar')),
                    PopupMenuItem(
                      value: 'block',
                      child: Text(
                        'Bloquear',
                        style: TextStyle(color: Brand.danger),
                      ),
                    ),
                  ],
            ),
        ],
      ),
      body:
          _profile == null
              ? (_error == null
                  ? const Center(
                    child: CircularProgressIndicator(
                      color: Brand.blue,
                      strokeWidth: 2.5,
                    ),
                  )
                  : RefreshIndicator(
                    onRefresh: _load,
                    child: EmptyState(
                      icon: PhosphorIconsRegular.userCircleDashed,
                      title: 'No se pudo abrir',
                      subtitle: _error!,
                    ),
                  ))
              : RefreshIndicator(
                color: Brand.blue,
                onRefresh: _load,
                child: _buildBody(palette),
              ),
    );
  }

  Widget _buildBody(AuthPalette palette) {
    final isMe = _profile!['is_me'] == true;
    final limited = _profile!['limited'] == true;
    final hasCv = _profile!['has_cv'] == true;
    final skills =
        (_profile!['skills'] as List? ?? const [])
            .map((e) => e.toString())
            .toList();
    final skillDetails = [
      for (final item in (_profile!['skill_details'] as List? ?? const []))
        SkillDetail.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    final entries = [
      for (final item in (_profile!['entries'] as List? ?? const []))
        ProfileEntry.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    final isCompany = _profile!['account_type'] == 'company';
    final canEndorse = !isMe && _status == 'accepted';

    final academic = <(IconData, String)>[
      if (_text('university').isNotEmpty)
        (PhosphorIconsRegular.graduationCap, _text('university')),
      if (_text('career').isNotEmpty)
        (PhosphorIconsRegular.books, _text('career')),
      if (_text('academic_level').isNotEmpty)
        (PhosphorIconsRegular.student, _text('academic_level')),
      if (_text('academic_cycle').isNotEmpty)
        (
          PhosphorIconsRegular.calendarBlank,
          'Ciclo ${_text('academic_cycle')}',
        ),
    ];

    final contact = <(IconData, String)>[
      if (_text('email').isNotEmpty)
        (PhosphorIconsRegular.envelopeSimple, _text('email')),
      if (_text('phone').isNotEmpty)
        (PhosphorIconsRegular.phone, _text('phone')),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        ResponsiveHelper.bottomSafe(context) + 24,
      ),
      children: [
        BrandCard(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            children: [
              UserAvatar(
                name: _name,
                photo: _text('profile_image_base64'),
                radius: 44,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      _name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: palette.title,
                      ),
                    ),
                  ),
                  if (isCompany) ...[
                    const SizedBox(width: 6),
                    VerifiedBadge(
                      verified: _profile!['company_verified'] == true,
                      size: 20,
                    ),
                  ],
                ],
              ),
              if (_text('headline').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  _text('headline'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.label,
                  ),
                ),
              ],
              if (isCompany &&
                  (_text('company_sector').isNotEmpty ||
                      _text('company_size').isNotEmpty ||
                      _text('company_location').isNotEmpty)) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    if (_text('company_sector').isNotEmpty)
                      _text('company_sector'),
                    if (_text('company_size').isNotEmpty)
                      '${_text('company_size')} personas',
                    if (_text('company_location').isNotEmpty)
                      _text('company_location'),
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 13.5,
                    color: palette.muted,
                  ),
                ),
              ],
              if (isCompany && _profile!['response_rate'] != null) ...[
                const SizedBox(height: 10),
                StatusPill(
                  label:
                      'Responde a tiempo el ${_profile!['response_rate']}% '
                      'de las veces',
                  color:
                      (_profile!['response_rate'] as num) >= 70
                          ? Brand.success
                          : palette.muted,
                  icon: PhosphorIconsBold.clock,
                ),
              ],
              if (!isCompany && _text('career').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    _text('career'),
                    if (_text('university').isNotEmpty) _text('university'),
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 13.5,
                    color: palette.muted,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _FollowCounts(
                followers: (_profile!['followers_count'] as num?)?.toInt() ?? 0,
                following: (_profile!['following_count'] as num?)?.toInt() ?? 0,
                companies:
                    (_profile!['following_companies_count'] as num?)?.toInt(),
                followsMe: _profile!['follows_me'] == true && !isMe,
                onFollowers: () => _openFollowList(followers: true),
                onFollowing: () => _openFollowList(followers: false),
                onCompanies:
                    () => _openFollowList(followers: false, companies: true),
              ),
              const SizedBox(height: 14),
              if (isMe)
                Text(
                  'Así ven tu perfil las demás personas.',
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontSize: 13,
                    color: palette.muted,
                  ),
                )
              else if (_followOnly)
                _buildFollowActions()
              else
                Row(
                  children: [
                    Expanded(child: _buildActions()),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 52,
                      child:
                          _profile!['is_following'] == true
                              ? OutlinedButton(
                                onPressed: _busy ? null : _toggleFollow,
                                child: const Text('Siguiendo'),
                              )
                              : FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Brand.green,
                                ),
                                onPressed: _busy ? null : _toggleFollow,
                                child: const Text('Seguir'),
                              ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (DailySong.fromJson(_profile?['song']) case final song?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ProfileSong(song: song, onClosed: _load),
          ),
        if (!limited)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: HighlightsRow(
              userId: widget.userId,
              userName: _name,
              userPhoto: _text('profile_image_base64'),
              isMe: isMe,
            ),
          ),
        if (limited)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: BrandCard(
              child: Column(
                children: [
                  Icon(
                    PhosphorIconsRegular.lockKey,
                    size: 30,
                    color: palette.muted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Perfil privado',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: palette.title,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Cuando acepte tu solicitud podrás ver su información y '
                    'sus publicaciones.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 13.5,
                      height: 1.4,
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (!limited)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: BrandCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: _InfoRow(
                PhosphorIconsRegular.newspaper,
                isMe ? 'Ver mis publicaciones' : 'Ver sus publicaciones',
                onTap:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => UserPostsScreen(
                              userId: widget.userId,
                              userName: _name,
                            ),
                      ),
                    ),
              ),
            ),
          ),
        if (_text('bio').isNotEmpty)
          _Section(
            title: isCompany ? 'Sobre la empresa' : 'Sobre mí',
            child: Text(
              _text('bio'),
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 14.5,
                height: 1.5,
                color: palette.label,
              ),
            ),
          ),
        if (isCompany && _text('company_website').isNotEmpty)
          _Section(
            title: 'Sitio web',
            child: _InfoRow(
              PhosphorIconsRegular.globe,
              _text('company_website'),
              onTap: () => _openLink(_text('company_website')),
            ),
          ),
        if (isCompany)
          _Section(
            title: 'Empleos abiertos',
            child:
                _jobs.isEmpty
                    ? Text(
                      'No hay ofertas abiertas por ahora.',
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 14,
                        color: palette.muted,
                      ),
                    )
                    : Column(children: [for (final job in _jobs) _jobRow(job)]),
          ),
        if (_badges.isNotEmpty)
          _Section(title: 'Insignias', child: BadgesList(badges: _badges)),
        if (!isCompany && academic.isNotEmpty)
          _Section(
            title: 'Formación',
            child: Column(
              children: [for (final (i, t) in academic) _InfoRow(i, t)],
            ),
          ),
        if (!isCompany && entries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ProfileEntriesSection(entries: entries),
          ),
        if (!isCompany && skills.isNotEmpty)
          _Section(
            title: 'Habilidades',
            child: Column(
              children: [
                for (final skill
                    in skillDetails.isNotEmpty
                        ? skillDetails
                        : [
                          for (final s in skills)
                            SkillDetail(name: s, count: 0, endorsedByMe: false),
                        ])
                  _SkillRow(
                    skill: skill,
                    canEndorse: canEndorse,
                    onToggle: () => _toggleEndorse(skill),
                  ),
                if (canEndorse)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Como contacto, puedes validar sus habilidades.',
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (!isCompany && (hasCv || _text('portfolio_url').isNotEmpty))
          _Section(
            title: 'Trabajo',
            child: Column(
              children: [
                if (hasCv)
                  _InfoRow(
                    PhosphorIconsRegular.filePdf,
                    'Ver currículum',
                    onTap: _openCv,
                  ),
                if (_text('portfolio_url').isNotEmpty)
                  _InfoRow(
                    PhosphorIconsRegular.link,
                    _text('portfolio_url'),
                    onTap: () => _openLink(_text('portfolio_url')),
                  ),
              ],
            ),
          ),
        if (contact.isNotEmpty)
          _Section(
            title: 'Contacto',
            child: Column(
              children: [for (final (i, t) in contact) _InfoRow(i, t)],
            ),
          )
        else if (!isMe && !limited && !isCompany)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
            child: Row(
              children: [
                Icon(
                  PhosphorIconsRegular.lockSimple,
                  size: 15,
                  color: palette.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Su correo y teléfono se muestran solo a sus contactos.',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 12.5,
                      color: palette.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _jobRow(PublicationModel job) {
    final palette = AuthPalette.of(context);
    final (icon, color) = opportunityStyle(job.type);

    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: color),
        title: Text(
          job.displayTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: Brand.displayFont,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: palette.title,
          ),
        ),
        subtitle: Text(
          [
            job.typeLabel,
            if (job.hasModality) job.modalityLabel,
            if (job.hasLocation) job.location!,
          ].join(' · '),
          style: TextStyle(
            fontFamily: Brand.displayFont,
            fontSize: 13,
            color: palette.muted,
          ),
        ),
        trailing: Icon(
          PhosphorIconsRegular.caretRight,
          size: 16,
          color: palette.muted,
        ),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PublicationDetailScreen(publicationId: job.id),
            ),
          );
          if (mounted) _loadJobs();
        },
      ),
    );
  }

  /// Página de empresa (o quien mira es empresa): Seguir como acción
  /// principal y, si acepta mensajes, un botón para escribir.
  Widget _buildFollowActions() {
    final following = _profile!['is_following'] == true;
    return Row(
      children: [
        Expanded(
          child:
              following
                  ? OutlineActionButton(
                    text: 'Siguiendo',
                    icon: PhosphorIconsRegular.check,
                    onPressed: _busy ? null : _toggleFollow,
                  )
                  : GradientButton(
                    text: 'Seguir',
                    trailingIcon: PhosphorIconsRegular.plus,
                    onPressed: _busy ? null : _toggleFollow,
                  ),
        ),
        if (_canMessage) ...[
          const SizedBox(width: 8),
          SizedBox(
            height: 52,
            width: 56,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: _message,
              child: const Icon(PhosphorIconsRegular.chatCircle, size: 22),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActions() {
    return switch (_status) {
      'accepted' => GradientButton(
        text: 'Enviar mensaje',
        trailingIcon: PhosphorIconsRegular.chatCircle,
        onPressed: _message,
      ),
      'pending_received' => GradientButton(
        text: 'Aceptar solicitud',
        isLoading: _busy,
        trailingIcon: PhosphorIconsRegular.handshake,
        onPressed: _accept,
      ),
      'pending_sent' => const OutlineActionButton(
        text: 'Solicitud enviada',
        icon: PhosphorIconsRegular.clock,
        onPressed: null,
      ),
      _ when _profile?['accepts_messages'] == true => Column(
        children: [
          GradientButton(
            text: 'Conectar',
            isLoading: _busy,
            trailingIcon: PhosphorIconsRegular.userPlus,
            onPressed: _connect,
          ),
          const SizedBox(height: 10),
          OutlineActionButton(
            text: 'Enviar mensaje',
            icon: PhosphorIconsRegular.chatCircle,
            onPressed: _message,
          ),
        ],
      ),
      _ => GradientButton(
        text: 'Conectar',
        isLoading: _busy,
        trailingIcon: PhosphorIconsRegular.userPlus,
        onPressed: _connect,
      ),
    };
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;

  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: BrandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toUpperCase(),
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: palette.muted,
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  const _InfoRow(this.icon, this.text, {this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final color = onTap == null ? palette.label : Brand.blue;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Icon(icon, size: 18, color: onTap == null ? palette.muted : color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 14,
                  fontWeight: onTap == null ? FontWeight.w500 : FontWeight.w600,
                  color: color,
                ),
              ),
            ),
            if (onTap != null)
              Icon(PhosphorIconsRegular.caretRight, size: 16, color: color),
          ],
        ),
      ),
    );
  }
}

class _SkillRow extends StatelessWidget {
  final SkillDetail skill;
  final bool canEndorse;
  final VoidCallback onToggle;

  const _SkillRow({
    required this.skill,
    required this.canEndorse,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  skill.name,
                  style: TextStyle(
                    fontFamily: Brand.displayFont,
                    fontWeight: FontWeight.w700,
                    color: palette.title,
                  ),
                ),
                if (skill.count > 0)
                  Text(
                    skill.count == 1
                        ? '1 contacto lo validó'
                        : '${skill.count} contactos lo validaron',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 12,
                      color: palette.muted,
                    ),
                  ),
              ],
            ),
          ),
          if (canEndorse)
            TextButton.icon(
              onPressed: onToggle,
              icon: Icon(
                skill.endorsedByMe
                    ? PhosphorIconsFill.sealCheck
                    : PhosphorIconsRegular.sealCheck,
                size: 18,
              ),
              label: Text(skill.endorsedByMe ? 'Validado' : 'Validar'),
            ),
        ],
      ),
    );
  }
}

/// "12 seguidores · 30 siguiendo" (se pueden tocar).
class _FollowCounts extends StatelessWidget {
  final int followers;
  final int following;

  /// Cuántos de los seguidos son empresas (null: no se sabe).
  final int? companies;
  final bool followsMe;
  final VoidCallback onFollowers;
  final VoidCallback onFollowing;
  final VoidCallback onCompanies;

  const _FollowCounts({
    required this.followers,
    required this.following,
    required this.companies,
    required this.followsMe,
    required this.onFollowers,
    required this.onFollowing,
    required this.onCompanies,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    Widget count(int value, String label, VoidCallback onTap) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
              fontSize: 13.5,
              color: palette.muted,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            count(
              followers,
              followers == 1 ? 'seguidor' : 'seguidores',
              onFollowers,
            ),
            Text('·', style: TextStyle(color: palette.muted)),
            count(following - (companies ?? 0), 'siguiendo', onFollowing),
            if (companies != null) ...[
              Text('·', style: TextStyle(color: palette.muted)),
              count(
                companies!,
                companies == 1 ? 'empresa' : 'empresas',
                onCompanies,
              ),
            ],
          ],
        ),
        if (followsMe)
          Text(
            'Te sigue',
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: palette.muted,
            ),
          ),
      ],
    );
  }
}
