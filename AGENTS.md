# AGENTS.md — рабочая память проекта

## Стенды и их имена

Пользователь называет стенды короткими именами — использовать соответствующий адрес:

| Имя | Адрес | Что это | Режим работы |
|---|---|---|---|
| **демо** | `https://demo.impulsecrm.ru` | демонстрационный стенд impulseCRM | можно создавать и менять тестовые данные |
| **дарки** | `https://4621c03198bd6735334088.impulsemini.ru` | рабочий тенант D'arky Dance, клиентский виджет `/widget/2` | боевой контур: только чтение, изменения — лишь с явного разрешения |
| **хало** | `https://viragestudiogmailcom.impulsecrm.ru` | тенант impulseCRM (Vira Studio); ЛК клиента — `widget/3`, `widget/2` — Wazzup-мессенджер; расписание — через `widget_client_mobile/schedule` (виджет расписания не входит в тариф), см. `docs/mobile-auth/virage-widget.md` | уточнить; по умолчанию только чтение |

Пример: «проверь на дарки» → `https://4621c03198bd6735334088.impulsemini.ru`;
«создай на демо» → `https://demo.impulsecrm.ru`; «посмотри на хало» →
`https://viragestudiogmailcom.impulsecrm.ru`.

API-ключи, пароли и клиентские `secret` в репозитории не хранятся — передаются в запросе.

## Документация

- `docs/mobile-auth/` — авторизация и виджет-API: `widget-auth.md` (§11 периметр),
  `products.md` (каталог товаров), `findings.json` (факты и уязвимости);
- `docs/impulsecrm-api/` — документированный API (23 сущности, 109 операций);
- `tools/widget-client-report.py` — отчёт по абонементам и посещениям клиента:
  URL CRM или алиас (`darky`/`virage`/`halo`) + телефон (или `client_id` с
  `--secret`/`WIDGET_SECRET`), период `--period 3w/6m/1y` (по умолчанию `3m`);
- `tools/widget-schedule.py` — расписание занятий (только чтение; на Virage — через
  `widget_client_mobile/schedule`, см. `docs/mobile-auth/virage-widget.md`);
- `tools/widget-client-search.cmd` — клиенты по телефону, `client_id` (нужен `secret`) или
  префиксу `socialPage`; первый аргумент — URL или алиас `darky`/`virage`/`halo` (только
  чтение; `id`, ФИО, статус, депозит, бонусы, RFM, LTV, теги, возраст, визиты за период
  `3w/6m/1y`, по умолчанию `3m`; для `socialPage` — ещё и `secret`, скрыть: `--no-secret`).

## Версии и релизные сборки

- Перед каждой релизной сборкой поднимать `version` в `app/pubspec.yaml`: увеличивать
  patch-часть `versionName` и минимум на 1 — build number после `+`. Синхронизировать
  `appVersion` в `app/lib/core/config/app_config.dart` и версии в `README.md`,
  `RELEASE.md`, `BRANDS.md`.
- Номер версии не увеличивается автоматически ни коммитом, ни сборкой. Без явного
  повышения `version` APK/AAB получат прежний `versionCode` и не будут считаться
  обновлением в магазинах.
- Release APK и AAB обоих брендов собирать параллельно:
  `.\tools\build-both-parallel.ps1`. Скрипт собирает закоммиченный `HEAD`, поэтому
  изменения `app/` и версии должны быть закоммичены до запуска. После сборки проверить
  `versionName`/`versionCode` обоих APK через `aapt`; при необходимости установить на HONOR.
