// Drives the Laser grid · live screen on a device against a REAL backend that has an admin account with one laser grid
// (4 x 4 beams, drone corner TopLeft) and one drone on it:
//
//   flutter test integration_test/laser_test.dart -d <device> --dart-define=API_BASE=http://<mac>:5079 \
//     --dart-define=EMAIL=apptest@aerosentry.test --dart-define=PASSWORD=AppTest123!
//
// It taps cell (2,1): the screen must show "cell (2,1)" and the drone must fly into that cell. Then it clears.
import 'package:aerosentry/core/theme.dart';
import 'package:aerosentry/data/alert_live.dart';
import 'package:aerosentry/data/network_layer.dart';
import 'package:aerosentry/domain/user.dart';
import 'package:aerosentry/presentation/perimeter/laser_live_screen.dart';
import 'package:aerosentry/presentation/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const email = String.fromEnvironment('EMAIL');
const password = String.fromEnvironment('PASSWORD');

Future<void> waitFor(WidgetTester t, Finder f, {int seconds = 20}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  expect(f, findsWidgets, reason: 'timed out waiting for $f');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tap a cell: the intruder is in that cell and the drone flies there', (t) async {
    await NetworkLayer.instance.setServerUrl(const String.fromEnvironment('API_BASE'));
    await Session.signIn(email, password, UserRole.admin);
    AlertLive.instance.start();
    final grids = await Session.container.perimeter.grids(Session.property!);
    expect(grids, isNotEmpty);

    await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: LaserLiveScreen(grids: grids)));
    await waitFor(t, find.byKey(const Key('laser-grid')));
    await waitFor(t, find.text('Clear'));

    // cell (2,1) with the drone corner top-left: drawing cell 2 across, 1 down
    final grid = find.byKey(const Key('laser-grid'));
    await t.ensureVisible(grid);
    await t.pumpAndSettle();
    final box = t.getRect(grid);
    final scale = box.width / (44 * 2 + 5 * 64);
    await t.tapAt(box.topLeft + Offset((44 + 2.5 * 64) * scale, (44 + 1.5 * 64) * scale));
    await waitFor(t, find.text('cell (2,1)'));
    await waitFor(t, find.textContaining('Over cell (2,1)'), seconds: 30); // pushed by the server as the drone flies
    await t.pump(const Duration(seconds: 6)); // time for a screenshot

    // one beam: tap beam x0 (drawing beam 0) -> only that column is cut
    await t.ensureVisible(find.text('Clear all beams'));
    await t.tap(find.text('Clear all beams'));
    await waitFor(t, find.text('Clear'));
    await t.ensureVisible(grid);
    await t.pumpAndSettle();
    final again = t.getRect(grid);
    await t.tapAt(again.topLeft + Offset((44 + 64) * scale, (44 + 4.5 * 64) * scale));
    await waitFor(t, find.text('column x0 (no row yet)'));
    await t.pump(const Duration(seconds: 4)); // time for a screenshot
    await t.ensureVisible(find.text('Clear all beams'));
    await t.tap(find.text('Clear all beams'));
    await waitFor(t, find.text('Clear'));
    AlertLive.instance.stop();
  });
}
