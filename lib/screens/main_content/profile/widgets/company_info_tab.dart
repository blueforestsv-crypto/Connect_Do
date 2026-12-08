import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/services/profile_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/utils/responsive_helper.dart';
import 'package:connect_do/widgets/common/brand_bits.dart';

/// Pestaña "Página" de una cuenta de empresa: lo que ven sus seguidores.
class CompanyInfoTab extends StatefulWidget {
  final int refreshKey;
  final VoidCallback onEdit;

  const CompanyInfoTab({
    super.key,
    required this.refreshKey,
    required this.onEdit,
  });

  @override
  State<CompanyInfoTab> createState() => _CompanyInfoTabState();
}

class _CompanyInfoTabState extends State<CompanyInfoTab> {
  Map<String, dynamic>? _profile;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CompanyInfoTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) _load();
  }

  Future<void> _load() async {
    try {
      final profile = await ProfileService.getMyProfile();
      if (mounted) setState(() => _profile = profile ?? _profile ?? {});
    } catch (_) {
      if (mounted) setState(() => _profile ??= {});
    }
  }

  String _text(String key) => _profile?[key]?.toString().trim() ?? '';

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    if (_profile == null) {
      return const Center(child: CircularProgressIndicator(color: Brand.blue));
    }

    Widget row(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: palette.muted),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontFamily: Brand.displayFont,
              fontSize: 14,
              color: palette.muted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value.isEmpty ? 'Agregar' : value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: Brand.displayFont,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: value.isEmpty ? Brand.blue : palette.title,
              ),
            ),
          ),
        ],
      ),
    );

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontFamily: Brand.displayFont,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: palette.muted,
        ),
      ),
    );

    final bio = _text('bio');
    final size = _text('company_size');

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        ResponsiveHelper.appBottomNavSpace(context),
      ),
      children: [
        BrandCard(
          onTap: widget.onEdit,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title('Sobre la empresa'),
              Text(
                bio.isEmpty
                    ? 'Cuenta a qué se dedican y qué talento buscan.'
                    : bio,
                style: TextStyle(
                  fontFamily: Brand.displayFont,
                  fontSize: 14.5,
                  height: 1.5,
                  color: bio.isEmpty ? Brand.blue : palette.label,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BrandCard(
          onTap: widget.onEdit,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title('Datos de la página'),
              row(PhosphorIconsRegular.tag, 'Sector', _text('company_sector')),
              row(
                PhosphorIconsRegular.usersThree,
                'Tamaño',
                size.isEmpty ? '' : '$size personas',
              ),
              row(
                PhosphorIconsRegular.mapPin,
                'Ubicación',
                _text('company_location'),
              ),
              row(
                PhosphorIconsRegular.globe,
                'Sitio web',
                _text('company_website'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
