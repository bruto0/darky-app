import 'dart:convert';
import 'dart:typed_data';

import '../config/app_config.dart';
import '../models/account.dart';
import '../models/bonus.dart';
import '../models/booking.dart';
import '../models/deposit.dart';
import '../models/paged.dart';
import '../models/product.dart';
import '../models/schedule_item.dart';
import '../models/visit.dart';
import '../network/api_client.dart';
import '../network/api_failure.dart';
import '../storage/session.dart';
import '../time/branch_clock.dart';

/// Client-side widget API. Every request is signed by `client_id` + `secret`;
/// the public schedule additionally carries the branch id.
class WidgetLkRepository {
  WidgetLkRepository({
    required this.api,
    required this.config,
    required this.clock,
  });

  final ApiClient api;
  final AppConfig config;
  final BranchClock clock;

  Future<List<Account>> accounts(Session session) async {
    final json = await api.post(
      '${config.apiBasePath}/widget_client_lk/accounts',
      {
        'filters': {..._auth(session), 'closedAccountsShown': true},
      },
    );
    return _items(json, Account.fromJson);
  }

  Future<List<ScheduleItem>> schedule(Session session, DateTime day) async {
    final utcDay = DateTime.utc(day.year, day.month, day.day);
    final seconds = utcDay.millisecondsSinceEpoch ~/ 1000;
    final json = await api.post(
      '${config.apiBasePath}/widget_client_mobile/schedule',
      _scheduleBody(seconds),
    );
    final items = _items(json, ScheduleItem.fromJson);
    final extras = await _loadScheduleExtras(seconds, utcDay);
    final decorated = [
      for (final item in items)
        _applyExtras(item, extras, _ScheduleOccurrence(item.id, utcDay)),
    ];
    return [
      for (final item in _applyScheduleChanges(decorated, extras, utcDay))
        _sanitizeScheduleItem(item, session),
    ]..sort(_scheduleOrder);
  }

  Map<String, dynamic> _scheduleBody(int seconds) {
    return {
      'branch_id': config.branchId,
      'range': {'from': seconds, 'to': seconds},
      'filters': {
        'branch_id': config.branchId,
        'groups': true,
        'individuals': true,
        'rents': true,
        'hall_id': null,
        'style_id': null,
        'teacher_id': null,
        'age': null,
        'scale': 'day',
      },
    };
  }

