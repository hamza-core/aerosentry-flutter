// DOMAIN - who is signed in.
enum UserRole {
  admin('Security Admin', 'Configure cameras, walls, laser grids and drones.'),
  guardian('Guard', 'Monitor incidents and respond when an alert comes in.');

  const UserRole(this.title, this.hint);
  final String title;
  final String hint;
}

class AppUser {
  const AppUser({required this.id, required this.name, required this.email, required this.role});
  final String id;
  final String name;
  final String email;
  final UserRole role;

  bool get isAdmin => role == UserRole.admin;
}
