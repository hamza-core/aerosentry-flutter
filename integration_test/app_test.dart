// Drives the REAL app on a device against the REAL backend: create an account, add a property, add and
// manage a guard, add a camera, sign out and sign in again.
//
//   flutter test integration_test/app_test.dart -d <device> \
//     --dart-define=API_BASE=http://<mac>:5079 --dart-define=CAMERA_HOST=<mac> --dart-define=CAMERA_PORT=8091
import 'package:aerosentry/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const cameraHost = String.fromEnvironment('CAMERA_HOST', defaultValue: '');
const cameraPort = String.fromEnvironment('CAMERA_PORT', defaultValue: '8091');

Future<void> settle(WidgetTester t, [int seconds = 2]) async {
  await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, Duration(seconds: seconds + 20));
}

// Waits (without failing on a busy screen) until a finder matches or the time is up.
Future<void> waitFor(WidgetTester t, Finder f, {int seconds = 20}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  expect(f, findsWidgets, reason: 'timed out waiting for $f');
}

Future<void> typeInto(WidgetTester t, String key, String text) async {
  final f = find.byKey(Key(key));
  await t.ensureVisible(f);
  await t.enterText(f, text);
  await t.pump();
}

Future<void> tapText(WidgetTester t, String text, {bool last = false}) async {
  final f = find.text(text);
  await waitFor(t, f);
  final target = last ? f.last : f.first;
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('account, property, guard, camera, sign out and in', (t) async {
    final stamp = DateTime.now().millisecondsSinceEpoch % 1000000;
    final email = 'flutter$stamp@example.test';
    final guardEmail = 'guard$stamp@example.test';
    const pw = 'Passw0rd!x';

    await app.main();
    await t.pump();

    // ---- sign-in screen
    await waitFor(t, find.text('Sign in to protect your property'), seconds: 30);
    expect(find.text('Security Admin'), findsOneWidget);
    expect(find.text('Guard'), findsWidgets);

    // wrong password shows the server's message
    await typeInto(t, 'email', email);
    await typeInto(t, 'password', 'whatever1');
    await tapText(t, 'Sign In', last: true);
    await waitFor(t, find.text('Incorrect email or password. Check your details and try again.'));

    // ---- create the admin account
    await tapText(t, 'Create account');
    await waitFor(t, find.text('Create Account'));
    await typeInto(t, 'name', 'Flutter Admin');
    await typeInto(t, 'email', email);
    await typeInto(t, 'password', pw);
    await typeInto(t, 'confirm', 'different');
    await tapText(t, 'Create Account', last: true);
    await waitFor(t, find.text('The two passwords do not match.'));
    await typeInto(t, 'confirm', pw);
    await tapText(t, 'Create Account', last: true);

    // ---- onboarding: add the first property
    await waitFor(t, find.text('Add your first property'), seconds: 30);
    await tapText(t, 'Add Property');
    await waitFor(t, find.text('Property Details'));
    await typeInto(t, 'prop-name', 'Head Office');
    await typeInto(t, 'prop-address', '12 Test Street');
    await typeInto(t, 'prop-lat', '31.5');
    await tapText(t, 'Register and Continue');
    await waitFor(t, find.text('Enter both latitude and longitude, or leave both empty.'));
    await typeInto(t, 'prop-lon', '74.3');
    await tapText(t, 'Register and Continue');

    // ---- main app
    await waitFor(t, find.byKey(const Key('property-name')), seconds: 30);
    expect(find.text('Head Office'), findsWidgets);
    expect(find.text('12 Test Street'), findsOneWidget);
    expect(find.text('0 configured'), findsOneWidget);

    // ---- guards (Settings)
    await t.tap(find.byKey(const Key('open-settings')));
    await waitFor(t, find.text('Guard Management'));
    await tapText(t, 'Guard Management');
    await waitFor(t, find.text('No guards yet'));
    await tapText(t, 'Add Guard', last: true);
    await waitFor(t, find.text('Add Guard'));
    await typeInto(t, 'guard-name', 'Bilal Ahmed');
    await typeInto(t, 'guard-email', guardEmail);
    await typeInto(t, 'guard-password', 'short');
    await tapText(t, 'Add Guard', last: true);
    await waitFor(t, find.text('Password must be at least 8 characters.'));
    await typeInto(t, 'guard-password', pw);
    await tapText(t, 'Add Guard', last: true);
    await waitFor(t, find.text(guardEmail));
    expect(find.byKey(Key('status-$guardEmail')), findsOneWidget);
    expect((t.widget(find.byKey(Key('status-$guardEmail'))) as Text).data, 'Active');
    await t.tap(find.byKey(Key('menu-$guardEmail')));
    await settle(t);
    await tapText(t, 'Suspend');
    await waitFor(t, find.byWidgetPredicate((w) => w is Text && w.key == Key('status-$guardEmail') && w.data == 'Suspended'));

    // ---- back to the main tabs, then add a camera
    await t.pageBack(); await settle(t);
    await t.pageBack(); await settle(t);
    await tapText(t, 'Cameras', last: true);
    await waitFor(t, find.text('No cameras yet'));
    if (cameraHost.isNotEmpty) {
      await tapText(t, 'Add Camera', last: true);
      await waitFor(t, find.text('Camera type'));
      await typeInto(t, 'cam-name', 'Test camera');
      await typeInto(t, 'cam-ip', cameraHost);
      await typeInto(t, 'cam-port', cameraPort);
      await typeInto(t, 'cam-path', '/shot.jpg');
      await tapText(t, 'Test Stream');
      await waitFor(t, find.text('Connected'), seconds: 30);
      expect(find.text('Save Camera'), findsOneWidget);
      await tapText(t, 'Save Camera');
      await waitFor(t, find.text('Test camera'));
    }

    // ---- sign out, then sign in again as the admin
    await tapText(t, 'Overview', last: true);
    await t.tap(find.byKey(const Key('open-settings')));
    await waitFor(t, find.text('Sign Out'));
    await tapText(t, 'Sign Out', last: true);
    await tapText(t, 'Sign Out', last: true); // the confirmation dialog
    await waitFor(t, find.text('Sign in to protect your property'));
    await typeInto(t, 'email', email);
    await typeInto(t, 'password', pw);
    await tapText(t, 'Sign In', last: true);
    await waitFor(t, find.byKey(const Key('property-name')), seconds: 30);
    expect(find.text('Head Office'), findsWidgets);
  });
}
