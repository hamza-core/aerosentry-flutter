import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

// Shown for a moment when the app starts.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Stack(children: [
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const AppLogo(size: 170),
                const SizedBox(height: 14),
                Text('Autonomous perimeter response', style: TextStyle(fontSize: 15, color: context.colors.secondaryText)),
                const SizedBox(height: 22),
                const Text('Aerosentry', style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold)),
              ]),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 40,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                Text('Starting system', style: TextStyle(fontSize: 13, color: context.colors.secondaryText)),
              ]),
            ),
          ]),
        ),
      );
}

// Which success screen to show after signing in.
enum WelcomeKind { loginSuccessful, accountCreated }

// After signing in it carries on by itself; after creating an account it waits for the tap.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.kind, required this.name, required this.onContinue});
  final WelcomeKind kind;
  final String name;
  final VoidCallback onContinue;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  Timer? _auto;

  @override
  void initState() {
    super.initState();
    if (widget.kind == WelcomeKind.loginSuccessful) _auto = Timer(const Duration(milliseconds: 1500), widget.onContinue);
  }

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final created = widget.kind == WelcomeKind.accountCreated;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.screenPadding),
          child: Column(children: [
            const Spacer(),
            ResultMessage(
              title: created ? 'Account created' : 'Login successful',
              message: created ? 'Welcome, ${widget.name}. Next you will register the property you want to protect.' : 'Welcome back, ${widget.name}.',
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: PrimaryButton(
                title: 'Continue',
                onPressed: () {
                  _auto?.cancel();
                  widget.onContinue();
                },
              ),
            ),
            const Spacer(flex: 2),
          ]),
        ),
      ),
    );
  }
}
