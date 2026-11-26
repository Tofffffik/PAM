import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/di/providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/cache/local_store.dart';
import 'features/auth/domain/session_controller.dart';
import 'shared/models/user.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Dates and times are shown in Russian everywhere in the interface.
  Intl.defaultLocale = 'ru';
  await initializeDateFormatting('ru');
  final LocalStore store = LocalStore(await SharedPreferences.getInstance());
  runApp(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        restoredUserProvider.overrideWithValue(await _restore(store)),
      ],
      child: const CarPoolApp(),
    ),
  );
}

/// The user of the token kept from the last launch. A dead network must not
/// keep the application from opening: after a few seconds it starts signed
/// out, and signing in works as soon as the connection is back.
Future<User?> _restore(LocalStore store) async {
  final ProviderContainer probe = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  try {
    return await probe
        .read(authRepositoryProvider)
        .restore()
        .timeout(const Duration(seconds: 5));
  } catch (_) {
    return null;
  } finally {
    probe.dispose();
  }
}

/// Application root: the theme, the Russian locale and the router.
///
/// The state lives in the providers of the enclosing [ProviderScope], so it
/// outlives every rebuild of this widget and the navigation stack is kept.
class CarPoolApp extends ConsumerWidget {
  const CarPoolApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'CarPool',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: const Locale('ru'),
      supportedLocales: const <Locale>[Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    );
  }
}
