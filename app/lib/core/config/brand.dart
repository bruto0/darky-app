/// White-label configuration for the D'arky client.
///
/// The build defines `BRAND` (for example `--dart-define=BRAND=virage`).
/// Android product flavors use the same two aliases; the aliases are also
/// accepted by the operator-facing build commands.
enum AppBrand {
  darky(
    alias: 'Darky',
    appNameEn: "D'arky",
    appNameRu: 'Дарки',
    studioName: "D'arky Dance",
    windowTitle: "D'arky",
    baseUrl: 'https://4621c03198bd6735334088.impulsemini.ru',
    widgetId: 2,
    applicationId: 'ru.impulsecrm.darky',
  ),
  virage(
    alias: 'Virage',
    appNameEn: 'Virage',
    appNameRu: 'Вираж',
    studioName: 'Virage Dance Studio',
    windowTitle: 'Вираж | ХАЛО',
    baseUrl: 'https://viragestudiogmailcom.impulsecrm.ru',
    widgetId: 3,
    applicationId: 'ru.impulsecrm.virage',
  );

  const AppBrand({
    required this.alias,
    required this.appNameEn,
    required this.appNameRu,
    required this.studioName,
    required this.windowTitle,
    required this.baseUrl,
    required this.widgetId,
    required this.applicationId,
  });

  final String alias;
  final String appNameEn;
  final String appNameRu;
  final String studioName;
  final String windowTitle;
  final String baseUrl;
  final int widgetId;
  final String applicationId;

  String appNameForLanguage(String languageCode) {
    return languageCode.toLowerCase().startsWith('ru')
        ? appNameRu
        : appNameEn;
  }

  static const String _configured =
      String.fromEnvironment('BRAND', defaultValue: 'darky');

  static AppBrand fromEnvironment([String value = _configured]) {
    return switch (value.trim().toLowerCase()) {
      'virage' || 'вираж' || 'halo' || 'хало' => AppBrand.virage,
      _ => AppBrand.darky,
    };
  }

  static AppBrand get current => fromEnvironment();
}
