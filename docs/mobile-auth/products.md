# Товары в виджете: каталог, видимость и поля

Проверено **2026-11-20** на двух контурах:

- `https://demo.impulsecrm.ru` — API-ключ (создание каталога, клиента, проверка widget_lk);
- тенант D'arky (`*.impulsemini.ru`) — клиентские `client_id` + `secret` (только чтение).

Речь про **каталог товаров**, который клиент видит в личном кабинете. Продажи товаров —
это другая сущность, см. [../impulsecrm-api/03-entities/product.md](../impulsecrm-api/03-entities/product.md).

## 1. Где живут товары

Каталог — это прайс филиала, две сущности:

| Сущность | Что это | Поля |
|---|---|---|
| `productSection` | раздел каталога | `id`, `name` |
| `productType` | товар | `name`, `cost`, `purchaseCost`, `discount`, `storage`, `unit`, `barcode`, `color`, `section`, `clientLk`, фото, флаги ККТ, `cert`/`certMonths` и т.д. |

Ключевое поле — **`clientLk`**: товар попадает в клиентский виджет, только если оно `true`
(см. §5). У товаров демо-стенда по умолчанию `clientLk: null`.

## 2. Настройки виджета

В опциях виджета «ЛК клиента» (type 2) две настройки:

| Опция | Смысл |
|---|---|
| `paymentProductEnable` | показывать кнопку покупки товаров |
| `paymentProductCategories` | показывать категории (разделы) товаров |

Обе меняются методом `POST /api/public/widget/update` объектом виджета, полученным из
`GET /api/public/widget/load/2` (схематично):

```json
{
  "id": 2,
  "type": 2,
  "name": "ЛК клиента",
  "options": { "...": "...", "paymentProductEnable": true, "paymentProductCategories": true }
}
```

Ответ `{"success": true, "id": 2}`; проверить — повторным `widget/load/2`.

На демо `widget/update` принимает **API-ключ** (`Authorization: Basic <key>`). На тенанте
D'arky тот же метод с клиентскими кредами отдаёт `401 «Требуется аутентификация»`, а с
`?PHPSESSID=<sid>` — `403 «Невалидный идентификатор сессии»`: там нужна сессия сотрудника
(`user/login` → `widget/update?PHPSESSID=...`).

## 3. Каталог через API-ключ

Эндпойнты не входят в документированные 23 сущности, но работают с тем же
`Authorization: Basic <API_KEY>`:

| Метод | Путь | Действие |
|---|---|---|
| `POST` | `/api/public/product_section/list` | список разделов |
| `POST` | `/api/public/product_section/update` | создать/обновить раздел |
| `POST` | `/api/public/product_section/delete` | удалить разделы (массив id) |
| `POST` | `/api/public/product_type/list` | список товаров |
| `POST` | `/api/public/product_type/update` | создать/обновить товар |
| `POST` | `/api/public/product_type/delete` | удалить товары (массив id) |

Создание раздела:

```json
{"entity": "productSection", "name": "Тестовая категория"}
```

Создание товара (без `orderRow` и `kktReceipt` — `500` с `Column '...' cannot be null`;
остальные поля передаём полным набором):

```json
{
  "entity": "productType",
  "name": "Тест: Максимум",
  "cost": 250,
  "purchaseCost": 150,
  "discount": 10,
  "discountCurrency": false,
  "storage": 5,
  "unit": "шт",
  "barcode": "4600000000017",
  "color": "4a86e8",
  "clientLk": true,
  "section": {"id": 5},
  "branch": {"id": 1},
  "orderRow": 2,
  "orderColumn": 1,
  "kktReceipt": false,
  "kktReceiptPrint": true,
  "kktReceiptText": "Тестовый товар с максимумом полей"
}
```

Ответ на создание: `{"success": true, "id": <число>}`. У `product` (продажи) `id`
приходит массивом, у `product_type` — числом.

`product_section/delete` и `product_type/delete` не проверялись; ожидаемый синтаксис —
массив id, как у остальных сущностей (`[5]`).

## 4. Каталог через widget_lk

### 4.1. Разделы

```http
POST /api/public/widget_client_lk/product_sections
{"filters": {"client_id": 103, "secret": "<secret>"}}
```

```json
{"total": 1, "items": [{"id": 5, "name": "Тестовая категория"}]}
```

Полей всего два: `id` и `name`. Ни количества товаров, ни фото, ни порядка.

### 4.2. Товары

```http
POST /api/public/widget_client_lk/product_types
{"branch": {"id": 1}}
```

```json
{"total": 2, "items": [[{...товар 1...}], [{...товар 2...}]]}
```

`branch` обязателен и передаётся **объектом** `{"id": 1}`; на `branch_id: 1` сервер
отвечает `500 «Не найден филиал»`. `items` — массив строк раскладки: товары с одинаковым
`orderRow` попадают в один вложенный массив, `total` — число строк. Проверено: при
`orderRow` 1 и 2 — `total: 2`, `[[7],[8]]`; после выравнивания на 1 — `total: 1`, `[[7,8]]`.

