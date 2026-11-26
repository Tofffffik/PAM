import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cache/cached_repositories.dart';

/// Whether the screens show live data or a copy saved earlier.
///
/// `null` while the backend answers; otherwise the time the shown copy was
/// saved, so the banner can say how old it is. Set by the caching
/// repositories whenever a load succeeds or falls back to the cache.
class OfflineController extends Notifier<DateTime?>
    implements ConnectionListener {
  @override
  DateTime? build() => null;

  @override
  void online() {
    if (state != null) state = null;
  }

  @override
  void showingCopyFrom(DateTime savedAt) {
    // Several lists may fall back at once; the oldest copy is what to warn about.
    final DateTime? current = state;
    if (current == null || savedAt.isBefore(current)) state = savedAt;
  }
}

final NotifierProvider<OfflineController, DateTime?> offlineProvider =
    NotifierProvider<OfflineController, DateTime?>(OfflineController.new);
