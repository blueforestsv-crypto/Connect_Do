import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/services/social_service.dart';
import 'package:connect_do/services/user_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';
import 'package:connect_do/widgets/social/person_tile.dart';

/// Seguidores o seguidos, con las personas y las empresas por separado.
class FollowListScreen extends StatelessWidget {
  final String userId;
  final bool followers;

  /// Abrir directo en la columna de empresas.
  final bool companies;

  const FollowListScreen({
    super.key,
    required this.userId,
    required this.followers,
    this.companies = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return DefaultTabController(
      length: 2,
      initialIndex: companies ? 1 : 0,
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: brandAppBar(context, followers ? 'Seguidores' : 'Siguiendo'),
        body: Column(
          children: [
            TabBar(
              dividerColor: palette.cardBorder,
              indicatorColor: Brand.blue,
              labelColor: Brand.blue,
              unselectedLabelColor: palette.muted,
              labelStyle: const TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
              tabs: const [Tab(text: 'Personas'), Tab(text: 'Empresas')],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final onlyCompanies in [false, true])
                    _FollowTab(
                      userId: userId,
                      followers: followers,
                      companies: onlyCompanies,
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

class _FollowTab extends StatefulWidget {
  final String userId;
  final bool followers;
  final bool companies;

  const _FollowTab({
    required this.userId,
    required this.followers,
    required this.companies,
  });

  @override
  State<_FollowTab> createState() => _FollowTabState();
}

class _FollowTabState extends State<_FollowTab>
    with AutomaticKeepAliveClientMixin {
  List<PersonCard>? _people;
  String? _error;
  String _myId = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    UserService.getUser().then((u) {
      if (mounted) setState(() => _myId = u['id']?.toString() ?? '');
    });
    _load();
  }

  Future<void> _load() async {
    try {
      final people = await SocialService.followList(
        widget.userId,
        followers: widget.followers,
        companies: widget.companies,
      );
      if (!mounted) return;
      setState(() {
        _people = people;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    }
  }

  String get _emptyText {
    if (widget.companies) {
      return widget.followers
          ? 'Ninguna empresa le sigue todavía.'
          : 'Todavía no sigue a ninguna empresa.';
    }
    return widget.followers
        ? 'Todavía no tiene seguidores.'
        : 'Todavía no sigue a nadie.';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final people = _people;

    if (people == null && _error == null) {
      return const Center(child: CircularProgressIndicator(color: Brand.blue));
    }

    return RefreshIndicator(
      color: Brand.blue,
      onRefresh: _load,
      child:
          people == null || people.isEmpty
              ? EmptyState(
                icon:
                    widget.companies
                        ? PhosphorIconsRegular.buildings
                        : PhosphorIconsRegular.usersThree,
                title:
                    _error != null
                        ? 'No disponible'
                        : widget.companies
                        ? 'Sin empresas'
                        : 'Nadie aún',
                subtitle: _error ?? _emptyText,
              )
              : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: people.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder:
                    (_, i) => PersonTile(
                      key: ValueKey(people[i].id),
                      person: people[i],
                      myId: _myId,
                    ),
              ),
    );
  }
}