`client_id` + `secret` для обоих методов **не нужны** — см. §7.

### 4.3. Покупка

| Метод | Назначение |
|---|---|
| `widget_client_lk/buy_product` | покупка товара (`entity: "product"`, `type`, `client`, `branch`; по коду фронтенда) |
| `widget_client_lk/free_order_buy` | оплата уже созданного заказа по `order_id` (по коду фронтенда) |
| `widget_client_lk/validate_bonus` | проверка списания баллов |

## 5. Правила видимости

Товар попадает в `widget_client_lk/product_types`, только если выполнены **оба** условия:

1. `clientLk = true`;
2. `storage > 0` (есть остаток).

Проверено экспериментом:

| Товар | `clientLk` | `storage` | Виден |
|---|---|---|---|
| id 7 «Тест: Минимум» | true | 0 → 3 | нет → **да** |
| id 8 «Тест: Максимум» | true | 5 | **да** |
| id 9 «Тест: Скрытый» | false | 5 | нет |

Раздел попадает в `product_sections`, только если в нём есть хотя бы один видимый товар:
из пяти разделов демо вернулся один.

`widget_client_lk/product_types` — не клиентская выборка: список одинаков для любого
клиента и для запроса без кредов, зависит только от филиала.

## 6. Какие поля товара видны

Сравнение админского объекта `product_type/list` и ответа widget_lk для одного и того же
товара (id 8): **отличаются только служебные поля**.

Возвращается:

`id`, `entity`, `name`, `cost`, `purchaseCost`, `discount`, `discountCurrency`,
`storage`, `unit`, `barcode`, `color`, `section {id, entity, name}`, `clientLk`,
`orderRow`, `orderColumn`, `marking`, `ownProduction`, `cert`, `certMonths`,
`kktReceipt`, `kktReceiptPrint`, `kktReceiptText`, `kktReceiptTax`,
`kktReceiptTaxation`, `kktReceiptPaymentObject`,
`fotoFileName`, `fotoUrl`, `fotoThumbUrl`.

Не возвращается: `branch`, `created`, `creator`, `deleted`.

То есть клиенту уходит **вся карточка прайса**, включая:

- **`purchaseCost` — закупочную цену** (в проверке 150 ₽ при цене продажи 250 ₽);
- **`storage` — складской остаток**;
- `barcode`, настройки фискального чека (`kktReceipt*`), `marking`, `ownProduction`.

Итоговая цена со скидкой не вычисляется: приходит `cost` и `discount` (10), расчёт — на
клиенте.

## 7. Безопасность

`product_sections` и `product_types` отдают каталог **без авторизации**:

```http
POST /api/public/widget_client_lk/product_sections   {}
POST /api/public/widget_client_lk/product_types      {"branch": {"id": 1}}
```

Оба — `200` с товарами и разделами. Любой, кто знает id филиала, может выгрузить прайс
вместе с закупочными ценами и остатками. Это ещё одна публичная поверхность в одном ряду
с расписанием и выдачей `secret` по телефону — кандидат в отчёт вендору (S7 в
[findings.json](findings.json)).

## 8. Баллы

`validate_bonus` проверяет, можно ли списать баллы на покупку:

```json
{"client_id": 133, "secret": "<secret>", "branch_id": 1, "cost": 2600, "sum": 100}
```

`cost` — стоимость покупки, `sum` — сколько баллов списываем. Успех — `{"success": true}`;
если баллов не хватает — `500 «Неправильное количество баллов»`. Наблюдение: `sum` должен
быть больше нуля и не превышать баланс; `cost` на проверку в опытах не влиял.

Баланс баллов — поле `bonus` клиента, но оно **не** меняется через `client/update`:
возвращается `success`, а значение остаётся прежним. Баллы начисляются операциями
(`widget_client_lk/bonuses`), ручного начисления в публичном API нет (`bonus/update` →
404). Отдельного «каталога товаров за баллы» тоже нет: баллы — скидка на покупку.

## 9. Тестовые данные на demo (2026-11-20)

| Объект | ID | Примечание |
|---|---|---|
| Раздел «Тестовая категория» | 5 | создан для проверки |
| Товар «Тест: Минимум» | 7 | `clientLk: true`, остаток 3 |
| Товар «Тест: Максимум» | 8 | `clientLk: true`, остаток 5, закупка 150, штрихкод |
| Товар «Тест: Скрытый» | 9 | `clientLk: false`, остаток 5 — не виден |
| Клиент | 103 | Тестов Теодор Виджетович, +7 900 000-00-01 |

Флаги виджета 2 после проверки — `true`/`true`. Удаление:
`product_type/delete [7,8,9]`, `product_section/delete [5]`, `client/delete [103]`.

## 10. Ссылки

- [widget-auth.md](widget-auth.md) §11 — периметр клиентского виджета;
- [../impulsecrm-api/03-entities/product.md](../impulsecrm-api/03-entities/product.md) — продажи товаров (сущность `product`);
- [findings.json](findings.json) — эндпойнты и S7.
