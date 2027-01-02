# Бренды и сборка

В проекте два Android-бренда с разными applicationId, поэтому оба приложения
можно установить на одно устройство одновременно.

| Алиас | Application ID | URL | Имя (en / ru) | Заголовок окна |
|---|---|---|---|---|
| Darky / Дарки | `ru.impulsecrm.darky` | `https://4621c03198bd6735334088.impulsemini.ru` | D'arky / Дарки | D'arky |
| Virage / Вираж / Хало | `ru.impulsecrm.virage` | `https://viragestudiogmailcom.impulsecrm.ru` | Virage / Вираж | Вираж \| ХАЛО |

Имя приложения берётся из Android-ресурсов и зависит от языка системы:
`values/strings.xml` и `values-ru/strings.xml`. Virage использует собственные
иконки, adaptive icon, splash и локальные строки в
`app/android/app/src/virage/res`.

## Команды

```powershell
# Оба бренда параллельно: release APK и AAB
.\tools\build-both-parallel.ps1

# Текущий бренд D'arky
.\tools\build-brand.ps1 -Brand darky

# Virage / ХАЛО
.\tools\build-brand.ps1 -Brand virage
```

Для быстрой локальной итерации обеих версий с установкой по wireless debugging:

```powershell
.\tools\build-install-both.ps1
```

Скрипт находит телефоны с включённой беспроводной отладкой через `adb` mDNS,
пересобирает release APK Darky и Virage в уже прогретых изолированных
worker'ах (без AAB и загрузки на Яндекс Диск), затем заново сканирует сеть и
показывает меню установки. `Enter` выбирает последний телефон из показанного
списка; `-Device '<instance|serial|ip:port>'` позволяет выбрать его без меню.
Телефон должен быть ранее сопряжён с этим компьютером и находиться с ним в
одной сети. Собирается закоммиченный `HEAD`, поэтому изменения `app/` нужно
сначала закоммитить.

Скрипт принимает алиасы `darky`, `дарки`, `virage`, `вираж`, `halo`, `хало`.
Команды «собери под дарки» и «собери под хало» означают запуск соответствующего
алиаса.

Артефакты не перезаписывают друг друга:

```text
dist/darky/Darky-1.6.7-30.apk
dist/darky/Darky-1.6.7-30.aab
dist/virage/Virage-1.6.7-30.apk
dist/virage/Virage-1.6.7-30.aab
```

Внутри `app/build` Flutter также использует разные имена:
`app-darky-release.apk` и `app-virage-release.apk`.

## Как добавить ещё один бренд

1. Добавить значение в `AppBrand` (`app/lib/core/config/brand.dart`): алиас,
   URL, имена, заголовок, applicationId.
2. Добавить product flavor в `app/android/app/build.gradle.kts`.
3. Добавить ресурсы `src/<flavor>/res/values/strings.xml` и
   `values-ru/strings.xml`.
4. Положить иконки и adaptive icon в `src/<flavor>/res`.
5. Добавить алиас в `tools/build-brand.ps1`.

## Автозагрузка APK на Яндекс Диск

После успешной сборки `tools/build-brand.ps1` автоматически:

1. удаляет старые APK из папки бренда;
2. загружает новый APK;
3. проверяет MD5 загруженного файла.

Папки:

- Darky — `disk:/darky app` — <https://yadi.sk/d/NC--D_rVet12WQ>
- Virage — `disk:/virage app` — <https://yadi.sk/d/9e6NXZGCrLPHAg>

Токен не хранится в репозитории. Скрипт читает его из `YANDEX_DISK_TOKEN`
или из `%USERPROFILE%\.darky\yandex-disk-token`. AAB на Яндекс Диск не
загружается.

## iOS

Для iOS каждый бренд собирается отдельным IPA через
`tools/ios-build-brand.sh`:

```bash
./tools/ios-build-brand.sh darky
./tools/ios-build-brand.sh virage
```

Bundle ID: `ru.impulsecrm.darky` и `ru.impulsecrm.virage`.
Имя приложения локализуется через `en.lproj`/`ru.lproj/InfoPlist.strings`:
D'arky/Дарки и Virage/Вираж. Иконки — `AppIcon` и `AppIcon-Virage`.
Готовые файлы: `dist/ios/Darky-<version>.ipa` и
`dist/ios/Virage-<version>.ipa`.

Оба iOS-workflow в Codemagic (`ios-darky`, `ios-virage`) загружают IPA в
App Store Connect для TestFlight. Записи: Darky — Apple ID 6844405213, SKU
`darky1`; Virage — Apple ID 6855439090, SKU `virage1`. На ревью в App Store
сборки не отправляются.
