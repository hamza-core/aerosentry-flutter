import 'errors.dart';
import 'user.dart';

// DOMAIN - guards: people an administrator lets sign in to monitor and respond.
class GuardAccount {
  const GuardAccount({required this.id, required this.name, required this.email, required this.isSuspended});
  final String id;
  final String name;
  final String email;
  final bool isSuspended;

  String get statusText => isSuspended ? 'Suspended' : 'Active';
}

// One of the administrator's properties, and whether this guard may see it.
class GuardPropertyAccess {
  const GuardPropertyAccess({required this.propertyId, required this.name, required this.isAllowed});
  final String propertyId;
  final String name;
  final bool isAllowed;
}

abstract class GuardRepository {
  Future<List<GuardPropertyAccess>> propertyAccess(String guardId);
  Future<void> setAccess(bool allowed, String propertyId, String guardId);
  Future<List<GuardAccount>> guards(AppUser admin);
  Future<GuardAccount> add(String name, String email, String password, AppUser admin);
  Future<void> setSuspended(bool suspended, String guardId);
  Future<void> remove(String guardId);
}

class GuardService {
  GuardService(this._repository);
  final GuardRepository _repository;

  Future<List<GuardAccount>> guards(AppUser admin) => _repository.guards(admin);

  Future<GuardAccount> add(String name, String email, String password, AppUser admin) {
    name = name.trim();
    email = email.trim();
    if (name.isEmpty) throw const AppException("Enter the guard's name.");
    final parts = email.split('@');
    if (!(parts.length == 2 && parts[1].contains('.') && !email.contains(' '))) {
      throw const AppException('Enter a valid email address.');
    }
    // The server requires 8 characters; the app says so up front.
    if (password.length < 8) throw const AppException('Password must be at least 8 characters.');
    return _repository.add(name, email, password, admin);
  }

  Future<void> setSuspended(bool suspended, String guardId) => _repository.setSuspended(suspended, guardId);
  Future<void> remove(String guardId) => _repository.remove(guardId);
  Future<List<GuardPropertyAccess>> propertyAccess(String guardId) => _repository.propertyAccess(guardId);
  Future<void> setAccess(bool allowed, String propertyId, String guardId) => _repository.setAccess(allowed, propertyId, guardId);
}
