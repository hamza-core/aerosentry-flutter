import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../main.dart' show RootGate;
import '../session.dart';
import 'property_form_screen.dart';

// Shown to an administrator who has no property yet.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Step 1 of 2'),
        actions: [
          TextButton(
            onPressed: () async {
              await Session.signOut();
              RootGate.refresh();
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
      body: SafeArea(
        child: ScreenBody(children: [
          const SizedBox(height: 8),
          Icon(Icons.location_on, size: 80, color: context.accent),
          const Center(child: Text('Add your first property', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold))),
          Text(
            'Welcome, ${Session.user?.name ?? ''}. Aerosentry protects one property at a time. Register yours to continue.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: context.colors.secondaryText),
          ),
          FormCard(children: [
            _info(context, Icons.place_outlined, 'Name and locate it', 'Give the site a name, address and map coordinates.'),
            _info(context, Icons.videocam_outlined, 'Set up its protection', 'Add cameras, wall cells, laser grids and drones for this site.'),
            _info(context, Icons.list_alt, 'Add more any time', 'Manage other sites, like branches, and switch between them in Settings.'),
          ]),
          PrimaryButton(
            title: 'Add Property',
            onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PropertyFormScreen())),
          ),
        ]),
      ),
    );
  }

  Widget _info(BuildContext context, IconData icon, String title, String text) => Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Icon(icon, color: context.accent),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(text, style: TextStyle(fontSize: 13.5, color: context.colors.secondaryText)),
            ]),
          ),
        ]),
      );
}

// A guard whose administrator has not registered a property for them yet.
class GuardWaitingScreen extends StatelessWidget {
  const GuardWaitingScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.schedule, size: 48, color: context.colors.warning),
              const SizedBox(height: 12),
              const Text('Waiting for your administrator', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('No property is set up for your account yet.', style: TextStyle(color: context.colors.secondaryText)),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () async {
                  await Session.signOut();
                  RootGate.refresh();
                },
                child: const Text('Sign Out'),
              ),
            ]),
          ),
        ),
      );
}
