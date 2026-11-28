import 'package:dance/core/config/app_config.dart';
import 'package:dance/core/config/brand.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps operator aliases to brands', () {
    expect(AppBrand.fromEnvironment('darky'), AppBrand.darky);
    expect(AppBrand.fromEnvironment('дарки'), AppBrand.darky);
    expect(AppBrand.fromEnvironment('virage'), AppBrand.virage);
    expect(AppBrand.fromEnvironment('вираж'), AppBrand.virage);
    expect(AppBrand.fromEnvironment('halo'), AppBrand.virage);
    expect(AppBrand.fromEnvironment('хало'), AppBrand.virage);
  });

  test('Virage has its own URL, title and localized app name', () {
    const brand = AppBrand.virage;

    expect(brand.baseUrl, 'https://viragestudiogmailcom.impulsecrm.ru');
    expect(brand.windowTitle, 'Вираж | ХАЛО');
    expect(brand.appNameForLanguage('ru-RU'), 'Вираж');
    expect(brand.appNameForLanguage('en-US'), 'Virage');
    expect(brand.applicationId, 'ru.impulsecrm.virage');
    expect(brand.widgetId, 3);
    expect(AppBrand.darky.widgetId, 2);
  });

  test('default config keeps the Darky alias', () {
    expect(AppConfig.defaults.brand, AppBrand.darky);
    expect(AppConfig.defaults.baseUrl, AppBrand.darky.baseUrl);
  });
}
