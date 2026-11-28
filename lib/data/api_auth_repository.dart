import '../domain/auth.dart';
import '../domain/errors.dart';
import '../domain/user.dart';
import 'alert_live.dart';
import 'api_errors.dart';
import 'network_layer.dart';
import 'token_store.dart';

// DATA - the real server for sign-in. The server sends a token on login; we keep it in encrypted storage and
// the network layer adds it to every later request.
class ApiAuthRepository implements AuthRepository {
  final _net = NetworkLayer.instance;

  static const _wrong = 'Incorrect email or password. Check your details and try again.';

  // The server decides the role from the account. A mismatch gives the SAME message as a wrong password, so nobody
  // can learn that an account exists.
  @override
  Future<AppUser> signIn(String email, String password, UserRole role) async {
    final json = await guard(
      () => _net.send('/auth/login', 'POST', body: {'email': email, 'password': password}),
      overrides: {401: _wrong, 403: 'This account is suspended. Contact your administrator.'},
    ) as Map<String, dynamic>;
    final user = _user(json['user'] as Map<String, dynamic>);
    if (user.role != role) throw const AppException(_wrong, code: 'wrongCredentials');
    await TokenStore.save(json['accessToken'] as String); // only after the role check
    AlertLive.instance.start(); // new alerts are pushed to the phone from now on
    return user;
  }

  // The backend always creates an Admin. We sign in right after so there is a token for the next calls.
  @override
  Future<AppUser> register(String name, String email, String password) async {
    await guard(
      () => _net.send('/auth/register', 'POST', body: {'fullName': name, 'email': email, 'phoneNumber': '', 'password': password}),
      conflict: 'An account with this email already exists.',
    );
    return signIn(email, password, UserRole.admin);
  }

  @override
  Future<void> signOut() async {
    AlertLive.instance.stop();
    await TokenStore.delete();
  }

  static AppUser _user(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        name: j['fullName'] as String,
        email: j['email'] as String,
        role: (j['role'] as String) == 'Admin' ? UserRole.admin : UserRole.guardian,
      );
}
