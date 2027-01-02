# Локальная сборка D'arky на macOS

Эта инструкция покрывает iOS-сборку на Mac. Android-сборка на macOS не
настроена: `codemagic.yaml` и Podfile относятся только к iOS.

## Требования

- macOS с Xcode (проект проверялся под iOS 15.0; используйте актуальный Xcode).
- Flutter `3.50.0` и Dart `3.14.0`.
- CocoaPods (`sudo gem install cocoapods`).
- Apple Developer team с bundle ID `ru.impulsecrm.darky` и/или
  `ru.impulsecrm.virage` — для установки на устройство или сборки IPA. Для
  запуска в симуляторе Apple-подпись не нужна.

## Первичная настройка

```bash
cd app
flutter pub get
cd ios
pod install --repo-update
cd ..
```

После `pod install` всегда открывайте **workspace**, а не `.xcodeproj`:

```bash
open ios/Runner.xcworkspace
```

Или одной командой:

```bash
./tools/ios-setup.sh
```

## Подпись в Xcode

1. Откройте `Runner.xcworkspace`.
2. Выберите target **Runner** → **Signing & Capabilities**.
3. Укажите свою **Team**.
4. Bundle Identifier задаётся брендом через `Brand.xcconfig`
   (`ru.impulsecrm.darky` или `ru.impulsecrm.virage`); не меняйте его вручную
   без соответствующего профиля.
5. Для локальной сборки включите **Automatically manage signing**.

Сертификат и provisioning profile должны соответствовать bundle ID и Team.
Если используется ручная подпись, установите `.p12` в связку ключей macOS и
`.mobileprovision` в `~/Library/MobileDevice/Provisioning Profiles`, затем
выберите профиль в Xcode.

Keychain Sharing уже добавлен в `Runner/Runner.entitlements` — он нужен
`flutter_secure_storage` для хранения сессии. В Apple Developer у App ID
`ru.impulsecrm.darky` и `ru.impulsecrm.virage` должна быть включена capability
**Keychain Sharing**; без неё provisioning profile не совпадёт с entitlements,
и сборка на устройство завершится ошибкой подписи.

## Запуск и сборка

```bash
# Debug на подключённом iPhone
cd app
flutter run -d <device-id>

# Release IPA для выбранного бренда
./tools/ios-build-brand.sh darky
./tools/ios-build-brand.sh virage
```

Либо вручную, предварительно выбрав бренд:
`Brand.xcconfig` + `InfoPlist.strings` меняются скриптом. Прямой
`flutter build ipa --release` собирает тот бренд, который сейчас записан в
`app/ios/Brand.xcconfig` (по умолчанию Darky).

IPA появится в `app/build/ios/ipa/`, копия — в
`dist/ios/Darky-<version>.ipa` или `dist/ios/Virage-<version>.ipa`.

## Проверка без подписи

Для проверки компиляции можно собрать unsigned-артефакт:

```bash
flutter build ios --release --no-codesign
```

Такой `.app` нельзя установить на iPhone как обычный IPA; для устройства нужна
подпись.

## Codemagic

В репозитории есть [codemagic.yaml](../codemagic.yaml) с ручными workflow:

- `ios-darky` — подписанный IPA для `ru.impulsecrm.darky`;
- `ios-virage` — подписанный IPA для `ru.impulsecrm.virage`.

Оба workflow собирают IPA, загружают его в App Store Connect для TestFlight
через интеграцию `Nikita` и не отправляют сборку на ревью в App Store.
Workflow `ios-checks` запускает `flutter analyze` и тесты на push/pull request.
Перед настройкой подписи каждый workflow выбирает бренд через
`./tools/ios-build-brand.sh <brand> --prepare`: `xcode-project use-profiles`
определяет bundle ID по `Brand.xcconfig`, поэтому к этому моменту он уже
должен соответствовать собираемому приложению.
Для ручных workflow нужны загруженные в Codemagic:

- App Store distribution `.p12`;
- App Store provisioning profiles для `ru.impulsecrm.darky` и
  `ru.impulsecrm.virage`.

Записи приложений в App Store Connect:

| Бренд | Bundle ID | Apple ID | SKU |
|---|---|---|---|
| Darky | `ru.impulsecrm.darky` | 6844405213 | `darky1` |
| Virage | `ru.impulsecrm.virage` | 6855439090 | `virage1` |

## Частые проблемы

| Симптом | Что проверить |
|---|---|
| `No Podfile found` | Убедитесь, что `app/ios/Podfile` существует и выполнен `pod install`. |
| `No such module` / плагин не найден | Откройте `Runner.xcworkspace`, а не `Runner.xcodeproj`; повторите `pod install`. |
| Ошибка подписи | Team, bundle ID (`ru.impulsecrm.darky`/`ru.impulsecrm.virage`), срок действия профиля и соответствие сертификата. |
| Изменения Podfile не применяются | `cd app/ios && pod install`, затем Clean Build Folder в Xcode. |
| `flutter_secure_storage` не сохраняет сессию | Проверьте, что target использует `Runner/Runner.entitlements` и Keychain Sharing включён. |

`Podfile.lock` и папка `Pods/` появляются после первого `pod install`.
`Pods/` не коммитится; `Podfile.lock` рекомендуется закоммитить после
проверенной сборки, чтобы зафиксировать версии pod-зависимостей.
