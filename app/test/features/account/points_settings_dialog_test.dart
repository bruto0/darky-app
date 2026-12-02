import 'package:dance/app/providers.dart';
import 'package:dance/core/config/app_config.dart';
import 'package:dance/core/config/brand.dart';
import 'package:dance/core/settings/app_settings.dart';
import 'package:dance/core/ui/theme.dart';
import 'package:dance/core/ui/theme_controller.dart';
import 'package:dance/features/account/points_settings_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppConfig _config(AppBrand brand) {
  return AppConfig(
    baseUrl: brand.baseUrl,
    widgetId: brand.widgetId,
    branchId: 1,
    branchTimezoneOffsetMinutes: 420,
    defaultChromeMajor: 156,
    appVersion: '1.0.0',
    brand: brand,
  );
}

Future<void> _pumpHarness(
  WidgetTester tester, {
  Map<String, Object> stored = const {},
  AppBrand brand = AppBrand.darky,
}) async {
  SharedPreferences.setMockInitialValues(stored);
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appConfigProvider.overrideWithValue(_config(brand)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showPointsSettingsDialog(context),
                child: const Text('Открыть баллы'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('Открыть баллы'));
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
}

Finder _switchFinder() =>
    find.byKey(const ValueKey('points-settings-show-switch'));

Finder _categoryFinder() =>
    find.byKey(const ValueKey('points-settings-category-field'));

void main() {
  testWidgets('dialog opens with the saved switch and category', (
    tester,
  ) async {
    await _pumpHarness(
      tester,
      stored: {'show_points': true, 'points_category': 'мерч'},
    );

    expect(find.text('Баллы и товары'), findsOneWidget);
    expect(find.text('Показывать баллы'), findsOneWidget);
    expect(tester.widget<Switch>(_switchFinder()).value, isTrue);
    expect(_categoryFinder(), findsOneWidget);
    expect(
      tester.widget<TextField>(_categoryFinder()).controller?.text,
      'мерч',
    );
    expect(find.text('Сохранить'), findsOneWidget);
    expect(find.text('Отмена'), findsOneWidget);
  });

  testWidgets('category field follows the switch', (tester) async {
    await _pumpHarness(tester, stored: {'show_points': true});

    expect(_categoryFinder(), findsOneWidget);

    await tester.tap(_switchFinder());
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(_switchFinder()).value, isFalse);
    expect(_categoryFinder(), findsNothing);

    await tester.tap(_switchFinder());
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(_switchFinder()).value, isTrue);
    expect(_categoryFinder(), findsOneWidget);
  });

  testWidgets('cancel keeps the saved settings unchanged', (tester) async {
    await _pumpHarness(
      tester,
      stored: {'show_points': true, 'points_category': 'мерч'},
    );
    final container = _container(tester);

    await tester.enterText(_categoryFinder(), 'книги');
    await tester.tap(_switchFinder());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();

    expect(find.text('Показывать баллы'), findsNothing);
    expect(
      container.read(appSettingsProvider),
      const AppSettings(showPoints: true, pointsCategory: 'мерч'),
    );
    final prefs = container.read(sharedPreferencesProvider);
    expect(prefs.getBool('show_points'), isTrue);
    expect(prefs.getString('points_category'), 'мерч');
  });

  testWidgets('save stores trimmed values and closes the dialog', (
    tester,
  ) async {
    await _pumpHarness(tester, stored: {'show_points': true});
    final container = _container(tester);

    await tester.enterText(_categoryFinder(), '  книги  ');
    await tester.tap(_switchFinder());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    expect(find.text('Показывать баллы'), findsNothing);
    expect(
      container.read(appSettingsProvider),
      const AppSettings(showPoints: false, pointsCategory: 'книги'),
    );
    final prefs = container.read(sharedPreferencesProvider);
    expect(prefs.getBool('show_points'), isFalse);
    expect(prefs.getString('points_category'), 'книги');
  });

  testWidgets('saving an empty category resets it to the default', (
    tester,
  ) async {
    await _pumpHarness(
      tester,
      stored: {'show_points': true, 'points_category': 'мерч'},
    );
    final container = _container(tester);

    await tester.enterText(_categoryFinder(), '   ');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    expect(
      container.read(appSettingsProvider).pointsCategory,
      AppSettings.darkyDefaultCategory,
    );
    final prefs = container.read(sharedPreferencesProvider);
    expect(
      prefs.getString('points_category'),
      AppSettings.darkyDefaultCategory,
    );
  });
}
