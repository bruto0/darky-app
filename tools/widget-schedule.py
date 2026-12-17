#!/usr/bin/env python3
"""Read-only timetable dump for an impulseCRM client widget (LK / schedule).

Why this tool exists
--------------------
On the Virage tenant (`viragestudiogmailcom.impulsecrm.ru`) the classic public
schedule endpoint `widget_schedule/list` is disabled by the tariff:

    HTTP 500  "В тариф не включен виджет расписания."

The same grid is still served by `widget_client_mobile/schedule` (the endpoint
the client LK "Расписание" tab uses). That endpoint needs no credentials and
speaks the same request/response schema as `widget_schedule/list`.

The tool posts a single JSON object (the double-encoded body from the old
widget-auth.md now returns HTTP 500 on every checked tenant) and prints the
grid. It never logs in, never writes, and stores nothing.

Usage
-----
    python tools/widget-schedule.py                       # Virage, branch 1, today
    python tools/widget-schedule.py --date 2026-12-01      # one day
    python tools/widget-schedule.py --week                 # current week (Mon-Sun)
    python tools/widget-schedule.py --base https://4621c03198bd6735334088.impulsemini.ru --week
    python tools/widget-schedule.py --json                 # raw response

`--date` / `--week` are interpreted as calendar dates in the branch time zone;
the request converts them to 00:00 UTC of that date, which is what the server
compares against (see docs/mobile-auth/virage-widget.md §5.4).
"""
import argparse
import json
import ssl
import sys
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta, timezone

DEFAULT_BASE = "https://viragestudiogmailcom.impulsecrm.ru"
WIDGET_PATH = "/widget/3"
UA = ("Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/140.0 Mobile Safari/537.36")
CTX = ssl._create_unverified_context()
DAY_NAMES = ["", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
TYPE_NAMES = {0: "группа", 1: "индив", 2: "аренда"}


def post(base: str, path: str, payload: dict) -> tuple[int, str]:
    body = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
    req = urllib.request.Request(
        f"{base}/api/public/{path}",
        data=body.encode("utf-8"),
        method="POST",
        headers={
            "Content-Type": "application/json",
            "Accept": "application/json",
            "Referer": base + WIDGET_PATH,
            "User-Agent": UA,
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=60, context=CTX) as r:
            return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")


def utc_midnight(day: date) -> int:
    return int(datetime(day.year, day.month, day.day, tzinfo=timezone.utc).timestamp())


def fetch(base: str, branch: int, start: date, end: date):
    payload = {
        "branch_id": branch,
        "range": {"from": utc_midnight(start), "to": utc_midnight(end)},
        "filters": {
            "branch_id": branch,
            "groups": True,
            "individuals": True,
            "rents": True,
            "hall_id": None,
            "style_id": None,
            "teacher_id": None,
            "age": None,
            "scale": "week" if start != end else "day",
        },
    }
    # Mobile endpoint works on both tenants; the classic list is disabled on Virage.
    for path in ("widget_client_mobile/schedule", "widget_schedule/list"):
        code, text = post(base, path, payload)
        if code == 200:
            return path, json.loads(text), None
        if "не включен виджет расписания" in text or "Создайте виджет расписания" in text:
            continue
        return path, None, text.splitlines()[0][:200] if text else f"HTTP {code}"
    return "widget_client_mobile/schedule", None, "расписание недоступно"


def fmt_time(minutes) -> str:
    if not isinstance(minutes, int):
        return "??:??"
    return f"{minutes // 60:02d}:{minutes % 60:02d}"


def describe(item: dict) -> str:
    group = item.get("group") or {}
    style = (group.get("style") or item.get("style") or {}).get("name")
    teacher = item.get("teacher") or item.get("teacher1") or group.get("teacher1") or {}
    teacher_name = " ".join(
        part for part in (teacher.get("name"), teacher.get("lastName")) if part
    )
    hall = (item.get("hall") or {}).get("name")
    title = style or group.get("name") or item.get("typeTitle") or "занятие"
    parts = [title]
    if teacher_name:
        parts.append(teacher_name)
    if hall:
        parts.append(hall)
    return " | ".join(parts)


def main() -> int:
    ap = argparse.ArgumentParser(description="Печать расписания виджета impulseCRM (только чтение)")
    ap.add_argument("--base", default=DEFAULT_BASE, help="URL тенанта")
    ap.add_argument("--branch", type=int, default=1)
    ap.add_argument("--date", help="день YYYY-MM-DD (по умолчанию сегодня)")
    ap.add_argument("--week", action="store_true", help="вся текущая неделя Пн–Вс")
    ap.add_argument("--json", action="store_true", help="вывести сырой ответ")
    args = ap.parse_args()

    if args.date:
        day = date.fromisoformat(args.date)
    else:
        day = date.today()

    if args.week:
        start = day - timedelta(days=day.weekday())
        end = start + timedelta(days=6)
    else:
        start = end = day

    path, data, err = fetch(args.base, args.branch, start, end)
    if data is None:
        print(f"Ошибка: {err}", file=sys.stderr)
        return 2
    if args.json:
        print(json.dumps(data, ensure_ascii=False, indent=1))
        return 0

    items = data.get("items") or []
    print(f"# {args.base}  филиал {args.branch}  {start}..{end}  "
          f"({path}, total={data.get('total')}, записей {len(items)})")
    rows = []
    for item in items:
        day_no = item.get("day") or 0
        stamp = item.get("date")
        label = DAY_NAMES[day_no] if day_no < len(DAY_NAMES) else "?"
        if not day_no and stamp:
            moment = datetime.fromtimestamp(int(stamp), timezone.utc)
            day_no = moment.isoweekday()
            label = f"{DAY_NAMES[day_no]} {moment:%d.%m}"
        rows.append((
            day_no,
            item.get("minutesBegin") or 0,
            TYPE_NAMES.get(item.get("type"), str(item.get("type"))),
            label,
            fmt_time(item.get("minutesBegin")),
            fmt_time(item.get("minutesEnd")),
            describe(item),
            item.get("id"),
        ))
    rows.sort(key=lambda r: (r[0], r[1]))
    for _, _, type_name, label, begin, end_t, text, item_id in rows:
        print(f"{label:<6} {begin}-{end_t}  {type_name:<6} {text}  [#{item_id}]")
    if not rows:
        print("(пусто)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
