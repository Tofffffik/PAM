import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

/// A round profile photo, or the person's initials on the accent when there
/// is none — or when the photo fails to load: a broken image is never shown.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.url, this.size = 40});

  final String name;

  /// Absolute address of the photo, or `null`.
  final String? url;
  final double size;

  String get _initials {
    final List<String> words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String w) => w.isNotEmpty)
        .toList();
    return words.take(2).map((String w) => w[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final Widget initials = ColoredBox(
      color: colors.lime,
      child: Center(
        child: Text(
          _initials,
          style: AppTypography.caption.copyWith(
            color: AppColors.onLime,
            fontSize: size * 0.36,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );

    return Semantics(
      image: true,
      label: url == null ? 'Нет фото: $name' : 'Фото: $name',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: ClipOval(
          child: url == null
              ? initials
              : Image.network(
                  url!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => initials,
                ),
        ),
      ),
    );
  }
}
