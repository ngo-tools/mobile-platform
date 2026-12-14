/// The signed-in user's own profile, as reported by `/api/me`.
final class MobileUserProfile {
  /// Creates an immutable profile.
  const MobileUserProfile({required this.name, required this.email});

  /// Display name of the user.
  final String name;

  /// E-mail address of the user's NGO.Tools account.
  final String email;
}
