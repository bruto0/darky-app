import 'dart:ui' show Color;

import '../../core/models/visit.dart';
import '../../core/network/api_failure.dart';
import '../../core/time/branch_clock.dart';

/// Page size used by `visitsPageProvider` (see `WidgetLkRepository.visits`).
const int visitsPageSize = 20;

/// Removes duplicate visits that can appear on the page boundary while
/// infinite scrolling. The first occurrence wins, the original order is kept.
List<Visit> dedupeVisits(Iterable<Visit> visits) {
  final seen = <String>{};
  final result = <Visit>[];
  for (final visit in visits) {
    final id = visit.id.trim();
    if (id.isEmpty) {
      result.add(visit);
      continue;
    }
    if (seen.add(id)) result.add(visit);
  }
  return result;
}

/// «89 посещений», «1 посещение», «2 посещения».
/// One month of visits, in reverse chronological order at the list level.
class VisitMonthGroup {
  const VisitMonthGroup({
    required this.key,
    required this.label,
    required this.visits,
  });

  /// Stable `yyyy-MM` key (or `unknown`).
  final String key;

  /// Month and year in the nominative case, e.g. «Ноябрь 2026».
  final String label;

  final List<Visit> visits;

  List<VisitDirectionCount> get directions => visitDirectionsSummary(visits);
}

/// A direction summary row: a style name, `индив` or `сампо`.
class VisitDirectionCount {
  const VisitDirectionCount({required this.label, required this.count});

  final String label;
  final int count;
}

const _monthNamesNominative = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];

/// Groups visits by branch-local month, newest group first.
///
/// The order inside each group is preserved (the API returns newest first).
/// Visits without a date are placed in a final «Без даты» group.
List<VisitMonthGroup> groupVisitsByMonth(
  Iterable<Visit> visits,
  BranchClock clock,
) {
  final buckets = <String, List<Visit>>{};
  final dates = <String, DateTime>{};
  for (final visit in visits) {
    final visitedAt = visit.visitedAt;
    final key = visitedAt == null
        ? 'unknown'
        : '${clock.branchDate(visitedAt).year.toString().padLeft(4, '0')}-'
            '${clock.branchDate(visitedAt).month.toString().padLeft(2, '0')}';
    buckets.putIfAbsent(key, () => []).add(visit);
    if (visitedAt != null) {
      dates[key] = clock.branchDate(visitedAt);
    }
  }

  final groups = <VisitMonthGroup>[
    for (final entry in buckets.entries)
      VisitMonthGroup(
        key: entry.key,
        label: _monthGroupLabel(entry.key, dates[entry.key]),
        visits: entry.value,
      ),
  ];
  groups.sort((a, b) {
    if (a.key == 'unknown') return 1;
    if (b.key == 'unknown') return -1;
    return b.key.compareTo(a.key);
  });
  return groups;
}

String _monthGroupLabel(String key, DateTime? date) {
  if (key == 'unknown' || date == null) return 'Без даты';
  return '${_monthNamesNominative[date.month - 1]} ${date.year}';
}

/// Counts visits per direction for the group card.
///
/// Style directions are sorted by count descending (then alphabetically),
/// followed by `индив` and `сампо`, as specified by the product owner.
List<VisitDirectionCount> visitDirectionsSummary(Iterable<Visit> visits) {
  final directions = <String, int>{};
  var individual = 0;
  var sampo = 0;

  for (final visit in visits) {
    final title = (visit.title ?? visit.targetName ?? '').trim();
    final searchable = [
      title,
      visit.targetName ?? '',
      visit.level ?? '',
    ].join(' ').toLowerCase();

    // Hall rentals are shown under the shared «сампо» counter regardless of
    // which hall was rented.
    if (visit.targetEntity == 'hall' ||
        searchable.contains('аренда') ||
        searchable.contains('сампо')) {
      sampo++;
      continue;
    }
    if (visit.targetEntity == 'teacher') {
      individual++;
      continue;
    }
    if (title.isEmpty) continue;
    directions[title] = (directions[title] ?? 0) + 1;
  }

  final rows = [
    for (final entry in directions.entries)
      VisitDirectionCount(label: entry.key, count: entry.value),
  ]..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.label.compareTo(b.label);
    });

  if (individual > 0) {
    rows.add(VisitDirectionCount(label: 'индив', count: individual));
  }
  if (sampo > 0) {
    rows.add(VisitDirectionCount(label: 'сампо', count: sampo));
  }
  return rows;
}

String formatVisitsCount(int count) {
  return '$count ${_plural(count, 'посещение', 'посещения', 'посещений')}';
}

/// Branch-local date of the visit, e.g. `17.11.2026`.
///
/// The API stores an absolute instant (`visitDate`/`visit_date`); the branch
/// clock converts it to UTC+7 so the device timezone never changes the date.
String visitDateLabel(BranchClock clock, Visit visit) {
  final visitedAt = visit.visitedAt;
  if (visitedAt == null) return '—';
  return clock.dateFormat('dd.MM.yyyy').format(clock.branchDate(visitedAt));
}