  Future<_ScheduleExtras> _loadScheduleExtras(
    int seconds,
    DateTime requestedDay,
  ) async {
    final stickers = <String, String>{};
    final colors = <String, String>{};
    final changes = <_ScheduleOccurrence, String>{};
    final substitutes = <_ScheduleOccurrence, List<String>>{};
    final cancellations = <_ScheduleOccurrence>{};
    final transfers = <_ScheduleOccurrence, _ScheduleTransfer>{};

    Future<void> loadStickers() async {
      try {
        final json = await api.post(
          '${config.apiBasePath}/widget_schedule/stickers',
          _scheduleBody(seconds),
        );
        for (final item in _rawItems(json)) {
          final id = _scheduleId(item);
          if (id == null) continue;
          final name = item['name']?.toString();
          final color = item['color']?.toString();
          if (name != null && name.isNotEmpty) stickers[id] = name;
          if (color != null && color.isNotEmpty) colors[id] = color;
        }
      } catch (_) {
        // Stickers are decorative: a failure here must not block the schedule.
      }
    }

    Future<void> loadChanges() async {
      final json = await api.post(
        '${config.apiBasePath}/widget_schedule/changes',
        _scheduleBody(seconds),
      );
      // Changes carry cancellations and transfers, so unlike stickers they
      // are part of the schedule contract and their failure must propagate.
      _validate(json);
      for (final item in _rawItems(json)) {
        final id = _scheduleId(item);
        if (id == null) continue;
        final day = _utcOccurrenceDate(item['date']) ?? requestedDay;
        final occurrence = _ScheduleOccurrence(id, day);
        final teacher = _personName(
          item['teacher'] is Map ? item['teacher'] as Map : const {},
        );
        final source = _personName(
          item['sourceTeacher'] is Map
              ? item['sourceTeacher'] as Map
              : const {},
        );
        final annotation = item['annotation']?.toString();
        if (teacher != null) {
          substitutes.putIfAbsent(occurrence, () => <String>[]).add(teacher);
        }
        final text = teacher != null
            ? 'Замена: $teacher${source != null ? ' (вместо $source)' : ''}'
            : annotation;
        if (text != null && text.isNotEmpty) changes[occurrence] = text;

        final entity = item['entity']?.toString().toLowerCase();
        if (entity == 'cancel') {
          cancellations.add(occurrence);
        } else if (entity == 'transfer') {
          final newSchedule = item['newSchedule'];
          if (newSchedule is! Map) continue;
          final target = ScheduleItem.fromJson(
            Map<String, dynamic>.from(newSchedule),
          );
          if (target.id.isEmpty) continue;
          final rawSource = item['schedule'];
          final sourceSchedule = rawSource is Map
              ? ScheduleItem.fromJson(Map<String, dynamic>.from(rawSource))
              : null;
          transfers[occurrence] = _ScheduleTransfer(
            source: occurrence,
            sourceSchedule: sourceSchedule,
            targetId: target.id,
            targetDay: _utcOccurrenceDate(newSchedule['date']) ?? day,
            target: target,
          );
        }
      }
    }

    await Future.wait<void>([loadStickers(), loadChanges()]);
    return _ScheduleExtras(
      stickers: stickers,
      stickerColors: colors,
      changes: changes,
      substitutes: substitutes,
      cancellations: cancellations,
      transfers: transfers,
    );
  }

  /// Applies cancellations/transfers to an already decorated day list.
  ///
  /// Activity and changes are joined by `(schedule.id, occurrence date)`:
  /// the same recurring lesson on another day must not be changed. Cancelled
  /// entries stay in place as inactive cards, while a transferred source is
  /// removed and replaced by its target (the existing entry or `newSchedule`).
  List<ScheduleItem> _applyScheduleChanges(
    List<ScheduleItem> items,
    _ScheduleExtras extras,
    DateTime requestedDay,
  ) {
    final byOccurrence = <_ScheduleOccurrence, ScheduleItem>{
      for (final item in items)
        _ScheduleOccurrence(item.id, requestedDay): item,
    };
    final transferredSources = extras.transfers.keys.toSet();
    final result = <_ScheduleOccurrence, ScheduleItem>{};
    for (final entry in byOccurrence.entries) {
      if (transferredSources.contains(entry.key)) continue;
      result[entry.key] = extras.cancellations.contains(entry.key)
          ? entry.value.copyWith(isCancelled: true)
          : entry.value;
    }

    for (final transfer in extras.transfers.values) {
      if (!_isSameUtcDay(transfer.source.day, requestedDay)) continue;
      if (!_isSameUtcDay(transfer.targetDay, requestedDay)) continue;
      var source = byOccurrence[transfer.source];
      if (source == null && transfer.sourceSchedule != null) {
        source = _applyExtras(
          transfer.sourceSchedule!,
          extras,
          transfer.source,
        );
      }
      if (source == null) continue;

      final targetKey = _ScheduleOccurrence(
        transfer.targetId,
        transfer.targetDay,
      );
      var target = result[targetKey];
      if (target == null) {
        // The target may itself have been transferred further: it is an
        // intermediate state and should not be added to the final list.
        if (transferredSources.contains(targetKey)) continue;
        final newSchedule = transfer.target;
        if (newSchedule == null) continue;
        target = _applyExtras(newSchedule, extras, targetKey);
        if (extras.cancellations.contains(targetKey)) {
          target = target.copyWith(isCancelled: true);
        }
      }
      result[targetKey] = _withTransferOrigin(target, source);
    }
    return result.values.toList();
  }

