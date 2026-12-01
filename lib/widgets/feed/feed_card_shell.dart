import 'package:flutter/material.dart';

import 'package:connect_do/theme/brand.dart';

/// Contenedor visual común de las tarjetas del feed: flota sobre el fondo
/// con una sombra suave (en oscuro, un borde sutil).
class FeedCardShell extends StatelessWidget {
  final Widget child;

  /// Franja superior de color (se usa en oportunidades).
  final Color? accent;

  /// Relleno interior. Las publicaciones lo manejan por sección para que
  /// las fotos lleguen de borde a borde.
  final EdgeInsetsGeometry padding;

  const FeedCardShell({
    super.key,
    required this.child,
    this.accent,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 6),
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(Brand.radiusLg),
        border: Border.all(
          color:
              palette.isDark
                  ? palette.cardBorder
                  : palette.cardBorder.withValues(alpha: 0.6),
        ),
        boxShadow: [
          if (!palette.isDark)
            const BoxShadow(
              color: Color(0x0A0F172A),
              blurRadius: 16,
              spreadRadius: -2,
              offset: Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (accent != null) Container(height: 4, color: accent),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}
