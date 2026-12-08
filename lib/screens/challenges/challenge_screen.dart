import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connect_do/models/publication_model.dart';
import 'package:connect_do/screens/challenges/submission_screen.dart';
import 'package:connect_do/screens/people/user_profile_screen.dart';
import 'package:connect_do/services/challenge_service.dart';
import 'package:connect_do/services/user_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/responsive_helper.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';
import 'package:connect_do/widgets/common/verified_badge.dart';
import 'package:connect_do/widgets/feed/challenge_card.dart';
import 'package:connect_do/widgets/feed/expandable_text.dart';
import 'package:connect_do/widgets/feed/offer_extras.dart';
import 'package:connect_do/widgets/feed/publication_media.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';
import 'package:connect_do/widgets/media/media_gallery.dart';

/// Un reto: participar (estudiante), revisar trabajos y elegir ganadores
/// (la empresa que lo publicó) o ver el resultado.
class ChallengeScreen extends StatefulWidget {
  final String challengeId;
  final ValueChanged<PublicationModel>? onChanged;

  const ChallengeScreen({super.key, required this.challengeId, this.onChanged});

  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  Challenge? _challenge;

  /// Trabajos recibidos (solo la empresa).
  List<ChallengeWork> _works = [];
  final Set<String> _chosen = {};

  bool _iAmCompany = false;
  bool _busy = false;
  String? _error;

  PublicationModel get _post => _challenge!.publication;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final user = await UserService.getUser();
      final challenge = await ChallengeService.get(widget.challengeId);
      final works =
          challenge.publication.isMine
              ? await ChallengeService.works(widget.challengeId)
              : <ChallengeWork>[];
      if (!mounted) return;
      setState(() {
        _iAmCompany = user['account_type'] == 'company';
        _challenge = challenge;
        _works = works;
        _chosen.retainAll(works.map((work) => work.id));
        _error = null;
      });
      widget.onChanged?.call(challenge.publication);
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      if (_challenge != null) {
        showAuthMessage(context, message);
      } else {
        setState(() => _error = message);
      }
    }
  }

  Future<void> _participate() async {
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => SubmissionScreen(challenge: _post, work: _challenge!.myWork),
      ),
    );
    if (!mounted) return;
    if (sent == true) {
      showAuthMessage(
        context,
        '¡Trabajo enviado! Puedes corregirlo hasta que termine el plazo.',
        type: AuthMessageType.success,
      );
    }
    await _load();
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final palette = AuthPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            backgroundColor: palette.card,
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(action),
              ),
            ],
          ),
    );
    return confirmed == true && mounted;
  }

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

  Future<void> _withdraw() async {
    if (!await _confirm(
      '¿Retirar tu trabajo?',
      'Se borrará y dejarás de participar.',
      'Retirar',
    )) {
      return;
    }
    await _run(
      () => ChallengeService.withdraw(widget.challengeId),
      'Trabajo retirado',
    );
  }

  Future<void> _finish() async {
    final names = [
      for (final work in _works)
        if (_chosen.contains(work.id)) work.studentName,
    ];
    if (!await _confirm(
      names.isEmpty ? '¿Terminar sin ganadores?' : '¿Confirmar ganadores?',
      '${names.isEmpty ? 'Nadie recibirá la insignia.' : '${names.join(', ')} '
                  '${names.length == 1 ? 'recibirá' : 'recibirán'} la insignia.'} '
          'Avisaremos a todos y no se podrá cambiar.',
      'Confirmar',
    )) {
      return;
    }
    await _run(
      () => ChallengeService.finish(widget.challengeId, {..._chosen}),
      'Reto terminado',
    );
  }

  void _toggle(String id) {
    if (!_chosen.contains(id) &&
        _chosen.length >= ChallengeService.maxWinners) {
      showAuthMessage(
        context,
        'Puedes elegir hasta ${ChallengeService.maxWinners} ganadores.',
        type: AuthMessageType.info,
      );
      return;
    }
    setState(() => _chosen.contains(id) ? _chosen.remove(id) : _chosen.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: brandAppBar(context, 'Reto'),
      body:
          _challenge == null && _error == null
              ? const Center(
                child: CircularProgressIndicator(color: Brand.blue),
              )
              : RefreshIndicator(
                color: Brand.blue,
                onRefresh: _load,
                child:
                    _challenge == null
                        ? EmptyState(
                          icon: PhosphorIconsRegular.trophy,
                          title: 'No se pudo abrir',
                          subtitle: _error!,
                        )
                        : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            4,
                            16,
                            ResponsiveHelper.bottomSafe(context) + 24,
                          ),
                          children: [
                            _buildInfo(palette),
                            if (_post.challengeState == ChallengeState.finished)
                              ..._buildWinners()
                            else if (_post.challengeState ==
                                    ChallengeState.judging &&
                                !_post.isMine)
                              const _Note(
                                'El plazo terminó. La empresa está eligiendo a '
                                'los ganadores.',
                              ),
                            if (_post.isMine)
                              ..._buildReview()
                            else if (!_iAmCompany)
                              ..._buildMyWork(),
                          ],
                        ),
              ),
    );
  }

  Widget _buildInfo(AuthPalette palette) {
    return BrandCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => UserProfileScreen(userId: _post.authorId),
                  ),
                ),
            child: Row(
              children: [
                UserAvatar(name: _post.userName, photo: _post.userPhoto),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    _post.userName,
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.title,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                VerifiedBadge(verified: _post.authorVerified),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _post.title,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: palette.title,
            ),
          ),
          const SizedBox(height: 10),
          ChallengeFacts(post: _post),
          const SizedBox(height: 14),
          Text(
            _post.description,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontSize: 14.5,
              height: 1.5,
              color: palette.label,
            ),
          ),
          if (_post.hasAnyMedia) ...[
            const SizedBox(height: 14),
            PublicationMedia(post: _post),
          ],
          if (_post.match != null &&
              _post.challengeState == ChallengeState.open) ...[
            const SizedBox(height: 14),
            OfferMatch(match: _post.match!, what: 'este reto'),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildWinners() {
    final winners = _challenge!.winners;
    if (winners.isEmpty) {
      return [const _Note('El reto terminó sin ganadores.')];
    }
    return [
      _Title(winners.length == 1 ? 'Ganador' : 'Ganadores'),
      for (final work in winners) _WorkCard(work: work),
    ];
  }

  List<Widget> _buildMyWork() {
    final work = _challenge!.myWork;
    final open = _post.challengeState == ChallengeState.open;

    if (work == null) {
      if (!open) return const [];
      return [
        const SizedBox(height: 16),
        GradientButton(
          text: 'Participar',
          trailingIcon: PhosphorIconsRegular.trophy,
          onPressed: _participate,
        ),
      ];
    }

    return [
      // Si ganó, ya está arriba.
      if (!work.isWinner) ...[
        const _Title('Mi trabajo'),
        _WorkCard(work: work),
      ],
      if (open) ...[
        const SizedBox(height: 12),
        OutlineActionButton(
          text: 'Editar mi trabajo',
          icon: PhosphorIconsRegular.pencilSimple,
          onPressed: _busy ? null : _participate,
        ),
        TextButton(
          onPressed: _busy ? null : _withdraw,
          child: const Text(
            'Retirar mi trabajo',
            style: TextStyle(
              fontFamily: Brand.displayFont,
              color: Brand.danger,
            ),
          ),
        ),
      ],
    ];
  }

  /// La empresa: trabajos recibidos y, al terminar el plazo, elegir.
  List<Widget> _buildReview() {
    final state = _post.challengeState;
    final judging = state == ChallengeState.judging;
    final others =
        state == ChallengeState.finished
            ? _works.where((work) => !work.isWinner).toList()
            : _works;

    return [
      if (others.isNotEmpty || state != ChallengeState.finished)
        _Title('Trabajos recibidos (${others.length})'),
      if (others.isEmpty && state == ChallengeState.open)
        const _Note('Cuando alguien participe, verás aquí su trabajo.'),
      if (others.isEmpty && judging)
        const _Note('Nadie participó. Puedes terminar el reto.'),
      if (others.isNotEmpty && state == ChallengeState.open)
        const _Note('Podrás elegir ganadores cuando termine el plazo.'),
      if (others.isNotEmpty && judging)
        const _Note(
          'Toca los trabajos ganadores: hasta ${ChallengeService.maxWinners}.',
        ),
      for (final work in others)
        _WorkCard(
          work: work,
          chosen: judging ? _chosen.contains(work.id) : null,
          onTap: judging && !_busy ? () => _toggle(work.id) : null,
        ),
      if (judging) ...[
        const SizedBox(height: 16),
        GradientButton(
          text:
              _chosen.isEmpty
                  ? 'Terminar sin ganadores'
                  : 'Confirmar ganadores (${_chosen.length})',
          isLoading: _busy,
          trailingIcon: PhosphorIconsRegular.trophy,
          onPressed: _finish,
        ),
      ],
    ];
  }
}

