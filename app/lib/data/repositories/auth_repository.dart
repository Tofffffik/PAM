import '../../shared/models/user.dart';

/// Signing in and out. The screens and the session state talk to this
/// interface only; what stands behind it — the mock data or the backend —
/// is decided in `core/di/providers.dart`.
abstract interface class AuthRepository {
  /// Throws `ApiException` with code `UNAUTHORIZED` on a wrong password.
  Future<User> signIn({required String email, required String password});

  /// Throws `ApiException` with code `EMAIL_TAKEN` when the mail is in use.
  Future<User> signUp({
    required String name,
    required String email,
    required String password,
  });

  Future<void> signOut();

  /// The user of the token kept from the last launch, or `null` when there
  /// is none or it is no longer valid. Called once, before the first screen.
  Future<User?> restore();
}
