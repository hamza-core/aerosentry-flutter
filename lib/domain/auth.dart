import 'errors.dart';
import 'user.dart';

// DOMAIN - business rules for signing in. Checks the input first, then asks the repository.

abstract class AuthRepository {
  Future<AppUser> signIn(String email, String password, UserRole role);
  Future<AppUser> register(String name, String email, String password);
  Future<void> signOut();
}

class AuthService {
  AuthService(this._repository);
  final AuthRepository _repository;

  void _checkEmail(String email) {
    final parts = email.split('@');
    final valid = parts.length == 2 && parts[1].contains('.') && !email.contains(' ');
    if (!valid) throw const AppException('Enter a valid email address.', code: 'invalidEmail');
  }

  Future<AppUser> signIn(String email, String password, UserRole role) {
    _checkEmail(email.trim());
    return _repository.signIn(email.trim(), password, role);
  }

  Future<AppUser> createAccount(String name, String email, String password, String confirm) {
    if (name.trim().isEmpty) throw const AppException('Enter your name.', code: 'emptyName');
    _checkEmail(email.trim());
    if (password.length < 8) throw const AppException('Password must be at least 8 characters.', code: 'weakPassword');
    if (password != confirm) throw const AppException('The two passwords do not match.', code: 'passwordsDontMatch');
    return _repository.register(name.trim(), email.trim(), password);
  }

  Future<void> signOut() => _repository.signOut();
}
