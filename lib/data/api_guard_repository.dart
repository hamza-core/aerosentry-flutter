import '../domain/guard.dart';
import '../domain/user.dart';
import 'api_errors.dart';
import 'network_layer.dart';

// DATA - the real server for guards.
// The app thinks "a guard works for an administrator"; the server thinks "a guard is assigned to properties".
// To keep the app's behaviour, adding a guard also gives them access to ALL of this admin's properties, and
// ApiPropertyRepository.register gives every new property to the admin's existing guards.
class ApiGuardRepository implements GuardRepository {
  final _net = NetworkLayer.instance;

  @override
  Future<List<GuardAccount>> guards(AppUser admin) async {
    final list = await guard(() => _net.get('/guards/list')) as List;
    return list.map((e) => _account(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<GuardAccount> add(String name, String email, String password, AppUser admin) => guard(() async {
        final created = await _net.send('/guards/create', 'POST',
            body: {'fullName': name, 'email': email, 'phoneNumber': '', 'password': password}) as Map<String, dynamic>;
        final properties = await _net.get('/properties/list') as List;
        for (final p in properties) {
          await _net.command('/properties/assign-guard', 'PUT',
              query: {'propertyId': (p as Map)['id'] as String, 'guardId': created['id'] as String});
        }
        return _account(created);
      }, conflict: 'An account with this email already exists.');

  @override
  Future<void> setSuspended(bool suspended, String guardId) => guard(() =>
      _net.command('/guards/set-status', 'PATCH', query: {'guardId': guardId}, body: {'status': suspended ? 'Suspended' : 'Active'}));

  @override
  Future<void> remove(String guardId) => guard(() => _net.delete('/guards/delete', query: {'guardId': guardId}));

  static GuardAccount _account(Map<String, dynamic> j) => GuardAccount(
        id: j['id'] as String,
        name: j['fullName'] as String,
        email: j['email'] as String,
        isSuspended: j['status'] == 'Suspended',
      );
}
