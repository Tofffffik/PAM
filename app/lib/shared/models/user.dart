/// A person using the application. The same record describes a passenger and
/// a driver: a student publishes routes and books seats with one account.
class User {
  const User({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl,
  });

  final String id;
  final String name;

  /// Empty for other people: the backend shows a mail to its owner only.
  final String email;

  /// Path of the profile photo on the backend (`/files/7`), or `null`.
  final String? avatarUrl;
}