class _Title extends StatelessWidget {
  final String text;

  const _Title(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: Brand.displayFont,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: AuthPalette.of(context).title,
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  final String text;

  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: Brand.displayFont,
        fontSize: 13.5,
        height: 1.4,
        color: AuthPalette.of(context).muted,
      ),
    ),
  );
}

class _WorkCard extends StatelessWidget {
  final ChallengeWork work;

  /// null: no se está eligiendo.
  final bool? chosen;
  final VoidCallback? onTap;

  const _WorkCard({required this.work, this.chosen, this.onTap});

  Future<void> _openLink(BuildContext context) async {
    final uri = Uri.tryParse(work.link);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        showAuthMessage(context, 'No se pudo abrir el enlace.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: BrandCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (_) =>
                                    UserProfileScreen(userId: work.studentId),
                          ),
                        ),
                    child: Row(
                      children: [
                        UserAvatar(
                          name: work.studentName,
                          photo: work.studentPhoto,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                work.studentName,
                                style: TextStyle(
                                  fontFamily: Brand.displayFont,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: palette.title,
                                ),
                              ),
                              if (work.studies.isNotEmpty)
                                Text(
                                  work.studies,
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
                if (chosen != null)
                  Icon(
                    chosen!
                        ? PhosphorIconsFill.checkCircle
                        : PhosphorIconsRegular.circle,
                    size: 28,
                    color: chosen! ? challengeColor : palette.fieldBorder,
                  )
                else if (work.isWinner)
                  const Icon(
                    PhosphorIconsFill.trophy,
                    size: 26,
                    color: challengeColor,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ExpandableText(text: work.text, textColor: palette.label),
            if (work.link.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: EdgeInsets.zero,
                  foregroundColor: Brand.blue,
                ),
                onPressed: () => _openLink(context),
                icon: const Icon(PhosphorIconsRegular.link, size: 18),
                label: Text(
                  work.link,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (work.media.isNotEmpty) ...[
              const SizedBox(height: 10),
              MediaGallery(items: work.media),
            ],
          ],
        ),
      ),
    );
  }
}
