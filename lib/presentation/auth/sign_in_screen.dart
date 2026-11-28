import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/network_layer.dart';
import '../../core/widgets.dart';
import '../../domain/user.dart';
import '../../main.dart' show RootGate;
import '../session.dart';
import 'create_account_screen.dart';

// Sign in as an administrator or a guard.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  UserRole _role = UserRole.admin;
  bool _hide = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  // The address of the AeroSentry backend (it changes with the Wi-Fi network). Remembered on this phone.
  Future<void> _editServer() async {
    final controller = TextEditingController(text: NetworkLayer.instance.serverUrl);
    String? problem;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Server address'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: controller, keyboardType: TextInputType.url, autocorrect: false, decoration: const InputDecoration(hintText: 'http://192.168.0.20:5078')),
            if (problem != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              onPressed: () {
                final error = NetworkLayer.checkServerUrl(controller.text);
                if (error != null) return setDialog(() => problem = error);
                Navigator.pop(context, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await NetworkLayer.instance.setServerUrl(controller.text);
      if (mounted) setState(() {});
    }
    controller.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Session.signIn(_email.text, _password.text, _role);
      RootGate.refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = Session.notice;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          children: [
            const SizedBox(height: 24),
            const AppLogo(size: 96),
            const SizedBox(height: 16),
            const Center(child: Text('Aerosentry', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold))),
            const SizedBox(height: 6),
            Center(child: Text('Sign in to protect your property', style: TextStyle(fontSize: 16, color: context.colors.secondaryText))),
            const SizedBox(height: 28),
            SegmentedButton<UserRole>(
              key: const Key('role'),
              segments: [for (final r in UserRole.values) ButtonSegment(value: r, label: Text(r.title))],
              selected: {_role},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(_role.hint, style: TextStyle(fontSize: 14, color: context.colors.secondaryText)),
            ),
            const SizedBox(height: 16),
            FormCard(children: [
              _iconField(Icons.mail_outline, 'Email', _email, key: const Key('email'), keyboard: TextInputType.emailAddress),
              _iconField(Icons.lock_outline, 'Password', _password,
                  key: const Key('password'),
                  obscure: _hide,
                  trailing: IconButton(
                    icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hide = !_hide),
                  )),
            ]),
            const SizedBox(height: 12),
            ErrorText(_error ?? notice),
            const SizedBox(height: 12),
            PrimaryButton(title: 'Sign In', loading: _busy, onPressed: _signIn),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Forgot password'),
                    content: const Text('Resetting a password is not available on the server yet. Ask your administrator.'),
                    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
                  ),
                ),
                child: const Text('Forgot password?'),
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: TextButton(
                key: const Key('server-address'),
                onPressed: _editServer,
                child: Text('Server: ${NetworkLayer.instance.serverUrl}', style: TextStyle(fontSize: 12, color: context.colors.secondaryText)),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('New to Aerosentry? ', style: TextStyle(color: context.colors.secondaryText)),
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const CreateAccountScreen())),
                  child: Text('Create account', style: TextStyle(color: context.accent, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _iconField(IconData icon, String hint, TextEditingController controller,
      {Key? key, TextInputType? keyboard, bool obscure = false, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(children: [
        Icon(icon, color: context.colors.secondaryText),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            key: key,
            controller: controller,
            keyboardType: keyboard,
            obscureText: obscure,
            autocorrect: false,
            textCapitalization: TextCapitalization.none,
            decoration: InputDecoration(hintText: hint, contentPadding: const EdgeInsets.symmetric(vertical: 14)),
          ),
        ),
        ?trailing,
      ]),
    );
  }
}

// The app's logo: a shield with a drone-like cross, drawn with icons so no image file is needed.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 80});
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: const Color(0xFF0F1A33),
            borderRadius: BorderRadius.circular(size * 0.26),
            border: Border.all(color: const Color(0xFF3A5BA8), width: 2),
          ),
          child: Icon(Icons.shield_outlined, size: size * 0.6, color: const Color(0xFF5AC8FA)),
        ),
      );
}
