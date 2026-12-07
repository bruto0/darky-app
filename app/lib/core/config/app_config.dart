import 'brand.dart';

/// Static configuration for the selected client brand.
///
/// Secrets never live here: `client_id` and `secret` arrive at runtime from
/// the widget login and are stored in the platform keystore.
class AppConfig {
  const AppConfig({
    required this.baseUrl,
    required this.widgetId,
    required this.branchId,
    required this.branchTimezoneOffsetMinutes,
    required this.defaultChromeMajor,
    required this.appVersion,
    this.brand = AppBrand.darky,
  });

  static const AppConfig defaults = AppConfig(
    baseUrl: 'https://4621c03198bd6735334088.impulsemini.ru',
    widgetId: 2,
    branchId: 1,
    branchTimezoneOffsetMinutes: 420,
    defaultChromeMajor: 156,
    appVersion: '1.6.0',
  );

  /// Resolves the brand selected by `--dart-define=BRAND=...`.
  static AppConfig forCurrentBrand() {
    final brand = AppBrand.current;
    return AppConfig(
      baseUrl: brand.baseUrl,
      widgetId: brand.widgetId,
      branchId: 1,
      branchTimezoneOffsetMinutes: 420,
      defaultChromeMajor: 156,
      appVersion: defaults.appVersion,
      brand: brand,
    );
  }

  final String baseUrl;
  final int widgetId;
  final int branchId;
  final int branchTimezoneOffsetMinutes;

  /// Fallback only: the real major is read from the installed Chrome, then
  /// from the system WebView.
  final int defaultChromeMajor;
  final String appVersion;
  final AppBrand brand;

  String get origin => Uri.parse(baseUrl).origin;
  String get referer => '$baseUrl/widget/$widgetId';
  String get widgetPath => '/widget/$widgetId';
  String get apiBasePath => '/api/public';

  Uri apiUri(String path) => Uri.parse('$baseUrl$apiBasePath/$path');
}