  ScheduleItem _withTransferOrigin(ScheduleItem target, ScheduleItem source) {
    var item = target.copyWith(
      // `newSchedule` carries no `client` object. Reuse the source's id only
      // to decide ownership; the regular sanitizer still hides foreign data.
      clientId: target.clientId ?? source.clientId,
      transferredFrom: ScheduleTransferOrigin(
        scheduleId: source.id,
        minutesBegin: source.minutesBegin,
        hallName: source.hallName,
      ),
    );
    if (item.stickerName == null && source.stickerName != null) {
      item = item.copyWith(
        stickerName: source.stickerName,
        stickerColor: source.stickerColor,
      );
    }
    return item;
  }

  ScheduleItem _applyExtras(
    ScheduleItem item,
    _ScheduleExtras extras,
    _ScheduleOccurrence occurrence,
  ) {
    return item.copyWith(
      stickerName: extras.stickers[item.id],
      stickerColor: extras.stickerColors[item.id],
      changeText: extras.changes[occurrence],
      substituteTeacherNames: extras.substitutes[occurrence],
    );
  }

  ScheduleItem _sanitizeScheduleItem(ScheduleItem item, Session session) {
    final mine = item.clientId == session.clientId;
    if (item.isIndividual && !mine) {
      return item.sanitizedForeign().copyWith(isMine: false);
    }
    return item.copyWith(isMine: mine);
  }

  String? _scheduleId(Map<String, dynamic> item) {
    final schedule = item['schedule'];
    if (schedule is Map) {
      final id = schedule['id'];
      if (id != null) return id.toString();
    }
    final id = item['schedule_id'] ?? item['scheduleId'];
    return id?.toString();
  }

