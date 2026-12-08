import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:connect_do/theme/brand.dart';

/// Portada de una canción (o una nota musical si no hay).
class SongArt extends StatelessWidget {
  final String url;
  final double size;
  final double radius;

  const SongArt({
    super.key,
    required this.url,
    required this.size,
    this.radius = 14,
  });

  @override
  Widget build(BuildContext context) {
    final empty = Container(
      decoration: const BoxDecoration(gradient: Brand.gradient),
      alignment: Alignment.center,
      child: Icon(
        PhosphorIconsFill.musicNotes,
        size: size * 0.45,
        color: Colors.white,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child:
            url.isEmpty
                ? empty
                : Image(
                  image: CachedNetworkImageProvider(url),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => empty,
                ),
      ),
    );
  }
}
