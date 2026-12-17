import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:dance/core/browser/browser_profile.dart';
import 'package:dance/core/config/app_config.dart';
import 'package:dance/core/data/widget_lk_repository.dart';
import 'package:dance/core/network/api_client.dart';
import 'package:dance/core/network/api_failure.dart';
import 'package:dance/core/storage/session.dart';
import 'package:dance/core/time/branch_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late ApiClient api;
  late WidgetLkRepository repository;
  late String lastPath;
  late Map<String, dynamic> lastBody;
  late Map<String, dynamic> lastVisitsBody;
  late Map<String, dynamic> scheduleBody;
  late List<Map<String, dynamic>> scheduleItems;
  late List<Map<String, dynamic>> scheduleStickerItems;
  late List<Map<String, dynamic>> scheduleChangeItems;
  late Map<String, dynamic>? changesOverride;

  final session = Session(
    clientId: 255,
    secret: 'demo-secret',
    profile: const ClientProfile(
      id: 255,
      firstName: 'Анна',
      lastName: 'Смирнова',
    ),
    createdAt: DateTime.utc(2026, 11, 20),
  );

  setUp(() async {
    lastPath = '';
    lastBody = {};
    lastVisitsBody = {};
    scheduleBody = {};
    changesOverride = null;
    scheduleItems = [
      {
        'id': 1,
        'type': 1,
        'minutesBegin': 600,
        'minutesEnd': 660,
        'hall': {'name': 'Средний'},
        'teacher': {'name': 'Андрей', 'lastName': 'Чистяков'},
        'client': {'id': 255, 'name': 'Анна', 'lastName': 'Смирнова'},
      },
      {
        'id': 2,
        'type': 1,
        'minutesBegin': 700,
        'minutesEnd': 760,
        'hall': {'name': 'Малый'},
        'client': {'id': 999, 'name': 'Другой', 'lastName': 'Клиент'},
      },
    ];
    scheduleStickerItems = [
      {
        'schedule': {'id': 1},
        'name': 'САМПО',
        'color': 'FFD966',
      },
    ];
    scheduleChangeItems = [
      {
        'schedule': {'id': 1},
        'teacher': {'name': 'Игорь', 'lastName': 'Петров'},
      },
      {
        'date': 1795046400,
        'schedule': {
          'id': 343,
          'minutesBegin': 1140,
          'group': {'id': 29},
        },
        'teacher': {'name': 'Виталий', 'lastName': 'Семьянов'},
        'sourceTeacher': {'name': 'Диего', 'lastName': 'Кальдерон'},
      },
    ];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final config = AppConfig(
      baseUrl: 'http://127.0.0.1:${server.port}',
      widgetId: 2,
      branchId: 1,
      branchTimezoneOffsetMinutes: 420,
      defaultChromeMajor: 156,
      appVersion: 'test',
    );
    final profile = BrowserProfile.create(
      chromeMajor: 156,
      config: config,
      locales: const [Locale('ru', 'RU')],
    );
    api = ApiClient(profile: profile, config: config);
    repository = WidgetLkRepository(
      api: api,
      config: config,
      clock: BranchClock(now: () => DateTime.utc(2026, 11, 19, 5)),
    );

    server.listen((request) async {
      lastPath = request.uri.path;
      lastBody = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      final path = request.uri.path;
      Object payload;
      if (path.endsWith('/accounts')) {
        payload = {
          'total': 1,
          'items': [
            {
              'id': 514,
              'typeName': 'ПРОФИ',
              'trainings': 24,
              'trainingsUsed': 4,
              'freezeEnable': true,
              'freezeDaysLeft': 21,
              'freezeDaysTotal': 21,
              'validUntil': 1791417600,
            },
          ],
        };
      } else if (path.endsWith('/widget_client_mobile/schedule')) {
        scheduleBody = lastBody;
        payload = {'total': scheduleItems.length, 'items': scheduleItems};
      } else if (path.endsWith('/widget_schedule/stickers')) {
        payload = {
          'total': scheduleStickerItems.length,
          'items': scheduleStickerItems,
        };
      } else if (path.endsWith('/widget_schedule/changes')) {
        payload =
            changesOverride ??
            {'total': scheduleChangeItems.length, 'items': scheduleChangeItems};
      } else if (path.endsWith('/visits')) {
        lastVisitsBody = lastBody;
        payload = {
          'total': 89,
          'items': [
            {
              'id': 1,
              'visitDate': 1795046400,
              'minutesBegin': 1140,
              'target': {
                'id': 29,
                'entity': 'group',
                'level': 'Intermediate',
                'style': {'name': 'Бачата'},
                'teacher1': {'name': 'Мария', 'lastName': 'Иванова'},
              },
              'service': {'number': 514},
              'byAccount': true,
            },
          ],
        };
      } else if (path.endsWith('/bonuses')) {
        payload = {
          'total': 2,
          'items': [
            {
              'id': 20,
              'type': 1,
              'typeText': 'начисление баллов',
              'sum': 450,
              'sumWithSign': 450,
              'created': 1795046400,
              'descriptionTypeText': 'за покупку абонемента',
            },
            {
              'id': 49,
              'type': 3,
              'typeText': 'обнуление баллов',
              'sum': 900,
              'sumWithSign': -900,
              'created': 1794787200,
            },
          ],
        };
      } else if (path.endsWith('/deposits')) {
        payload = {
          'total': 18,
          'items': [
            {
              'id': 1,
              'typeText': 'пополнение счета',
              'sum': 5000,
              'created': 1790000000,
            },
          ],
        };
      } else if (path.endsWith('/widget_client_lk/product_types')) {
        payload = {
          'total': 2,
          'items': [
            [
              {
                'id': 7,
                'name': 'Тест: Минимум',
                'cost': 250,
                'discount': 10,
                'section': {'id': 5, 'name': 'Товары за баллы'},
              },
            ],
            [
              {
                'id': 8,
                'name': 'Тест: Максимум',
                'cost': 300,
                'section': {'id': 5, 'name': 'Товары за баллы'},
              },
            ],
          ],
        };
      } else if (path.endsWith('/schedule') &&
          path.contains('widget_client_lk')) {
        payload = {
          'total': 1,
          'items': [
            {
              'id': 1,
              'type': 2,
              'minutesBegin': 600,
              'minutesEnd': 660,
              'hall': {'name': 'Зал 1'},
              'date': 1795000000,
            },
          ],
        };
      } else if (path.endsWith('/barcode')) {
        payload = {
          'barcode': base64Encode([1, 2, 3]),
        };
      } else {
        payload = {'total': 0, 'items': []};
      }
      request.response.headers.contentType = ContentType(
        'application',
        'json',
        charset: 'utf-8',
      );
      request.response.write(jsonEncode(payload));
      await request.response.close();
    });
  });

  tearDown(() async {
    api.close(force: true);
    await server.close(force: true);
  });

  test('loads accounts with client credentials', () async {
    final accounts = await repository.accounts(session);

    expect(accounts, hasLength(1));
    expect(accounts.first.typeName, 'ПРОФИ');
    expect(accounts.first.visitsLeft, 20);
    expect(accounts.first.freezeAvailable, isTrue);
    expect(lastPath, '/api/public/widget_client_lk/accounts');
    expect(lastBody['filters'], {
      'client_id': 255,
      'secret': 'demo-secret',
      'closedAccountsShown': true,
    });
  });

  test('loads the public day schedule and marks the client items', () async {
    final items = await repository.schedule(session, DateTime(2026, 11, 19));

    expect(items, hasLength(2));
    expect(items.first.minutesBegin, 600);
    expect(items.first.teacherName, 'Андрей Чистяков');
    expect(items.first.isMine, isTrue);
    expect(items.first.stickerName, 'САМПО');
    expect(items.first.changeText, 'Замена: Игорь Петров');
    expect(items.first.substituteTeacherNames, ['Игорь Петров']);
    expect(items.last.isMine, isFalse);
    expect(items.last.title, 'индив');
    expect(items.last.clientName, isNull);
    expect(lastPath, '/api/public/widget_schedule/changes');
    final range = scheduleBody['range'] as Map;
    // The live-verified payload uses plain UTC midnight for the day.
    expect(range['from'], 1795046400);
    expect(range['to'], 1795046400);
    expect(scheduleBody['filters']['individuals'], isTrue);
  });

  test('loads visits with mandatory sort and dedupe-ready paging', () async {
    final page = await repository.visits(session, 2);

    expect(page.total, 89);
    expect(page.items.single.title, 'Бачата');
    expect(page.items.single.teacherNames, ['Мария Иванова']);
    expect(page.items.single.substituteTeacherNames, ['Виталий Семьянов']);
    expect(
      page.items.single.substituteText,
      'Замена: Виталий Семьянов (вместо Диего Кальдерон)',
    );
    expect(page.items.single.serviceNumber, 514);
    expect(page.items.single.byAccount, isTrue);
    expect(lastVisitsBody['sort'], {'visit_date': 'desc', 'created': 'desc'});
    expect(lastVisitsBody['page'], 2);
    expect(lastVisitsBody['filters']['client_id'], 255);
  });

  test('loads bonus history with client auth', () async {
    final page = await repository.bonuses(session, 1);

    expect(page.total, 2);
    expect(page.items.first.signedAmount, 450);
    expect(page.items.last.signedAmount, -900);
    expect(page.items.first.description, 'за покупку абонемента');
    expect(lastBody['filters']['client_id'], 255);
    expect(lastBody['sort'], {'created': 'desc'});
  });

  test('loads deposits with type filter', () async {
    final page = await repository.deposits(session, 1);

    expect(page.total, 18);
    expect(page.items.single.typeText, 'пополнение счета');
    expect(lastBody['filters']['type'], [11, 12, 13]);
  });

  test('loads personal bookings', () async {
    final items = await repository.bookings(session);

    expect(items, hasLength(1));
    expect(items.single.isRent, isTrue);
    expect(lastBody['filters']['secret'], 'demo-secret');
  });

  test('loads the branch catalog without client credentials', () async {
    final products = await repository.productTypes();

    expect(products.map((product) => product.name), [
      'Тест: Минимум',
      'Тест: Максимум',
    ]);
    expect(products.first.cost, 250);
    expect(products.first.sectionName, 'Товары за баллы');
    expect(lastPath, '/api/public/widget_client_lk/product_types');
    expect(lastBody, {
      'branch': {'id': 1},
    });
  });

  test('decodes barcode png', () async {
    final bytes = await repository.barcode(session);

    expect(bytes, [1, 2, 3]);
  });

  test('keeps a cancelled lesson in the list as an inactive item', () async {
    scheduleItems = [
      {
        'id': 1,
        'type': 0,
        'name': 'Бачата ледис',
        'minutesBegin': 600,
        'minutesEnd': 660,
        'hall': {'name': 'Большой зал'},
      },
      {
        'id': 2,
        'type': 0,
        'name': 'Сальса',
        'minutesBegin': 720,
        'minutesEnd': 780,
        'hall': {'name': 'Малый зал'},
      },
    ];
    scheduleStickerItems = [];
    scheduleChangeItems = [
      {
        'date': 1795046400,
        'entity': 'cancel',
        'schedule': {'id': 1},
      },
    ];

    final items = await repository.schedule(session, DateTime(2026, 11, 19));

    expect(items, hasLength(2));
    expect(items.first.id, '1');
    expect(items.first.title, 'Бачата ледис');
    expect(items.first.minutesBegin, 600);
    expect(items.first.isCancelled, isTrue);
    expect(items.last.id, '2');
    expect(items.last.isCancelled, isFalse);
  });

  test('does not apply a cancellation from another occurrence date', () async {
    scheduleItems = [
      {
        'id': 1,
        'type': 0,
        'name': 'Бачата',
        'minutesBegin': 600,
        'minutesEnd': 660,
      },
    ];
    scheduleStickerItems = [];
    scheduleChangeItems = [
      {
        'date': 1795132800,
        'entity': 'cancel',
        'schedule': {'id': 1},
      },
    ];

    final items = await repository.schedule(session, DateTime(2026, 11, 19));

    expect(items, hasLength(1));
    expect(items.single.isCancelled, isFalse);
  });

  test(
    'transfer marks the source and leaves an existing target untouched',
    () async {
      scheduleItems = [
        {
          'id': 10,
          'type': 0,
          'minutesBegin': 1080,
          'minutesEnd': 1140,
          'hall': {'name': 'Большой зал'},
          'group': {
            'style': {'name': 'Растяжка'},
          },
        },
        {
          'id': 11,
          'type': 0,
          'minutesBegin': 1140,
          'minutesEnd': 1200,
          'hall': {'name': 'Средний зал'},
          'group': {
            'style': {'name': 'Растяжка'},
          },
        },
      ];
      scheduleStickerItems = [
        {
          'schedule': {'id': 10},
          'name': 'САМПО',
          'color': 'FFFF00',
        },
        {
          'schedule': {'id': 11},
          'name': 'АРЕНДА',
          'color': '111111',
        },
      ];
      scheduleChangeItems = [
        {
          'date': 1795046400,
          'entity': 'transfer',
          'schedule': {
            'id': 10,
            'type': 0,
            'minutesBegin': 1080,
            'minutesEnd': 1140,
            'hall': {'name': 'Большой зал'},
            'group': {
              'style': {'name': 'Растяжка'},
            },
          },
          'newSchedule': {
            'id': 11,
            'type': 0,
            'date': 1795046400,
            'minutesBegin': 1140,
            'minutesEnd': 1200,
            'hall': {'name': 'Средний зал'},
            'group': {
              'style': {'name': 'Растяжка'},
            },
          },
        },
      ];

      final items = await repository.schedule(session, DateTime(2026, 11, 19));

      expect(items, hasLength(2));
      final source = items.first;
      expect(source.id, '10');
      expect(source.minutesBegin, 1080);
      expect(source.hallName, 'Большой зал');
      expect(source.isTransferred, isTrue);
      expect(source.isCancelled, isFalse);
      expect(source.isInactive, isTrue);
      expect(source.transferredTo?.targetId, '11');
      expect(source.transferredTo?.date, DateTime.utc(2026, 11, 19));
      expect(source.transferredTo?.minutesBegin, 1140);
      expect(source.stickerName, 'САМПО');
      expect(source.stickerColor, 'FFFF00');

      final target = items.last;
      expect(target.id, '11');
      expect(target.minutesBegin, 1140);
      expect(target.hallName, 'Средний зал');
      expect(target.isTransferred, isFalse);
      expect(target.isCancelled, isFalse);
      expect(target.isInactive, isFalse);
      expect(target.stickerName, 'АРЕНДА');
      expect(target.stickerColor, '111111');
    },
  );

  test(
    'transfer does not synthesize a target missing from the current items',
    () async {
      scheduleItems = [
        {
          'id': 1740,
          'type': 2,
          'minutesBegin': 1080,
          'minutesEnd': 1140,
          'hall': {'name': 'Большой зал'},
          'regular': true,
          'day': 1,
          'client': {'id': 159},
        },
        {
          'id': 1985,
          'type': 2,
          'minutesBegin': 1140,
          'minutesEnd': 1200,
          'hall': {'name': 'Малый'},
          'regular': false,
          'date': 1795046400,
          'client': {'id': 255},
        },
      ];
      scheduleStickerItems = [
        {
          'schedule': {'id': 1740},
          'name': 'сампо',
          'color': 'FFFF00',
        },
        {
          'schedule': {'id': 1985},
          'name': 'сампо',
          'color': 'FFD966',
        },
      ];
      scheduleChangeItems = [
        {
          'id': 94,
          'date': 1795046400,
          'entity': 'transfer',
          'schedule': {
            'id': 1740,
            'type': 2,
            'minutesBegin': 1080,
            'minutesEnd': 1140,
            'hall': {'name': 'Большой зал'},
          },
          'newSchedule': {
            'id': 1938,
            'type': 2,
            'date': 1795046400,
            'minutesBegin': 1140,
            'minutesEnd': 1200,
            'hall': {'name': 'Малый'},
            'client': {'id': 999, 'name': 'Не показывать'},
          },
        },
      ];

      final items = await repository.schedule(session, DateTime(2026, 11, 19));

      expect(items.map((item) => item.id), ['1740', '1985']);
      expect(items.where((item) => item.id == '1938'), isEmpty);

      final source = items.first;
      expect(source.minutesBegin, 1080);
      expect(source.minutesEnd, 1140);
      expect(source.hallName, 'Большой зал');
      expect(source.isTransferred, isTrue);
      expect(source.isInactive, isTrue);
      expect(source.isCancelled, isFalse);
      expect(source.transferredTo?.targetId, '1938');
      expect(source.transferredTo?.date, DateTime.utc(2026, 11, 19));
      expect(source.transferredTo?.minutesBegin, 1140);
      expect(source.stickerName, 'сампо');
      expect(source.stickerColor, 'FFFF00');
      expect(source.clientId, 159);
      expect(source.isMine, isFalse);

      final existingRental = items.last;
      expect(existingRental.minutesBegin, 1140);
      expect(existingRental.hallName, 'Малый');
      expect(existingRental.isTransferred, isFalse);
      expect(existingRental.isInactive, isFalse);
      expect(existingRental.stickerName, 'сампо');
      expect(existingRental.stickerColor, 'FFD966');
    },
  );

  test(
    'transfer from another occurrence date does not mark the source',
    () async {
      scheduleItems = [
        {'id': 30, 'type': 0, 'minutesBegin': 600, 'minutesEnd': 660},
      ];
      scheduleStickerItems = [];
      scheduleChangeItems = [
        {
          'date': 1795132800,
          'entity': 'transfer',
          'schedule': {'id': 30},
          'newSchedule': {
            'id': 31,
            'type': 0,
            'date': 1795132800,
            'minutesBegin': 600,
            'minutesEnd': 660,
          },
        },
      ];

      final items = await repository.schedule(session, DateTime(2026, 11, 19));

      expect(items, hasLength(1));
      expect(items.single.id, '30');
      expect(items.single.isTransferred, isFalse);
      expect(items.single.isInactive, isFalse);
    },
  );

  test('schedule fails when the changes endpoint fails', () async {
    changesOverride = {
      'success': false,
      'message': 'Сервис изменений временно не работает',
    };

    await expectLater(
      repository.schedule(session, DateTime(2026, 11, 19)),
      throwsA(
        isA<VendorFailure>().having(
          (error) => error.message,
          'message',
          'Сервис изменений временно не работает',
        ),
      ),
    );
  });
}
