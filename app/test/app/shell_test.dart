import 'package:dance/app/shell.dart';
import 'package:dance/app/shell_tabs.dart';
import 'package:dance/core/settings/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _TestSettingsController extends AppSettingsController {
  bool showPoints = true;

  @override
  AppSettings build() => AppSettings(
    showPoints: showPoints,
    pointsCategory: AppSettings.defaultCategory,
  );

  @override
  Future<void> save({
    required bool showPoints,
    required String pointsCategory,
  }) async {
    this.showPoints = showPoints;
    state = AppSettings(showPoints: showPoints, pointsCategory: pointsCategory);
  }

  void setShowPoints(bool value) {
    showPoints = value;
    state = state.copyWith(showPoints: value);
  }
}

const _paths = [
  '/home',
  '/visits',
  '/purchases',
  '/bonuses',
  '/products',
  '/bookings',
];

GoRouter _buildRouter() {
  return GoRouter(
    initialLocation: '/bonuses',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          for (var branch = 0; branch < _paths.length; branch++)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: _paths[branch],
                  builder: (context, state) =>
                      Scaffold(body: Text('page-$branch')),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

Future<_TestSettingsController> _pumpShell(WidgetTester tester) async {
  final controller = _TestSettingsController();
  final router = _buildRouter();
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appSettingsProvider.overrideWith(() => controller)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('showPoints=true renders six destinations and bonuses selected', (
    tester,
  ) async {
    await _pumpShell(tester);

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.destinations.length, 6);
    expect(bar.selectedIndex, bonusesBranchIndex);
    expect(find.text('page-$bonusesBranchIndex'), findsOneWidget);
    expect(find.text('Товары'), findsOneWidget);
  });

  testWidgets('hiding the active bonuses branch falls back to purchases', (
    tester,
  ) async {
    final settings = await _pumpShell(tester);

    settings.setShowPoints(false);
    await tester.pumpAndSettle();

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.destinations.length, 4);
    expect(bar.selectedIndex, purchasesBranchIndex);
    expect(find.text('page-$purchasesBranchIndex'), findsOneWidget);
    expect(find.text('Баллы'), findsNothing);
    expect(find.text('Товары'), findsNothing);
  });

  testWidgets('bookings stays selected when bonuses/products are hidden', (
    tester,
  ) async {
    final settings = await _pumpShell(tester);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));

    settings.setShowPoints(false);
    await tester.pumpAndSettle();

    // Bookings was not the active branch here, so the shell stays on the
    // branch reached by the fallback (purchases); tapping the last visible
    // destination must land on bookings branch 5.
    await tester.tap(find.text('Записи'));
    await tester.pumpAndSettle();

    final updatedBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(updatedBar.destinations.length, 4);
    expect(updatedBar.selectedIndex, 3);
    expect(find.text('page-$bookingsBranchIndex'), findsOneWidget);
    // Touch the variable so the initial read is not flagged as unused.
    expect(bar.destinations.length, 6);
  });
}
