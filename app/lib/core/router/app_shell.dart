import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/formatting.dart';
import '../../shared/state/catalog.dart';
import '../../shared/state/connection.dart';
import '../../shared/widgets/bottom_nav.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/spacing.dart';

/// The three sections behind the bottom navigation.
///
/// Each section keeps its own navigation stack, so the cities typed into the
/// search and the scroll position survive a trip to another tab. Tapping the
/// active tab again returns that section to its first screen.
///
/// When the lists come from the copy saved on the device, a banner above
/// every section says so and how old the copy is.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime? copyFrom = ref.watch(offlineProvider);

    return Scaffold(
      body: copyFrom == null
          ? shell
          : Column(
              children: <Widget>[
                _OfflineBanner(savedAt: copyFrom),
                Expanded(
                  // The banner already sits under the status bar.
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: shell,
                  ),
                ),
              ],
            ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: shell.currentIndex,
        onSelect: (int index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
      ),
    );
  }
}

class _OfflineBanner extends ConsumerWidget {
  const _OfflineBanner({required this.savedAt});

  final DateTime savedAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppColors colors = context.colors;
    final DateTime today = DateUtils.dateOnly(DateTime.now());
    final String when = DateUtils.dateOnly(savedAt) == today
        ? Formatting.time(savedAt)
        : '${Formatting.dayShort(savedAt)}, ${Formatting.time(savedAt)}';

    return Material(
      color: colors.ink,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.screen,
            Spacing.sm,
            Spacing.sm,
            Spacing.sm,
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.cloud_off_outlined, size: 18, color: colors.paper),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Нет соединения. Данные от $when',
                    style: AppTypography.caption.copyWith(color: colors.paper),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => reloadCatalog(ref),
                style: TextButton.styleFrom(foregroundColor: colors.lime),
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
