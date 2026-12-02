import 'package:dance/app/providers.dart';
import 'package:dance/core/config/app_config.dart';
import 'package:dance/core/config/brand.dart';
import 'package:dance/core/settings/app_settings.dart';
import 'package:dance/core/ui/theme_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

Future<ProviderContainer> _container({
  AppBrand brand = AppBrand.darky,
  Map<String, Object> stored = const {},
}) async {
  SharedPreferences.setMockInitialValues(stored);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appConfigProvider.overrideWithValue(_config(brand)),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('Darky shows points by default with the default category', () async {
    final container = await _container(brand: AppBrand.darky);

    expect(
      container.read(appSettingsProvider),
      const AppSettings(
        showPoints: true,
        pointsCategory: AppSettings.darkyDefaultCategory,
      ),
    );
  });

  test('Virage hides points by default', () async {
    final container = await _container(brand: AppBrand.virage);

    final settings = container.read(appSettingsProvider);
    expect(settings.showPoints, isFalse);
    expect(settings.pointsCategory, AppSettings.defaultCategory);
  });

  test('restores saved values', () async {
    final container = await _container(
      brand: AppBrand.virage,
      stored: {'show_points': true, 'points_category': 'мерч'},
    );

    final settings = container.read(appSettingsProvider);
    expect(settings.showPoints, isTrue);
    expect(settings.pointsCategory, 'мерч');
  });

  test('empty stored category falls back to the default', () async {
    final container = await _container(stored: {'points_category': '   '});

    expect(
      container.read(appSettingsProvider).pointsCategory,
      AppSettings.darkyDefaultCategory,
    );
  });

  test('save trims the category, persists it and updates the state', () async {
    final container = await _container(brand: AppBrand.virage);
    final prefs = container.read(sharedPreferencesProvider);

    await container
        .read(appSettingsProvider.notifier)
        .save(showPoints: true, pointsCategory: '  мерч  ');

    expect(
      container.read(appSettingsProvider),
      const AppSettings(showPoints: true, pointsCategory: 'мерч'),
    );
    expect(prefs.getBool('show_points'), isTrue);
    expect(prefs.getString('points_category'), 'мерч');
  });

  test('save resets an empty category to the default', () async {
    final container = await _container(
      stored: {'show_points': true, 'points_category': 'мерч'},
    );
    final prefs = container.read(sharedPreferencesProvider);

    await container
        .read(appSettingsProvider.notifier)
        .save(showPoints: true, pointsCategory: '   ');

    expect(
      container.read(appSettingsProvider),
      const AppSettings(
        showPoints: true,
        pointsCategory: AppSettings.darkyDefaultCategory,
      ),
    );
    expect(
      prefs.getString('points_category'),
      AppSettings.darkyDefaultCategory,
    );
  });
}