  List<Map<String, dynamic>> _rawItems(Map<String, dynamic> json) {
    final raw = json['items'];
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  String? _personName(Map person) {
    final last = (person['lastName'] ?? '').toString().trim();
    final first = (person['name'] ?? '').toString().trim();
    final parts = [first, last].where((part) => part.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.join(' ');
  }

  int? _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  Future<Paged<Visit>> visits(
    Session session,
    int page, {
    int pageSize = 20,
  }) async {
    final json = await api.post(
      '${config.apiBasePath}/widget_client_lk/visits',
      {
        'limit': pageSize,
        'page': page,
        'sort': {'visit_date': 'desc', 'created': 'desc'},
        'filters': _auth(session),
      },
    );
    final paged = _paged(json, page, Visit.fromJson);
    return Paged(
      items: await _withVisitSubstitutes(paged.items),
      total: paged.total,
      page: paged.page,
    );
  }

  Future<List<Visit>> _withVisitSubstitutes(List<Visit> visits) async {
    final groupVisits = visits
        .where(
          (visit) =>
              visit.targetEntity == 'group' &&
              visit.targetId != null &&
              visit.visitedAt != null &&
              visit.minutesBegin != null,
        )
        .toList();
    if (groupVisits.isEmpty) return visits;

    final days = groupVisits.map((visit) => _utcDay(visit.visitedAt!)).toList()
      ..sort();
    final from = days.first;
    final to = days.last;
    final fromSeconds = from.millisecondsSinceEpoch ~/ 1000;
    final toSeconds = to.millisecondsSinceEpoch ~/ 1000;
    final body = _scheduleBody(fromSeconds);
    body['range'] = {'from': fromSeconds, 'to': toSeconds};

    final substitutes = <String, _VisitSubstitute>{};
    try {
      final json = await api.post(
        '${config.apiBasePath}/widget_schedule/changes',
        body,
      );
      for (final item in _rawItems(json)) {
        final key = _visitChangeKey(item);
        if (key == null) continue;
        final teacher = _personName(
          item['teacher'] is Map ? item['teacher'] as Map : const {},
        );
        if (teacher == null) continue;
        final source = _personName(
          item['sourceTeacher'] is Map
              ? item['sourceTeacher'] as Map
              : const {},
        );
        final text =
            'Замена: $teacher'
            '${source != null ? ' (вместо $source)' : ''}';
        final entry = substitutes.putIfAbsent(
          key,
          () => _VisitSubstitute(names: <String>[], text: text),
        );
        if (!entry.names.contains(teacher)) entry.names.add(teacher);
      }
    } catch (_) {
      return visits;
    }

    if (substitutes.isEmpty) return visits;
    final enriched = <Visit>[];
    for (final visit in visits) {
      final substitute = substitutes[_visitKey(visit)];
      enriched.add(
        substitute == null
            ? visit
            : visit.withSubstitutes(
                names: substitute.names,
                text: substitute.text,
              ),
      );
    }
    return enriched;
  }

  String? _visitChangeKey(Map<String, dynamic> item) {
    final schedule = item['schedule'] is Map
        ? item['schedule'] as Map
        : const {};
    final group = schedule['group'] is Map
        ? schedule['group'] as Map
        : const {};
    final day = _utcEpoch(item['date'] ?? schedule['date']);
    final groupId = _int(group['id']);
    final minutes = _int(schedule['minutesBegin']);
    if (day == null || groupId == null || minutes == null) return null;
    return '${_utcDay(day).millisecondsSinceEpoch}|$groupId|$minutes';
  }

  String? _visitKey(Visit visit) {
    final day = visit.visitedAt;
    if (day == null || visit.targetId == null || visit.minutesBegin == null) {
      return null;
    }
    return '${_utcDay(day).millisecondsSinceEpoch}|'
        '${visit.targetId}|${visit.minutesBegin}';
  }

  DateTime _utcDay(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  DateTime? _utcOccurrenceDate(Object? value) {
    final parsed = _utcEpoch(value);
    if (parsed == null) return null;
    final utc = parsed.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }

  bool _isSameUtcDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime? _utcEpoch(Object? value) {
    if (value is num) {
      final seconds = value > 1000000000000 ? value ~/ 1000 : value;
      return DateTime.fromMillisecondsSinceEpoch(
        seconds.toInt() * 1000,
        isUtc: true,
      );
    }
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  Future<Paged<Bonus>> bonuses(
    Session session,
    int page, {
    int pageSize = 20,
  }) async {
    final json = await api.post(
      '${config.apiBasePath}/widget_client_lk/bonuses',
      {
        'limit': pageSize,
        'page': page,
        'sort': {'created': 'desc'},
        'filters': _auth(session),
      },
    );
    return _paged(json, page, Bonus.fromJson);
  }

  Future<Paged<Deposit>> deposits(
    Session session,
    int page, {
    int pageSize = 20,
  }) async {
    final json = await api.post(
      '${config.apiBasePath}/widget_client_lk/deposits',
      {
        'limit': pageSize,
        'page': page,
        'sort': {'created': 'desc'},
        'filters': {
          ..._auth(session),
          'type': [11, 12, 13],
        },
      },
    );
    return _paged(json, page, Deposit.fromJson);
  }

  Future<List<Booking>> bookings(Session session) async {
    final json = await api.post(
      '${config.apiBasePath}/widget_client_lk/schedule',
      {
        'filters': _auth(session),
        'sort': {
          'regular': 'desc',
          'dateBegin': 'desc',
          'date': 'desc',
          'minutesBegin': 'desc',
        },
      },
    );
    return _items(json, Booking.fromJson);
  }

  /// Product catalog of the widget branch.
  ///
  /// The endpoint is branch-scoped and does not need the client session:
  /// `{"branch": {"id": <config.branchId>}}`. The response `items` is an array
  /// of layout rows (nested arrays), flattened by [parseProductRows].
  Future<List<Product>> productTypes() async {
    final json = await api.post(
      '${config.apiBasePath}/widget_client_lk/product_types',
      {
        'branch': {'id': config.branchId},
      },
    );
    _validate(json);
    final raw = json['items'];
    if (raw is! List) {
      throw const ParseFailure('В ответе клуба нет списка items');
    }
    return parseProductRows(raw);
  }

  Future<Uint8List?> barcode(Session session) async {
    final bytes = await api.postBytes(
      '${config.apiBasePath}/widget_client_lk/barcode',
      {..._auth(session), 'type': 2, 'seconds': 5},
    );
    if (bytes.isEmpty) return null;
    // Some tenants return the PNG itself, others a JSON/base64 envelope.
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return bytes;
    }
    final text = utf8.decode(bytes, allowMalformed: true).trim();
    if (text.isEmpty) return null;
    String raw;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        raw = (decoded['barcode'] ?? decoded['image'] ?? decoded['png'] ?? '')
            .toString();
      } else {
        raw = decoded.toString();
      }
    } on FormatException {
      raw = text;
    }
    if (raw.isEmpty) return null;
    final normalized = raw.contains(',') ? raw.split(',').last : raw;
    try {
      return base64Decode(normalized);
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic> _auth(Session session) => {
    'client_id': session.clientId,
    'secret': session.secret,
  };

  List<T> _items<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parse,
  ) {
    _validate(json);
    final raw = json['items'];
    if (raw is! List) {
      throw const ParseFailure('В ответе клуба нет списка items');
    }
    return [
      for (final item in raw)
        if (item is Map) parse(Map<String, dynamic>.from(item)),
    ];
  }

  Paged<T> _paged<T>(
    Map<String, dynamic> json,
    int page,
    T Function(Map<String, dynamic>) parse,
  ) {
    final items = _items(json, parse);
    final total = (json['total'] as num?)?.toInt();
    if (total == null) {
      throw const ParseFailure('В ответе клуба нет total');
    }
    return Paged(items: items, total: total, page: page);
  }

  void _validate(Map<String, dynamic> json) {
    final message = (json['message'] ?? json['error'] ?? json['detail'])
        ?.toString();
    final failed = json['success'] == false;
    if (message == null && !failed) return;
    final lower = (message ?? '').toLowerCase();
    if (lower.contains('validatesecret') ||
        lower.contains('logicexception') ||
        lower.contains('доступ') ||
        lower.contains('сесси') ||
        lower.contains('auth')) {
      throw const UnauthorizedFailure();
    }
    throw VendorFailure(message ?? 'Клуб отклонил запрос');
  }

  int _scheduleOrder(ScheduleItem a, ScheduleItem b) {
    final time = (a.minutesBegin ?? 1 << 30).compareTo(
      b.minutesBegin ?? 1 << 30,
    );
    if (time != 0) return time;
    final type = a.type.compareTo(b.type);
    if (type != 0) return type;
    return a.title.compareTo(b.title);
  }
}

class _VisitSubstitute {
  _VisitSubstitute({required this.names, required this.text});

  final List<String> names;
  final String text;
}

class _ScheduleOccurrence {
  const _ScheduleOccurrence(this.id, this.day);

  final String id;
  final DateTime day;

  @override
  bool operator ==(Object other) =>
      other is _ScheduleOccurrence && other.id == id && other.day == day;

  @override
  int get hashCode => Object.hash(id, day);
}

class _ScheduleTransfer {
  const _ScheduleTransfer({
    required this.source,
    required this.sourceSchedule,
    required this.targetId,
    required this.targetDay,
    required this.target,
  });

  final _ScheduleOccurrence source;
  final ScheduleItem? sourceSchedule;
  final String targetId;
  final DateTime targetDay;
  final ScheduleItem? target;
}

class _ScheduleExtras {
  const _ScheduleExtras({
    required this.stickers,
    required this.stickerColors,
    required this.changes,
    required this.substitutes,
    required this.cancellations,
    required this.transfers,
  });

  final Map<String, String> stickers;
  final Map<String, String> stickerColors;
  final Map<_ScheduleOccurrence, String> changes;
  final Map<_ScheduleOccurrence, List<String>> substitutes;
  final Set<_ScheduleOccurrence> cancellations;
  final Map<_ScheduleOccurrence, _ScheduleTransfer> transfers;
}
