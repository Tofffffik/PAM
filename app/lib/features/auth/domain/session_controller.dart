import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/providers.dart';
import '../../../shared/models/user.dart';

/// Who is signed in, or `null` when nobody is. The router listens to it and
/// moves between the sign-in screen and the sections whenever it changes.
///
/// The state itself is kept here; the credentials are checked by the
/// [AuthRepository]. Signing in and out are asynchronous, the state changes
/// once the repository answers.
class SessionController extends Notifier<User?> {
  /// Starts signed in as [initial] — tests begin there — or as the user
  /// restored from the stored token before the first screen.
  SessionController([this._initial]);

  final User? _initial;

  @override
  User? build() => _initial ?? ref.read(restoredUserProvider);

  Future<void> signIn({required String email, required String password}) async {
    state = await ref
        .read(authRepositoryProvider)
        .signIn(email: email, password: password);
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    state = await ref
        .read(authRepositoryProvider)
        .signUp(name: name, email: email, password: password);
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    state = null;
  }

  /// The server no longer accepts the token: back to the sign-in screen
  /// without asking it anything.
  void expire() => state = null;
}

/// Who the stored token belonged to, looked up in `main()` before the first
/// screen so the router does not flash the sign-in page.
final Provider<User?> restoredUserProvider = Provider<User?>((Ref ref) => null);

final NotifierProvider<SessionController, User?> sessionProvider =
    NotifierProvider<SessionController, User?>(() => SessionController());
