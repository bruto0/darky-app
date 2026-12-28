# Релизная сборка D'arky

## APK

```powershell
. .\tools\env.ps1
.\tools\build-both-parallel.ps1
```

Скрипт параллельно собирает Darky и Virage из чистого `app/` в `HEAD`.
Результат: `dist/darky/Darky-1.6.7-30.apk`, `dist/darky/Darky-1.6.7-30.aab` и
`dist/virage/Virage-1.6.7-30.apk`, `dist/virage/Virage-1.6.7-30.aab`
(universal APK, `ru.impulsecrm.darky` и `ru.impulsecrm.virage`, version
`1.6.7+30`, targetSdk 35, minSdk 34). Для сборки одного бренда остаётся
`.\tools\build-brand.ps1 -Brand darky` или `-Brand virage`.

**Перед релизной сборкой** увеличьте `version` в `app/pubspec.yaml` и синхронизируйте
`appVersion` в `app/lib/core/config/app_config.dart` и версию в документации.
Номер не поднимается автоматически: сборка с прежним `version` получит прежний
`versionCode`.

Для быстрой установки обеих версий на телефон по wireless debugging используйте
`.\tools\build-install-both.ps1`. Он собирает только APK из `HEAD` во временных
worktree с сохранёнными Gradle-кэшами, не собирает AAB и не загружает файлы на
Яндекс Диск. После сборки скрипт заново находит телефоны через `adb` mDNS и
предлагает выбрать один из видимых; `Enter` выбирает последний в списке.
Повторная установка выполняется через `adb install -r`, данные приложений
сохраняются. См. подробности в [BRANDS.md](BRANDS.md).

## Подпись

Release подписывается ключом из `app/android/key.properties` (файл в
`.gitignore`, в репозиторий не попадает). Сам keystore лежит **вне workspace**:

- keystore: `J:\__git__\android-keys\darky-release.jks`
- alias: `darky`
- пароль и параметры: `J:\__git__\android-keys\credentials.txt` (не коммитить)
- SHA-256 сертификата: `99b87f636bf8268570c324c8b08a066dcffbcb018ef0b334756067129fa5f021`

`app/android/app/build.gradle.kts` читает `key.properties`; если файла нет,
release собирается с debug-подписью (для локальной проверки, не для публикации).
Перед публикацией keystore и пароль нужно хранить в защищённом месте и сделать
резервную копию: без него обновления приложения невозможны.

Проверка подписи:

```powershell
& "$env:ANDROID_HOME\build-tools\<version>\apksigner.bat" verify --print-certs `
  app\build\app\outputs\flutter-apk\app-release.apk
```

## Что внутри

Нативный вход, профиль/абонементы, заморозка через кабинет клуба, QR, темы,
расписание, посещения, покупки, записи. WebView в auth отсутствует.

## Проверка на HONOR (20.11.2026)

- Устройство: **HONOR BVL-AN16**, Android 17.
- Android release `1.6.1+24` установлен через wireless adb:
  `versionName=1.6.1`, `versionCode=24`.
- Android release `1.6.2+25` (minSdk 34) собран и проверен на
  AVD Android 14 (API 34), установлен на HONOR:
  `versionName=1.6.2`, `versionCode=25`.
- APK автоматически загружаются в папки брендов на Яндекс Диске после
  успешной сборки (`tools/build-brand.ps1`).
- iOS: конфигурация для отдельных IPA `Darky-1.5.0-22.ipa` и
  `Virage-1.5.0-22.ipa`; bundle ID `ru.impulsecrm.darky` и
  `ru.impulsecrm.virage`. Сами IPA собираются на Mac/Codemagic.
- Android-сборки обоих брендов — через `tools/build-both-parallel.ps1`;
  iOS — через `tools/ios-build-brand.sh`; см. [BRANDS.md](BRANDS.md).
- Приложение запускается на экране нативного входа; телефон подставился
  Android Password Manager (autofill).
- Release использует `FLAG_SECURE`, поэтому системные скриншоты экрана
  приложения заблокированы.
