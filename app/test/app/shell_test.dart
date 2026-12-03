import 'package:dance/app/shell.dart';
import 'package:dance/app/shell_tabs.dart';
import 'package:dance/core/settings/app_settings.dart';
import 'package:dance/core/ui/theme.dart';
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
  '/schedule',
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
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('enabled points show a primary row and a points row', (
    tester,
  ) async {
    await _pumpShell(tester);

    expect(find.byKey(const ValueKey('bottom-tabs-primary')), findsOneWidget);
    expect(find.byKey(const ValueKey('bottom-tabs-points')), findsOneWidget);
    expect(find.text('Баллы'), findsOneWidget);
    expect(find.text('Товары за баллы'), findsOneWidget);
    expect(find.text('Записи'), findsOneWidget);
    expect(find.text('page-$bonusesBranchIndex'), findsOneWidget);
  });

  testWidgets('hiding points removes the second row and leaves purchases', (
    tester,
  ) async {
    final settings = await _pumpShell(tester);

    settings.setShowPoints(false);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('bottom-tabs-primary')), findsOneWidget);
    expect(find.byKey(const ValueKey('bottom-tabs-points')), findsNothing);
    expect(find.text('Баллы'), findsNothing);
    expect(find.text('Товары за баллы'), findsNothing);
    expect(find.text('Записи'), findsOneWidget);
    expect(find.text('page-$purchasesBranchIndex'), findsOneWidget);
  });

  testWidgets('bookings remains reachable from the primary row', (tester) async {
    final settings = await _pumpShell(tester);

    settings.setShowPoints(false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записи'));
    await tester.pumpAndSettle();

    expect(find.text('page-$bookingsBranchIndex'), findsOneWidget);
    expect(find.byKey(const ValueKey('bottom-tabs-points')), findsNothing);
  });
}
