# Virage `/widget/3`: отличия от ЛК D'arky и как получать расписание

Дата проверки: **2026-11-28**, только чтение. Контуры:

| Имя | Адрес | Виджет ЛК | Клиент для сверки |
|---|---|---|---|
| **Virage** («хало») | `https://viragestudiogmailcom.impulsecrm.ru` | `/widget/3` (type 2) | id `5024` |
| **D'arky** («дарки») | `https://4621c03198bd6735334088.impulsemini.ru` | `/widget/2` (type 2) | id `241` |

Связанные документы: [widget-auth.md](widget-auth.md) — протокол виджета и периметр,
[products.md](products.md) — каталог товаров, [findings.json](findings.json) — машиночитаемые
факты. Инструмент: [`tools/widget-schedule.py`](../../tools/widget-schedule.py) — печать
расписания без логина.

> **TL;DR.**
> 1. `/widget/3` — это **тот же личный кабинет клиента** (type 2), что `/widget/2` у D'arky:
>    та же авторизация (`phone_info` → `check_password` → `search` → `client_id` + `secret`),
>    то же кодирование телефона и та же обфускация ответов. Схемы ответов совпадают там,
>    где их удалось сравнить (`visits`, `deposits`, `all_levels`, `search`, элементы
>    расписания).
> 2. Единственное **жёсткое** отличие на уровне API: у Virage **не включён виджет
>    расписания** (тариф). `widget_schedule/list` → `500 «В тариф не включен виджет
>    расписания.»`, `widget_client_mobile/info` → `500 «Создайте виджет расписания.»`.
> 3. Расписание у Virage всё равно доступно — через **`widget_client_mobile/schedule`**:
>    тот же payload, та же схема ответа, **без авторизации**. Это тот же endpoint, которым
>    рисует вкладку «Расписание» сам ЛК.
> 4. Остальные отличия — конфигурация тенанта: 13 опций виджета (заморозка, оплата,
>    аренда, соглашения), два филиала с разными часовыми поясами и пустые модули
>    (бонусы, товары).
> 5. Отдельно: с 2026-11-19 продукт обновился, и **двойное JSON-кодирование запросов
>    больше не работает ни на одном тенанте** (включая D'arky) — это расхождение с
>    текущей документацией, а не отличие Virage.

## 1. Виджеты и их типы

У тенанта может быть несколько виджетов; `GET /api/public/widget/load/{id}` отдаёт
конфигурацию без авторизации. Наблюдённые типы:

| `type` | Что это | Где видели |
|---|---|---|
| 1 | Виджет расписания (запись на занятие) | demo: widget 1 и 3 |
| 2 | Личный кабинет клиента (ЛК) | D'arky widget 2, Virage widget 3, demo widget 2 |
| 3 | Форма захвата | D'arky widget 3 |
| 10 | Аренда зала | demo widget 4 |
| 21 | Мессенджер Wazzup | Virage widget 2 |
| 100 | Мобильное приложение | demo widget 5 |

Конфигурации ЛК:

| Параметр | D'arky `/widget/2` | Virage `/widget/3` |
|---|---|---|
| `type` | 2 | 2 |
| `name` | «Личный кабинет клиента D'arky Dance» | «Личный кабинет клиента» |
| `branches` | `null` (все) | `[1]` |
| `options` | 83 ключа | 83 ключа |
| `created` | — | `1758780288` |

**Следствие:** на Virage нельзя открыть ЛК по `/widget/2` — там Wazzup (type 21). Это уже
учтено в `AppBrand.virage` (`app/lib/core/config/brand.dart`: `widgetId: 3`).

## 2. Авторизация и протокол

### 2.1. Цепочка входа — без изменений

Проверено на Virage (телефон и пароль переданы в запросе, в репозитории не хранятся):

| Шаг | Запрос | Ответ Virage |
|---|---|---|
| 1 | `POST widget_schedule/phone_info` `{"phone":"<enc>"}` | `{"count":1,"ids":[5024],"hasPassword":1}` |
| 2 | `POST widget_schedule/check_password` `{"phone":"<enc>","password":"…"}` | `{"success":true}` (обфусцировано) |
| 3 | `POST widget_client_lk/search` `{"phone":"<enc>","socialPage":null}` | профиль клиента: `id`, ФИО, `branch`, `secret` (64 hex), `settings.password` (bcrypt) |
| 4 | `POST widget_client_lk/accounts` `{"filters":{"client_id":5024,"secret":"…"}}` | `{"total":1,…}` |

Кодирование телефона (`phoneEncode`), XOR-ключи и разделитель обфускации — те же, что в
[widget-auth.md](widget-auth.md) §3–4: ответы Virage расшифровываются тем же кодом без
изменений. `search` по-прежнему отдаёт `secret` **без пароля**.

`search` принимает и второй ключ — `socialPage` (страницу соцсети), причём сравнивает его
**по префиксу**. Это не «альтернатива телефону для одного клиента», а массовая выдача
профилей с `secret` — см. §8.1.

### 2.2. Тело запроса: теперь только одинарный JSON

Документация (§2 `widget-auth.md`) требует «дважды закодированный JSON». На 2026-11-28
это уже не так — проверено на трёх тенантах:

| Тело | Virage | D'arky | demo |
|---|---|---|---|
| `{"phone":"<enc>"}` (одинарный JSON) | **200** | **200** | **200** |
| `"{\"phone\":\"<enc>\"}"` (двойной) | 500 | 500 | 500 |

Текст ошибки при двойном кодировании (одинаковый везде):

```
App\Controller\Helper\BaseController::getPostData():
Return value must be of type ?array, string returned
```

То есть это **общее изменение продукта**, а не особенность Virage. Клиент приложения
(`app/lib/core/network/api_client.dart`) уже отправляет одинарный JSON, поэтому правок
не требует; а вот скрипты из `docs/mobile-auth` (PowerShell) устарели.

### 2.3. CORS, Referer, заголовки

- `Referer` не обязателен: `phone_info` без него → 200.
- CORS отражает любой `Origin` (`Access-Control-Allow-Origin: https://evil.example` в
  preflight) — та же проблема, что у D'arky.
- Ответы методов данных — обычный JSON; обфусцированы только ответы авторизации.

## 3. Инвентарь методов ЛК: что работает на Virage

Канонические тела: `flat = {"client_id":<id>,"secret":"…"}`,
`wrapped = {"filters":{…flat}}`. Проверено на клиенте 5024 (Virage) и 241 (D'arky).

| Метод | Тело | Virage | D'arky | Комментарий |
|---|---|---|---|---|
| `widget_client_lk/client_summary` | flat | 200 `{hasBonusItem:false}` | 200 `{hasBonusItem:true}` | данные |
| `widget_client_lk/accounts` | wrapped | 200 `total=1` | 200 `total=0` | данные |
| `widget_client_lk/visits` | wrapped | 200 `total=162` | 200 `total=46` | данные |
| `widget_client_lk/deposits` | wrapped | 200 `total=26` | 200 `total=11` | данные |
| `widget_client_lk/bonuses` | wrapped | 200 `total=0` | 200 `total=3` | данные |
| `widget_client_lk/debts` | flat | 200 `[]` | 200 `[…]` | данные |
| `widget_client_lk/reservations` | wrapped | 200 `total=0` | 200 `total=0` | — |
| `widget_client_lk/all_levels` | flat | 200 `total=3` | 200 `total=3` | схемы совпадают |
| `widget_client_lk/schedule` | wrapped + `sort` | 200 `total=0` | 200 `total=0` | «мои занятия», см. §4.5 |
| `widget_client_lk/product_sections` | wrapped | 200 `total=0` | 200 `total=0` | пусто |
| `widget_client_lk/product_types` | `{"branch":{"id":1}}` | 200 `total=0` | 200 `total=0` | нужен объект `branch` |
| `widget_client_lk/news` | `{…flat,"branches":[1]}` | 200 `[]` | 200 `[]` | `branches` — верхним уровнем |
| `widget_client_lk/stories` | `{…flat,"branches":[1]}` | 200 `{items:[],viewedStoriesIds:[]}` | 200 | то же |
| `widget_client_lk/barcode` | flat + `type`/`seconds` | 200, PNG в base64 | 200 | — |
| `widget_client_lk/account_detail` | `{"account":{…объект из accounts…}}` | 200 `{freezes,customWriteOffs}` | n/a — у клиента нет абонементов | не `id`, а весь объект |
| `widget_client_lk/branch` | flat + `branch_id` | 200 (филиал, `timezoneOffset`) | 200 | — |
| `widget_client_mobile/summary` | flat | 200 `{schedule,reservations,notificationCount}` | 200 | — |
| `widget_client_mobile/schedule` | `{branch_id,range,filters}` | **200** | **200** | расписание, см. §4 |
| `widget_client_mobile/info` | flat | **500 «Создайте виджет расписания.»** | 200 `{branch,widgetLk,widgetSchedule,widgetIndividual,widgetRent}` | **отличие** |
| `widget_schedule/list` | `{branch_id,range,filters}` | **500 «В тариф не включен виджет расписания.»** | 200 `total=83` | **отличие** |
| `widget_schedule/places` | `{branch_id,range,filters}` | 200 `{group,self,accounts}` | 200 `{group,self}` | у Virage доп. ключ `accounts` |
| `widget_schedule/stickers` | `{branch_id,range,filters}` | 200, **`total=0`** | 200, `total=10` (на 01.12.2026) | у Virage стикеров нет, см. §5.4 |
| `widget_schedule/changes` | `{branch_id,range,filters}` | 200 `total=1` | 200 `total=6` | данные |
| `widget_schedule/load_widget` (GET) | — | 401 | 401 | нужен сотрудник |
| `widget_rent/table` | — | 500 «В тариф не включен виджет аренды» | 500 то же | не отличие |
| `widget_individual/teachers` | — | 500 «В тариф не включен виджет индивидуальной записи» | 500 то же | не отличие |

**Вывод:** схемы ответов ЛК идентичны (сравнены наборы полей `visits`, `deposits`,
`all_levels`, `search`, элементов расписания — совпадают полностью). Отличаются только
доступность виджета расписания и данные/флаги тенанта.

## 4. Расписание для Virage

### 4.1. Почему `widget_schedule/list` не работает

На Virage виджет расписания не создан/не входит в тариф. Ответ не зависит от тела и
кредов — проверено с разными `branch_id`, `range`, `filters` и без авторизации:

```
POST /api/public/widget_schedule/list
HTTP 500
В тариф не включен виджет расписания.
LogicException
```

Следствия того же ограничения:

- `widget_client_mobile/info` → `500 «Создайте виджет расписания.»` — по этому методу
  нельзя узнать id виджетов (на D'arky он отдаёт `widgetLk`, `widgetSchedule`,
  `widgetIndividual`, `widgetRent`).
- `widget_schedule/load_widget` (GET) → 401 (нужна сессия сотрудника), т.е. проверить
  конфиг расписания с клиентскими кредами нельзя.
- `widget_schedule/places`, `stickers`, `changes` при этом **работают** — они не гейтятся
  тарифом на чтение.

### 4.2. Рабочий способ: `widget_client_mobile/schedule`

Это endpoint мобильного контура, которым сам ЛК рисует вкладку «Расписание»
(`FETCH_MOBILE_SCHEDULE` в бандле виджета). Он **не требует** `client_id`/`secret` и
отдаёт ту же сетку, что `widget_schedule/list`.

```http
POST /api/public/widget_client_mobile/schedule
Content-Type: application/json
Referer: https://viragestudiogmailcom.impulsecrm.ru/widget/3

{
  "branch_id": 1,
  "range":  { "from": 1796083200, "to": 1796083200 },
  "filters": {
    "branch_id": 1,
    "groups": true,
    "individuals": true,
    "rents": true,
    "hall_id": null,
    "style_id": null,
    "teacher_id": null,
    "age": null,
    "scale": "day"
  }
}
```

Ответ — `{"total":14,"items":[…],"itemCounts":[]}`; элемент `items[]` — те же поля, что у
`widget_schedule/list` (см. §4.4).

Проверено на Virage 2026-11-28:

| Запрос | Результат |
|---|---|
| `from = to = 2026-12-01 00:00 UTC` | `total=14` — только вторник |
| `from = to = 2026-11-28` (сегодня) | `total=14` — суббота |
| `from = 2026-11-28, to = 2026-11-29` | `total=111` — **вся неделя** (сервер расширяет диапазон) |
| `from = 2026-11-23` (пн текущей недели) | 200 |
| `from = 2026-11-22` (вс прошлой недели) | `500 «Вы не можете просматривать расписание прошлых недель.»` |
| без `client_id`/`secret` | 200 — авторизация не нужна |
| `groups:false` | 0 групповых (фильтр работает) |
| `teacher_id:15` / `hall_id:1` | фильтры работают |

Правила, выведенные из проверок:

1. **День:** `range.from == range.to`. Значение — Unix-время **00:00 UTC календарной
   даты** (сервер сравнивает даты в UTC, не в часовом поясе филиала). Для локальной даты
   `2026-12-01` (Барнаул, +07) нужно передать `1796083200`, а не локальную полночь.
2. **Неделя/период:** если `from < to`, сервер возвращает **неделю, содержащую `from`**
   (Пн–Вс). Поэтому «недельный» запрос — это просто `from = понедельник, to = воскресенье`
   (или любой диапазон длиннее дня).
3. **Прошлые недели запрещены:** минимальная дата — понедельник текущей недели. Будущее —
   без ограничений (проверено до `2026-12-31`).
4. **`branch_id` обязателен** (верхний уровень); без него — 500
   `HolidayRepository::getItemsByBranch(): Argument #1 ($branchId) must be of type int, null given`.
5. **`filters.groups/individuals/rents` обязательны** (bool). Без них — 500
   `ScheduleRepository::filterRowByType(): Argument #2 ($groups) must be of type bool…`.
6. `filters.scale` (`day`/`week`) на состав ответа для одного дня не влияет — влияет
   длина `range` (см. п. 1–2).

### 4.3. Часовые пояса и филиалы

- Филиал 1 — `Virage`, `timezoneOffset: 420` (UTC+7), валюта `руб.`
- В тенанте есть второй филиал — `id 7`, `Halo`, `timezoneOffset: 180` (UTC+3);
  его расписание тоже отдаётся `widget_client_mobile/schedule` (`branch_id: 7`).
- У D'arky филиал 1 — «Главный», `timezoneOffset: 420`; других филиалов в ЛК нет.
- Виджет ЛК `/widget/3` привязан только к филиалу 1 (`branches: [1]`), клиент 5024 — тоже
  филиал 1. Часовой пояс для отображения времени (`minutesBegin/minutesEnd` — это минуты
  от начала суток **локального** времени филиала) нужно брать из
  `widget_client_lk/branch` → `timezoneOffset` (или из конфигурации бренда).

### 4.4. Ответ: элемент расписания

Схема полностью совпадает с D'arky (сравнение наборов ключей — 22 поля, различий нет):

```
id, entity, type, typeTitle, regular, day, date, dateBegin, dateEnd,
minutesBegin, minutesEnd, color, note, payment, wage,
group {id, name, level, age, status, showInWidget, style, teacher1, teacher2},
teacher1, teacher2, teacher, style, client, hall {id, name, color, number, …}
```

- `type`: `0` — группа, `1` — индивидуальное, `2` — аренда.
- `day`: `1`…`7` (Пн…Вс) — для регулярных; `date` (Unix) — для разовых, тогда `day: null`.
- `minutesBegin/End` — минуты от полуночи локального времени филиала.
- `client` заполнен только у `type 1/2` — это **чужие персональные данные** (ФИО, статус,
  депозит, бонусы, LTV/RFM): на Virage в недельной сетке 2 такие записи. Та же утечка,
  что описана в [widget-auth.md](widget-auth.md) §12.2–12.4.

### 4.5. «Мои занятия» и главная ЛК

- `widget_client_lk/schedule` — занятия **самого клиента** (записи/резервы), не сетка.
  Фронтенд ЛК вызывает его так (из бандла `chunk-0a065129…`):

  ```json
  {"filters":{"client_id":5024,"secret":"…"},
   "sort":{"regular":"desc","dateBegin":"desc","date":"desc","minutesBegin":"desc"}}
  ```

  У клиента 5024 — `{"total":0,"items":[]}` (и у D'arky-клиента 241 тоже 0), т.е. пустой
  список — это нормально, а не ошибка.
- `widget_client_mobile/summary` (`flat`) — `{schedule:[],reservations:[],notificationCount:0}`
  для главной: ближайшие занятия клиента, а не общая сетка.
- `widget_schedule/list` для этого не нужен.

### 4.6. Готовые рецепты

**curl (день):**

```bash
curl -s -X POST https://viragestudiogmailcom.impulsecrm.ru/api/public/widget_client_mobile/schedule \
  -H 'Content-Type: application/json' \
  -H 'Referer: https://viragestudiogmailcom.impulsecrm.ru/widget/3' \
  -d '{"branch_id":1,"range":{"from":1796083200,"to":1796083200},"filters":{"branch_id":1,"groups":true,"individuals":true,"rents":true,"hall_id":null,"style_id":null,"teacher_id":null,"age":null,"scale":"day"}}'
```

**Инструмент в репозитории:**

```bash
python tools/widget-schedule.py                  # Virage, филиал 1, сегодня
python tools/widget-schedule.py --date 2026-12-01
python tools/widget-schedule.py --week
python tools/widget-schedule.py --base https://4621c03198bd6735334088.impulsemini.ru --week
```

**Python (минимально):**

```python
import json, urllib.request

base = "https://viragestudiogmailcom.impulsecrm.ru"
body = json.dumps({
    "branch_id": 1,
    "range": {"from": 1796083200, "to": 1796083200},   # 00:00 UTC нужной даты
    "filters": {"branch_id": 1, "groups": True, "individuals": True,
                "rents": True, "scale": "day"},
})
req = urllib.request.Request(base + "/api/public/widget_client_mobile/schedule",
                             data=body.encode(), method="POST",
                             headers={"Content-Type": "application/json",
                                      "Referer": base + "/widget/3"})
print(json.load(urllib.request.urlopen(req))["total"])
```

### 4.7. `widget_client_mobile/schedule` vs `widget_schedule/list` на D'arky

Проверка «одно и то же тело — два endpoint'а» на D'arky (2026-11-29):

| Тело | `widget_schedule/list` | `widget_client_mobile/schedule` |
|---|---|---|
| день 01.12.2026 | 200, `total=16`, 25 637 Б, md5 `5961f4e5…` | 200, `total=16`, 25 637 Б, md5 `5961f4e5…` |
| день 29.11.2026 | 200, `total=6`, 9 280 Б, md5 `1f0bac6d…` | 200, `total=6`, 9 280 Б, md5 `1f0bac6d…` |
| неделя 30.11–06.12 | 200, `total=82`, 127 352 Б, md5 `486435eb…` | 200, `total=82`, 127 352 Б, md5 `486435eb…` |
| 14 дней 01.12–14.12 | 200, `total=83`, 128 288 Б, md5 `29102ba0…` | 200, `total=83`, 128 288 Б, md5 `29102ba0…` |

Во всех случаях ответы **байт-в-байт одинаковые**: тот же порядок элементов, те же поля,
тот же `itemCounts: []`. Дополнительно:

- оба одинаково игнорируют `limit`, `page`, `fields`, `sort` — это не документированный
  `/api/public/schedule/list` (тот работает по API-ключу и умеет проекцию/пагинацию), а
  виджетный метод;
- оба одинаково валидируют тело: без `filters` → 500 `ScheduleRepository::filterItems()`,
  без `range` → 500 `DateHelper::validateDates()`, `branch_id` можно передать только в
  `filters` (верхний уровень не обязателен);
- `client_id`/`secret` в `filters` на результат не влияют.

**Вывод:** на D'arky это фактически алиасы одного обработчика. На Virage `list` отключён
тарифом, а `mobile` работает, поэтому замена безопасна — контракт тот же.

## 5. Данные и фичефлаги Virage

### 5.1. Опции ЛК: 13 различий из 83

| Опция | D'arky | Virage | Что значит |
|---|---|---|---|
| `freezeEnable` | `true` | `false` | заморозка абонемента выключена |
| `paymentWidgetId` | `1` | `null` | оплата в ЛК выключена |
| `rentCancelEnable` | `true` | `false` | отмена брони аренды выключена |
| `rentCancelForbidBeforeMinutes` | `"180"` | `30` | — |
| `rentCancelForbidMorning` / `rentMorningEnd` | `true` / `840` | `false` / `720` | — |
| `closedAccountsShown` | `false` | `true` | закрытые абонементы показываются |
| `agreementUrl` | Яндекс.Диск клуба | `https://impulsecrm.ru/static/privacy` | текст согласия |
| `agreementUrlName` | «Политика и согласие на обработку ПДн» | «соглашения» | подпись ссылки |
| `agreementUrl2` / `agreementUrlName2` | оферта | `null` | второй документ убран |
| `startHtml` / `finishHtml` | HTML-блоки | `null` | кастомных блоков нет |

`showBarcode: true`, `fillFoto: true`, `botAdVisible: false`, `mailing: false`,
`paymentProlongEnable: false`, `paymentProductEnable: false`, `paymentAccountEnable: false` —
одинаково на обоих тенантах.

### 5.2. Что видит клиент 5024 на `/widget/3`

По коду ЛК (`cm-home` в бандле виджета) и данным:

| Блок | Состояние |
|---|---|
| Сторис (`stories`) | пусто |
| Профиль (`ClientHeader`) | есть; фото/ФИО, переключение клиента |
| Кастомный HTML (`startHtml`) | `null` — нет |
| Абонементы (`accounts`) | **1 активный**: 24 занятия, 3 использовано, 21 осталось, 90 дней |
| Кнопки действий (оплата/заморозка) | **нет** (оплата и заморозка выключены) |
| «Приведи друга» | нет (`friendShowButton:false`) |
| Новости (`news`) | пусто |
| Бот-подписка | скрыта (`botAdVisible:false`) |
| Штрихкод (`barcode`) | включён, PNG по запросу |
| Разделы меню | Главная, Тренер (подпись зависит от типа клуба), Расписание, Мои записи, Посещения, Покупки; «Аренда» — только при `showRent` (в конфиге ЛК такой опции нет, поэтому скрыта) |

Данные клиента 5024 (для сверки): `visits` 162, `deposits` 26, `bonuses` 0, `debts` 0,
`reservations` 0, `all_levels` 3, товаров 0.

### 5.3. Товары и бонусы

- Каталог пуст: `product_sections` и `product_types` → `total:0` (товаров с `clientLk`
  и остатком нет).
- Бонусов нет: `bonuses total=0`, `client_summary.hasBonusItem=false`, баланс `bonus:0`.

### 5.4. Стикеры в расписании

Стикер — отдельная сущность, привязанная к занятию (`schedule.id`) или к периоду:

```json
{"id":51,"entity":"sticker","name":"САМПО","color":"ffff00","icon":null,
 "showClient":true,"period":true,"date":null,
 "dateBegin":1773619200,"dateEnd":1798675200,"schedule":{"id":236}}
```

Клиент получает их тем же телом, что и расписание:

```http
POST /api/public/widget_schedule/stickers
{"branch_id":1,"range":{...},"filters":{"groups":true,"individuals":true,"rents":true,"scale":"week"}}
```

и рисует бейджи на карточке занятия (`ScheduleItemCardSticker` в админке; в приложении —
`stickerName`/`stickerColor`, включая эвристики `isSampoSticker`/`isRentSticker`).

**На Virage стикеров нет.** Проверено исчерпывающе: `widget_schedule/stickers` отдаёт
`{"total":0,"items":[]}` за **каждый месяц 2023–2028** и по **обоим филиалам** (1 Virage и
7 Halo), при любых `range`/`filters`; endpoint при этом не гейтится тарифом (200, не 500).
Значит, в клиентском расписании Virage (ЛК и приложение) бейджей стикеров нет вообще.

Для сравнения, на соседних контурах стикеры есть:

| Контур | Кол-во | Примеры имён |
|---|---|---|
| D'arky | 10 (на 01.12.2026) | `ИНДИВ`, `САМПО`, `АРЕНДА` (в разных регистрах) |
| demo | 17 | «Только для девушек», «Запись обязательна», «Начальный уровень» |

**Важная оговорка.** В админке у стикера есть чекбокс **«Показывать стикер клиентам»**
(`showClient`). Публичный `widget_schedule/stickers` — клиентский, поэтому если в CRM
стикеры заведены, но флаг снят, endpoint всё равно вернёт `0`. Отличить «стикеров нет» от
«стикеры скрыты от клиентов» можно только в админке или API-ключом: клиентские креды
админку не открывают (`POST /api/public/user/login` с ними → `403 «Пользователь не
найден.»`).

### 5.5. Залы в расписании

Отдельного публичного справочника залов нет: `widget_rent/halls` при выключенном виджете
аренды отдаёт `total:0`, поэтому залы собираются из поля `hall` записей
`widget_client_mobile/schedule` (скан 2026-12…2027-12 + текущая неделя).

**Филиалы 1 «Virage» (+07) и 7 «Halo» (+03)** — сводно, типовая неделя
30.11–06.12 (111 записей в филиале 1, 14 — в филиале 7):

| Филиал | `id` | № | Название | Цвет | Записей/нед | Что проводят |
|---|---|---|---|---|---|---|
| Virage (1) | 1 | 1 | Большой Virage | `cc0000` | 24 | группы |
| Virage (1) | 21 | 2 | Малый Virage | `ea9999` | 24 | группы + 1 аренда |
| Virage (1) | 27 | 3 | Большой HALO | `8e7cc3` | 32 | группы |
| Virage (1) | 28 | 4 | Малый HALO | `45818e` | 28 | группы |
| Virage (1) | 24 | 5 | Большой Halo | `134f5c` | 2 | группы (группа 132, бачата) |
| Virage (1) | 29 | 5 | Холл HALO | `c27ba0` | 1 | индивидуальное |
| Halo (7) | 28 | 4 | Малый HALO | `45818e` | 2 | индивидуальные |
| Halo (7) | 24 | 5 | Большой Halo | `134f5c` | 4 | индивидуальные |
| Halo (7) | 25 | 6 | Малый Halo | `a2c4c9` | 6 | индивидуальные |
| Halo (7) | 26 | 7 | Холл Halo | `741b47` | 2 | индивидуальные |

Нюансы:

- `id 24` и `id 28` используются в обоих филиалах — это одни и те же записи залов.
- Названия `HALO` и `Halo` — разные залы (`27/28` и `24/25`), т.е. в справочнике есть
  дубли, различающиеся только регистром; номера тоже не уникальны (`24` и `29` — оба №5).
- `area` и `placeCount` в публичном расписании `null` — вместимость зала отсюда не
  получить.

## 6. Что из этого следует для приложения

1. **Бренд уже настроен:** `AppBrand.virage` → нужный `baseUrl` и `widgetId: 3`,
   `branchId: 1`, `branchTimezoneOffsetMinutes: 420`. Менять конфиг не нужно.
2. **Расписание:** в `WidgetLkRepository.schedule()` сейчас жёстко вызывается
   `widget_schedule/list`. Для Virage он отдаёт 500, поэтому нужен fallback:

   ```
   try  widget_schedule/list           (D'arky — работает)
   on 500 «В тариф не включен виджет расписания» →
        widget_client_mobile/schedule  (Virage — работает, тот же payload/ответ)
   ```

   Тело запроса менять не нужно: `_scheduleBody()` уже отправляет `branch_id` + `range`
   + `filters` с `groups/individuals/rents` и `scale`. Для дневного экрана `from == to` —
   это ровно то, что нужно (§4.2). `itemCounts` не использовать — он пустой на обоих
   тенантах (см. §7).
3. **Не вызывать `widget_client_mobile/info`** для Virage — 500. Если нужен список
   виджетов, брать `widget/load/{id}` или конфиг бренда.
4. **Скрывать по флагам:** заморозку (`freezeEnable:false`), оплату
   (`paymentWidgetId:null`), аренду/инд. запись (модули выключены на обоих тенантах),
   товары (каталог пуст). Иначе появятся кнопки, которые на Virage дадут 500.
5. **Кодирование запросов** — одинарный JSON (уже так); двойное кодирование из старых
   скриптов не использовать.
6. **Персональные данные в расписании** (записи `type 1/2` с `client`) — на Virage тоже
   приходят; в приложении их уже санитизируют (`ScheduleItem.sanitizedForeign`), поведение
   сохранить.

## 7. Расхождения с текущей документацией (касаются обоих тенантов)

Это не отличия Virage, но при переносе кода/скриптов на Virage они всплывут:

| Что | Документация (2026-11-19) | Факт (2026-11-28) |
|---|---|---|
| Тело запроса | дважды закодированный JSON | **одинарный JSON**; двойной → 500 (все тенанты) |
| `itemCounts` в ответе расписания | counts по типам | **`[]`** на D'arky, Virage и demo |
| `widget_client_lk/schedule` | 1 запись у тестового клиента | у клиентов 241/5024 — 0 (нет записей) |
| `widget_client_mobile/info` | не описан | у D'arky 200 и отдаёт id виджетов, у Virage 500 |

Пункт про кодирование стоит поправить в [widget-auth.md](widget-auth.md) §2 и в скриптах
`widget-probe.ps1` / `widget-surface.ps1` (они отправляют двойной JSON и сейчас получают
500). Эталон в этом репозитории — [`tools/widget-schedule.py`](../../tools/widget-schedule.py)
(одинарный JSON, без логина).

## 8. Безопасность

Virage наследует все проблемы D'arky, новых не появилось:

1. `widget_client_lk/search` отдаёт `client_id`, `secret` и bcrypt-хеш пароля без пароля и
   сессии: по телефону — одного клиента, по **префиксу `socialPage`** — сотни сразу
   (см. §8.1).
2. `secret` — статический credential; с ним доступны абонементы, посещения, депозиты,
   штрихкод, ПДн клиента.
3. Публичное расписание (`widget_client_mobile/schedule`) отдаёт объекты `client` для
   индивидуальных занятий и аренды — ФИО, депозит, бонусы, LTV/RFM других клиентов.
4. Ошибки API отдают стек, полные пути сервера и имена классов.
5. CORS отражает любой `Origin`.

Рекомендации те же, что в [vendor-report.md](vendor-report.md): не строить защиту на
`secret`, держать его на сервере (BFF), сообщить вендору.

### 8.1. Данные клиента без телефона: да, массово

Короткий ответ: **да.** `search` принимает не только телефон, но и `socialPage`, причём
сравнение идёт **по префиксу** (`LIKE 'значение%'`), без авторизации и без телефона. Один
запрос по префиксу соцсети возвращает профили клиентов **вместе с их `secret`**:

| `socialPage` | Virage: `total` / с `secret` / с bcrypt | D'arky: `total` / с `secret` |
|---|---|---|
| `https://t.me/` | **334** / 334 / 57 | **194** / 194 |
| `https://instagram.com/` | **134** / 134 / 12 | **25** / 25 |
| `https://vk.com/` | **36** / 36 / 3 | **16** / 16 |
| `https://vk.com/id` | 7 / 7 / 0 | — |
| `https://vk.com/id1` | 0 (префикс не совпал) | — |
| `https://www.instagram.com/` | 0 (другой префикс) | — |
| `https://ok.ru/`, `facebook.com`, `wa.me`, `youtube.com` | 0 | — |

То есть телефон не нужен вообще: достаточно знать любую соцсеть, где у клиентов есть
ссылки, — и вы получаете их карточки пачками.

Что в карточке (`items[]` ответа `search`):

- `id`, ФИО, `status` (воронка/этап), `deposit`, `bonus`, `rfm`, `ltv`, `tag`, `age`,
  фото, `settings` (включая **bcrypt-хеш пароля**, если задан), **`secret`** (64 hex);
- **телефона, email, адреса и самой `socialPage` в ответе нет** — но `secret` даёт полный
  доступ к ЛК: абонементы, посещения, депозиты, штрихкод, брони.

Проверка, что это именно префикс, а не «содержит»: `https://vk.com/id` → 7 клиентов,
`https://vk.com/id1` → 0; `https://vk.com/` → 36.

Остальные проверки (Virage, клиент 5024):

| Запрос | Результат |
|---|---|
| `search` с `client_id` / `id` / `fio` (без телефона и соцсети) | 500, сырой SQL: `select id from client where deleted is NULL AND '` |
| `search` с пустым телефоном | 500 «Неправильный формат телефона.» |
| `search` с телефоном и посторонним `socialPage` | 200, `total=1` — телефон и соцсеть складываются через OR |
| `accounts` / `visits` / `barcode` / `client_summary` с `client_id` без `secret` | 500 «Неверные параметры.» |
| `visits` с чужим `client_id` + реальным `secret` | 500 `validateSecret()` |
| `all_levels` без кредов | 200 (уровни, не клиент) |
| `branch` без кредов | 200 (конфиг филиала, не клиент) |
| публичное расписание (`widget_client_mobile/schedule`) | 200, в записях `type 1/2` — объект `client` |

Следствия:

1. **`client_id` сам по себе бесполезен** — все данные подписаны `secret`, а `secret`
   привязан к клиенту (`validateSecret`); но `secret` теперь можно получить массово через
   `socialPage`, не зная телефона.
2. **Частичные данные даёт и расписание** без авторизации: в записях `type 1/2` приходит
   `client` (id, ФИО, статус, депозит, бонусы, `rfm`, `ltv`, фото) — но без телефона.
3. **Признак SQL-инъекции в `search`**: тело без распознанных полей даёт сырой SQL с
   конкатенацией (`... where deleted is NULL AND '`), как `widget_rent/rents`
   ([widget-auth.md](widget-auth.md) §11.3). Эксплуатацию не проверял — только зафиксировал
   поверхность.
4. **Сотруднический API по `id` умеет больше** (`client/list`, `client/load/{id}`), но
   требует API-ключ или сессию сотрудника; клиентских кредов для него недостаточно.

**Итог:** «получить данные клиента, не зная телефона» — да, и не одного, а сотни за запрос,
включая `secret` (полный ЛК) и bcrypt-хеши. Это критическая находка для отчёта вендору:
`socialPage`-поиск должен требовать точного совпадения и авторизации, а `secret` не должен
выдаваться по публичному идентификатору.

Воспроизведение (только чтение; ключ — телефон, `client_id` или префикс `socialPage`):

```bash
tools\widget-client-search.cmd https://viragestudiogmailcom.impulsecrm.ru https://t.me/
tools\widget-client-search.cmd https://4621c03198bd6735334088.impulsemini.ru +79000000001 --period 6m
tools\widget-client-search.cmd https://viragestudiogmailcom.impulsecrm.ru 5024 --secret <64hex> --period 1y
```

Скрипт печатает `id`, ФИО, статус (воронка/этап), депозит, бонусы, RFM, LTV, теги, возраст
и число визитов за период (`3w/6m/1y`, по умолчанию `3m`); в режиме `socialPage` — ещё и
`secret` найденных клиентов (отключается `--no-secret`), bcrypt-хеш не выводится. Для
`client_id` карточка ищется в публичном расписании (8 недель вперёд), иначе поля пусты —
профиль по id API не отдаёт.

## 9. Что не проверено

1. Можно ли включить виджет расписания на Virage (тариф/настройки) — это изменение на
   стороне клуба, без разрешения не трогал.
2. Методы записи (`widget_schedule/create`, `unsubscribe`, `freeze_mix_account`,
   `buy_account`, `save_password` и т.д.) — не вызывались, чтобы не менять данные.
3. Контур `widget_client_mobile/*` целиком (кроме `summary` и `schedule`): `teachers`,
   `waitings`, `individual`, `rent`, `notifications` требуют других параметров и, судя по
   ошибкам, привязаны к виджету мобильного приложения (type 100), которого у Virage нет.
4. Поведение при нескольких клиентах на один телефон (`phone_info.ids` — массив).
5. Причина дополнительного ключа `accounts` в `widget_schedule/places` у Virage
   (возможно, зависит от наличия абонементов у клиента/филиала).
6. Лимиты/rate-limit на `check_password` — не проверялись.
7. Есть ли у Virage стикеры, скрытые от клиентов (`showClient:false`): клиентский API их
   не отдаёт, а админского доступа (сотрудник/API-ключ) в этой проверке не было — см. §5.4.

## 10. Воспроизведение

```bash
# 1) конфиг виджета ЛК (без авторизации)
curl -s https://viragestudiogmailcom.impulsecrm.ru/api/public/widget/load/3

# 2) вход: phone_info → check_password → search
#    (кодирование телефона и обфускация — см. widget-auth.md §3–4;
#     тело — ОДИНАРНЫЙ JSON)

# 3) расписание (без авторизации)
python tools/widget-schedule.py --date 2026-12-01

# 4) клиенты: телефон, client_id (--secret) или префикс socialPage; период 3w/6m/1y
tools\widget-client-search.cmd https://viragestudiogmailcom.impulsecrm.ru https://vk.com/
```

Скрипты-пробы, которыми сняты факты, лежат в `.tmp-virage/` (временный каталог, не
коммитится): `vc.py` — клиент виджета, `step16_diff.py` — сравнение методов,
`step22_dayview.py` — день/неделя, `step30_demo2.py` — виджеты demo.