/// Branch-local date and short weekday, e.g. `17.11.2026 · Вт`.
///
/// The weekday is calculated from the same branch-local date as the date
/// itself, so the device timezone never changes it.
String visitDateWithWeekdayLabel(BranchClock clock, Visit visit) {
  final visitedAt = visit.visitedAt;
  if (visitedAt == null) return '—';
  final date = clock.branchDate(visitedAt);
  final weekdayRaw = clock.weekdayShort(date).trim();
  final weekday = weekdayRaw.isEmpty
      ? ''
      : '${weekdayRaw[0].toUpperCase()}${weekdayRaw.substring(1)}';
  return '${clock.dateFormat('dd.MM.yyyy').format(date)} · $weekday';
}

/// «Абонемент № 514» for account visits, «Разовое занятие» otherwise.
String visitServiceLabel(Visit visit) {
  final number = visit.serviceNumber;
  final byAccount =
      visit.byAccount == true || (visit.byAccount == null && number != null);
  if (!byAccount) return 'Разовое занятие';
  return number == null ? 'Абонемент' : 'Абонемент № $number';
}

/// Lesson/style title with a safe fallback when the vendor omits it.
/// Group visits get the same level suffix as schedule cards.
String visitTitle(Visit visit) {
  final base = visit.title?.trim();
  final fallback = visit.targetName?.trim();
  final title = base != null && base.isNotEmpty
      ? base
      : fallback != null && fallback.isNotEmpty
          ? fallback
          : 'Занятие';
  if (visit.targetEntity != 'group') return title;
  final level = visit.level?.trim();
  if (level == null || level.isEmpty) return title;
  if (title.toLowerCase().contains(level.toLowerCase())) return title;
  return '$title $level';
}

/// «Кальдерон Диего, Губина Наталья Леонидовна» or null when nobody came back.
String? visitTeachers(Visit visit) {
  final names = visit.teacherNames
      ?.map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  if (names != null && names.isNotEmpty) return names.join(', ');
  final single = visit.teacherName?.trim();
  if (single == null || single.isEmpty) return null;
  return single;
}

/// Red substitution line for a visited group, if the day had a replacement.
String? visitSubstitution(Visit visit) {
  final text = visit.substituteText?.trim();
  if (text != null && text.isNotEmpty) return text;
  final names = visit.substituteTeacherNames
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  if (names.isEmpty) return null;
  return 'Замена: ${names.join(', ')}';
}

/// Branch shown next to the pin. Null when the API did not return a branch.
String? visitBranchName(Visit visit) {
  final branch = visit.branchName?.trim();
  if (branch == null || branch.isEmpty) return null;
  return branch;
}

/// Style rail color from `target.style.color`; null means "use theme accent".
Color? visitStyleColor(Visit visit) => parseColorHex(visit.styleColor);

/// Parses `#RGB`, `#RRGGBB`, `RRGGBB`, `0xAARRGGBB` and `AARRGGBB`.
///
/// The club styles use six-digit hex values (e.g. `D1D1D1`), so an eight-digit
/// value is treated as ARGB for Flutter compatibility. Invalid values return
/// null so the caller can fall back to the palette accent instead of guessing.
Color? parseColorHex(String? raw) {
  if (raw == null) return null;
  var value = raw.trim();
  if (value.isEmpty) return null;
  if (value.startsWith('#')) {
    value = value.substring(1);
  } else if (value.toLowerCase().startsWith('0x')) {
    value = value.substring(2);
  }
  if (value.length == 3) {
    final buffer = StringBuffer();
    for (final char in value.split('')) {
      buffer.write('$char$char');
    }
    value = buffer.toString();
  }
  if (value.length == 6) value = 'FF$value';
  if (value.length != 8) return null;
  final parsed = int.tryParse(value, radix: 16);
  if (parsed == null) return null;
  return Color(parsed);
}

/// Human-readable, technical-free error line for the error/empty states.
String historyErrorText(Object? error) {
  if (error is UnauthorizedFailure) {
    return 'Сессия истекла. Войдите снова, чтобы увидеть историю.';
  }
  if (error is NetworkFailure) {
    return 'Нет соединения. Проверьте сеть и попробуйте ещё раз.';
  }
  if (error is TimeoutFailure) {
    return 'Сервер долго не отвечает. Попробуйте ещё раз.';
  }
  if (error is VendorFailure) {
    return 'Сервис клуба временно недоступен. Попробуйте позже.';
  }
  if (error is ParseFailure) {
    return 'Не удалось разобрать ответ сервера. Попробуйте ещё раз.';
  }
  return 'Не удалось загрузить данные. Попробуйте ещё раз.';
}

String _plural(int count, String one, String few, String many) {
  final mod100 = count % 100;
  if (mod100 >= 11 && mod100 <= 14) return many;
  return switch (count % 10) {
    1 => one,
    2 || 3 || 4 => few,
    _ => many,
  };
}
