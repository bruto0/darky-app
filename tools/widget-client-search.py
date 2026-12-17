#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Клиенты impulseCRM по телефону, client_id или префиксу socialPage (только чтение).

Параметры командной строки:
    URL CRM  — адрес контура (https://demo.impulsecrm.ru) или алиас стенда:
               darky | virage | halo (регистр не важен; virage и halo — один тенант);
               можно без схемы: demo.impulsecrm.ru; лишний путь отбрасывается;
    КЛЮЧ     — одно из:
               * телефон: +79000000001, 89000000001, 9000000001;
               * client_id: 5024 (нужен secret — --secret или WIDGET_SECRET);
               * префикс socialPage: https://t.me/ (сервер сравнивает по префиксу).

Примеры:
    python widget-client-search.py https://viragestudiogmailcom.impulsecrm.ru https://vk.com/
    python widget-client-search.py https://viragestudiogmailcom.impulsecrm.ru +79000000001
    python widget-client-search.py https://viragestudiogmailcom.impulsecrm.ru 5024 --secret <64hex> --period 6m

Период (--period, по умолчанию 3m) применяется к посещениям: считаются визиты с
visitDate в интервале [сейчас − период, сейчас]. Формат: <число><w|m|y>, например
3w (3 недели), 6m (6 месяцев), 1y (1 год). Сервер visits даты игнорирует, поэтому
фильтрация выполняется на клиенте.

Поля карточки (ФИО, статус, депозит, бонусы, RFM, LTV, теги, возраст) API отдаёт только
в ответе search (телефон/socialPage) или в объекте client публичного расписания. Для
режима client_id карточка ищется в расписании на 8 недель вперёд; если клиента там нет,
поля остаются пустыми (id и число визитов всё равно выводятся).

Скрипт только читает данные. В режиме socialPage выводится также колонка secret (её можно
отключить флагом --no-secret); в остальных режимах secret и bcrypt-хеш не печатаются.
--raw выводит сырой ответ API (осторожно: там может быть secret).

Необязательные переменные окружения:
    WIDGET_SECRET          secret клиента для режима client_id;
    WIDGET_TLS_INSECURE=1  не проверять TLS-сертификат.

Только стандартная библиотека Python 3.8+.
"""

import argparse
import base64
import csv
import json
import os
import re
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

USER_AGENT = (
    "Mozilla/5.0 (Linux; Android 15; Pixel 8) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36"
)

ALIASES = {
    "darky": "https://4621c03198bd6735334088.impulsemini.ru",
    "virage": "https://viragestudiogmailcom.impulsecrm.ru",
    "halo": "https://viragestudiogmailcom.impulsecrm.ru",
    "дарки": "https://4621c03198bd6735334088.impulsemini.ru",
    "вираж": "https://viragestudiogmailcom.impulsecrm.ru",
    "хало": "https://viragestudiogmailcom.impulsecrm.ru",
}

COLUMNS = ["id", "ФИО", "статус", "депозит", "бонусы", "RFM", "LTV", "теги", "возраст", "визитов"]
JSON_KEYS = ["id", "name", "status", "deposit", "bonus", "rfm", "ltv", "tags", "age", "visits"]

DEFAULT_PERIOD = "3m"
SCHEDULE_LOOKAHEAD_WEEKS = 8
VISITS_PAGE_SIZE = 100


# --------------------------------------------------------------------------- #
# Адрес, TLS, HTTP
# --------------------------------------------------------------------------- #

def normalize_base_url(value):
    """Приводит адрес CRM к виду scheme://host[:port][/path] без лишних хвостов."""
    value = (value or "").strip()
    if not value:
        raise ValueError("пустой адрес сервера")
    if "://" not in value:
        value = "https://" + value
    parts = urllib.parse.urlsplit(value)
    if parts.scheme not in ("http", "https") or not parts.netloc:
        raise ValueError("ожидается http(s)://host[:port]")
    path = parts.path.rstrip("/")
    if path.endswith("/api/public"):
        path = path[: -len("/api/public")]
    if "/widget/" in path:
        path = path.split("/widget/", 1)[0]
    return urllib.parse.urlunsplit((parts.scheme, parts.netloc, path, "", ""))


def resolve_base_url(value):
    """URL или алиас стенда: darky | virage | halo (и русские варианты)."""
    key = (value or "").strip().lower()
    if key in ALIASES:
        return ALIASES[key]
    if re.fullmatch(r"[a-zа-яё][\w-]*", key):
        raise ValueError(
            "неизвестный алиас {!r}; известны: darky, virage, halo (или URL)".format(value.strip())
        )
    return normalize_base_url(value)


def ssl_context():
    if os.environ.get("WIDGET_TLS_INSECURE") == "1":
        return ssl._create_unverified_context()
    return ssl.create_default_context()


def decrypt_payload(payload):
    """Расшифровка ответов search/phone_info (XOR + перестановка + base64)."""
    xor_key = "4Lp9Qm2K7x"[::-1]
    split_src = "pQDkZ2ZK0gZkdGZmdmCNYGZnR2n"[::-1]
    separator = split_src[1:] + split_src[:1]

    reversed_text = payload[::-1]
    xored = "".join(
        chr(ord(ch) ^ ord(xor_key[i % len(xor_key)]))
        for i, ch in enumerate(reversed_text)
    )
    parts = xored.split(separator)
    if len(parts) < 2:
        raise RuntimeError("не удалось расшифровать ответ виджета")
    return base64.b64decode((parts[0] + parts[1])[::-1]).decode("utf-8")


def api_post(base_url, path, payload, timeout=60.0):
    """POST /api/public/<path>, возвращает разобранный JSON (обычный или обфусцированный)."""
    body = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    request = urllib.request.Request(
        base_url + "/api/public/" + path,
        data=body,
        method="POST",
        headers={
            "Content-Type": "application/json",
            "Accept": "application/json",
            "Referer": base_url + "/widget/2",
            "User-Agent": USER_AGENT,
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=timeout, context=ssl_context()) as response:
            raw = response.read()
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", "replace").splitlines()
        raise RuntimeError(
            "HTTP {}: {}".format(error.code, detail[0] if detail else "")
        ) from None
    except urllib.error.URLError as error:
        raise RuntimeError("сеть: {}".format(error.reason)) from None

    text = raw.decode("latin-1")
    try:
        return json.loads(text)
    except ValueError:
        pass
    try:
        return json.loads(decrypt_payload(text))
    except Exception:
        raise RuntimeError("ответ не является JSON и не расшифровывается") from None


# --------------------------------------------------------------------------- #
# Телефон и ключи
# --------------------------------------------------------------------------- #

def phone_digits(phone):
    digits = re.sub(r"\D", "", phone or "")
    if len(digits) == 11 and digits[0] == "8":
        digits = "7" + digits[1:]
    if len(digits) == 10:
        digits = "7" + digits
    if len(digits) != 11 or digits[0] != "7":
        raise ValueError("ожидается российский номер: +7XXXXXXXXXX, 8XXXXXXXXXX или XXXXXXXXXX")
    return digits


def phone_encode(digits):
    """base64(reverse(base36(phone + 49680531))) — формат виджета."""
    n = int(digits) + 49680531
    alphabet = "0123456789abcdefghijklmnopqrstuvwxyz"
    encoded = ""
    while n:
        encoded += alphabet[n % 36]
        n //= 36
    return base64.b64encode(encoded.encode("ascii")).decode("ascii")


def classify_key(key):
    """phone | client_id | social."""
    key = (key or "").strip()
    if not key:
        raise ValueError("пустой ключ поиска")
    if "://" in key:
        return "social", key
    digits = re.sub(r"\D", "", key)
    if re.fullmatch(r"\+?[\d\s\-()]+", key) and len(digits) >= 10:
        return "phone", digits
    if re.fullmatch(r"\d{1,9}", key):
        return "client_id", int(key)
    raise ValueError("ключ должен быть телефоном, client_id (1–9 цифр) или URL соцсети")


def parse_period(value):
    """'3w' | '6m' | '1y' -> (токен, секунды)."""
    token = (value or "").strip().lower()
    match = re.fullmatch(r"(\d+)\s*([wmy])", token)
    if not match:
        raise ValueError("период ожидается в формате 3w/6m/1y")
    amount = int(match.group(1))
    if amount <= 0:
        raise ValueError("период должен быть положительным")
    unit = match.group(2)
    seconds = amount * {"w": 7 * 86400, "m": 30 * 86400, "y": 365 * 86400}[unit]
    return token, seconds


# --------------------------------------------------------------------------- #
# Данные
# --------------------------------------------------------------------------- #

def search_clients(base_url, mode, key, timeout):
    """search по телефону или префиксу socialPage."""
    if mode == "phone":
        payload = {"phone": phone_encode(key), "socialPage": None}
    else:
        payload = {"phone": None, "socialPage": key}
    data = api_post(base_url, "widget_client_lk/search", payload, timeout=timeout)
    return data, data.get("items") or []


def fetch_visits(base_url, client_id, secret, timeout):
    """Все посещения клиента (paged; сервер отдаёт total и limit/page)."""
    visits = []
    page = 1
    while True:
        payload = {
            "filters": {"client_id": client_id, "secret": secret},
            "limit": VISITS_PAGE_SIZE,
            "page": page,
        }
        data = api_post(base_url, "widget_client_lk/visits", payload, timeout=timeout)
        batch = data.get("items") or []
        visits.extend(batch)
        total = data.get("total")
        if not batch or (isinstance(total, int) and len(visits) >= total):
            break
        page += 1
        if page > 500:
            break
    return visits


def count_visits(visits, since, now):
    count = 0
    for visit in visits:
        stamp = visit.get("visitDate")
        if isinstance(stamp, (int, float)) and since <= stamp <= now:
            count += 1
    return count


def find_card_in_schedule(base_url, branch, client_id, timeout, weeks=SCHEDULE_LOOKAHEAD_WEEKS):
    """Ищет объект client в публичном расписании (инд./аренда) на N недель вперёд."""
    today = datetime.now(timezone.utc).date()
    monday = today - timedelta(days=today.weekday())
    for week in range(weeks):
        start = monday + timedelta(days=7 * week)
        start_ts = int(datetime(start.year, start.month, start.day, tzinfo=timezone.utc).timestamp())
        payload = {
            "branch_id": branch,
            "range": {"from": start_ts, "to": start_ts + 6 * 86400},
            "filters": {
                "branch_id": branch,
                "groups": True,
                "individuals": True,
                "rents": True,
                "hall_id": None,
                "style_id": None,
                "teacher_id": None,
                "age": None,
                "scale": "week",
            },
        }
        try:
            data = api_post(base_url, "widget_client_mobile/schedule", payload, timeout=timeout)
        except RuntimeError:
            continue
        for item in data.get("items") or []:
            client = item.get("client") or {}
            if client.get("id") == client_id:
                return client
    return None


# --------------------------------------------------------------------------- #
# Формат вывода
# --------------------------------------------------------------------------- #

def person_name(item):
    parts = [item.get("lastName"), item.get("name"), item.get("middleName")]
    return " ".join(str(part).strip() for part in parts if part and str(part).strip())


def status_text(item):
    status = item.get("status") or {}
    if not isinstance(status, dict):
        return ""
    pipeline = status.get("pipeline") or {}
    stage = (status.get("name") or "").strip()
    funnel = (pipeline.get("name") or "").strip() if isinstance(pipeline, dict) else ""
    if funnel and stage:
        return "{} / {}".format(funnel, stage)
    return stage or funnel


def tags_text(item):
    tags = item.get("tag")
    if not tags:
        return ""
    names = []
    for tag in tags:
        if isinstance(tag, dict):
            value = tag.get("name") or tag.get("title") or tag.get("id")
            if value is not None:
                names.append(str(value))
        elif tag is not None:
            names.append(str(tag))
    return ", ".join(names)


def value_text(item, key):
    value = item.get(key)
    return "" if value is None else str(value)


def build_row(item, visits, include_secret=False):
    row = [
        value_text(item, "id"),
        person_name(item),
        status_text(item),
        value_text(item, "deposit"),
        value_text(item, "bonus"),
        value_text(item, "rfm"),
        value_text(item, "ltv"),
        tags_text(item),
        value_text(item, "age"),
        "" if visits is None else str(visits),
    ]
    if include_secret:
        row.append((item.get("secret") or "").strip())
    return row


def print_table(columns, rows):
    widths = [len(column) for column in columns]
    for row in rows:
        for index, cell in enumerate(row):
            widths[index] = max(widths[index], len(cell))
    print("  ".join(column.ljust(widths[index]) for index, column in enumerate(columns)).rstrip())
    print("  ".join("-" * width for width in widths))
    for row in rows:
        print("  ".join(cell.ljust(widths[index]) for index, cell in enumerate(row)).rstrip())


# --------------------------------------------------------------------------- #
# main
# --------------------------------------------------------------------------- #

def main():
    parser = argparse.ArgumentParser(
        description="Клиенты по телефону, client_id или префиксу socialPage "
                    "(widget_client_lk, только чтение)"
    )
    parser.add_argument(
        "base_url",
        help="адрес CRM (https://demo.impulsecrm.ru) или алиас: darky, virage, halo",
    )
    parser.add_argument(
        "key",
        help="телефон (+7...), client_id (5024) или префикс socialPage (https://t.me/)",
    )
    parser.add_argument("--secret", help="secret клиента для режима client_id (или WIDGET_SECRET)")
    parser.add_argument(
        "--period",
        default=DEFAULT_PERIOD,
        help="период посещений, заканчивающийся сейчас: 3w/6m/1y (по умолчанию 3m)",
    )
    parser.add_argument("--branch", type=int, default=1, help="филиал для поиска карточки по client_id")
    parser.add_argument("--csv", metavar="FILE", help="сохранить результат в CSV (UTF-8 с BOM, ;)")
    parser.add_argument(
        "--json",
        action="store_true",
        help="вывести найденных клиентов в JSON (только выбранные поля)",
    )
    parser.add_argument(
        "--raw",
        action="store_true",
        help="вывести сырой ответ API (содержит secret и bcrypt-хеш — осторожно)",
    )
    parser.add_argument("--no-visits", action="store_true", help="не запрашивать посещения")
    parser.add_argument(
        "--no-secret",
        action="store_true",
        help="не выводить secret (в режиме socialPage он выводится по умолчанию)",
    )
    parser.add_argument("--timeout", type=float, default=60.0, help="таймаут запроса, сек")
    args = parser.parse_args()

    try:
        base_url = resolve_base_url(args.base_url)
        mode, key = classify_key(args.key)
        period_token, period_seconds = parse_period(args.period)
        now = int(time.time())
        since = now - period_seconds

        secret = (args.secret or os.environ.get("WIDGET_SECRET") or "").strip()
        if mode == "client_id" and not secret:
            raise ValueError(
                "для client_id нужен secret: --secret <64hex> или переменная WIDGET_SECRET"
            )

        raw_response = None
        if mode == "client_id":
            client_id = key
            card = find_card_in_schedule(base_url, args.branch, client_id, args.timeout)
            card = dict(card or {})
            card["id"] = client_id
            clients = [card]
        else:
            if mode == "phone":
                phone_digits(key)
            raw_response, clients = search_clients(base_url, mode, key, args.timeout)
    except (ValueError, RuntimeError) as error:
        print("Ошибка: {}".format(error), file=sys.stderr)
        return 2

    if args.raw:
        if mode == "client_id":
            print("--raw для client_id не поддерживается", file=sys.stderr)
            return 2
        print(json.dumps(raw_response, ensure_ascii=False, indent=1))
        return 0

    if not clients:
        if args.json:
            print("[]")
        else:
            print("Ничего не найдено.")
        return 0

    columns = list(COLUMNS)
    columns[-1] = "визитов {}".format(period_token)
    keys = list(JSON_KEYS)
    include_secret = mode == "social" and not args.no_secret
    if include_secret:
        columns.append("secret")
        keys.append("secret")

    rows = []
    total_clients = len(clients)
    for index, client in enumerate(clients, 1):
        client_id = client.get("id")
        visits = None
        if not args.no_visits:
            client_secret = (client.get("secret") or secret or "").strip()
            if client_secret and client_id is not None:
                if total_clients > 1:
                    print(
                        "[{}/{}] визиты клиента {}".format(index, total_clients, client_id),
                        file=sys.stderr,
                    )
                try:
                    visits = count_visits(
                        fetch_visits(base_url, client_id, client_secret, args.timeout),
                        since,
                        now,
                    )
                except RuntimeError as error:
                    print(
                        "  клиент {}: посещения не получены ({})".format(client_id, error),
                        file=sys.stderr,
                    )
            else:
                print(
                    "  клиент {}: нет secret — визиты пропущены".format(client_id),
                    file=sys.stderr,
                )
        rows.append(build_row(client, visits, include_secret))

    if args.json:
        payload = [dict(zip(keys, row)) for row in rows]
        print(json.dumps(payload, ensure_ascii=False, indent=1))
    else:
        print(
            "Сервер: {}  ключ: {}  найдено: {}  период: {}".format(
                base_url, args.key, len(rows), period_token
            )
        )
        print()
        print_table(columns, rows)
        if mode == "client_id" and not person_name(clients[0]):
            print(
                "\nПрофиль по client_id API не отдаёт: поля карточки пусты, если клиента "
                "не нашли в расписании на {} недель вперёд.".format(SCHEDULE_LOOKAHEAD_WEEKS)
            )

    if args.csv:
        with open(args.csv, "w", encoding="utf-8-sig", newline="") as handle:
            writer = csv.writer(handle, delimiter=";")
            writer.writerow(columns)
            writer.writerows(rows)
        print("\nCSV сохранён: {}".format(os.path.abspath(args.csv)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
