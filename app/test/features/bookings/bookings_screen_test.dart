import 'dart:async';

import 'package:dance/app/providers.dart';
import 'package:dance/core/data/data_providers.dart';
import 'package:dance/core/models/booking.dart';
import 'package:dance/core/network/api_failure.dart';
import 'package:dance/core/time/branch_clock.dart';
import 'package:dance/core/ui/theme.dart';
import 'package:dance/core/ui/theme_controller.dart';
import 'package:dance/features/bookings/bookings_card.dart';
import 'package:dance/features/bookings/bookings_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ru_RU');
  });

  final clock = BranchClock(now: () => DateTime.utc(2026, 11, 20, 4));

  final rentBooking = Booking(
    id: '4001',
    type: 2,
    hallName: 'Средний зал',
    branchName: "D'arky Dance · Главный",
    startsAt: DateTime.parse('2026-11-23T19:00:00+07:00'),
    minutesBegin: 19 * 60,
    minutesEnd: 20 * 60,
  );

  final pastBooking = Booking(
    id: '4000',
    type: 2,
    hallName: 'Малый зал',
    startsAt: DateTime.parse('2026-11-19T19:00:00+07:00'),
    minutesBegin: 19 * 60,
    minutesEnd: 20 * 60,
  );

  final lessonBooking = Booking(
    id: '4002',
    type: 0,
    title: 'Бачата Beginner',
    hallName: 'Большой зал',
    startsAt: DateTime.parse('2026-11-24T19:00:00+07:00'),
    minutesBegin: 19 * 60,
    minutesEnd: 20 * 60,
  );

  Future<void> pumpScreen(
    WidgetTester tester, {
    required List<Booking> Function() load,
    VoidCallback? onOpenSchedule,
    ExternalUrlLauncher? launchExternalUrl,
    double textScale = 1.0,
    bool showBranch = false,
  }) async {
    SharedPreferences.setMockInitialValues(
      showBranch ? {'show_branch': true} : const {},
    );
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchClockProvider.overrideWithValue(clock),
          bookingsProvider.overrideWith((ref) async => load()),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: BookingsScreen(
            onOpenSchedule: onOpenSchedule,
            launchExternalUrl: launchExternalUrl,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders upcoming bookings and hides past ones', (tester) async {
    await pumpScreen(tester, load: () => [pastBooking, rentBooking]);

    expect(find.text('Записи'), findsOneWidget);
    expect(find.text('1 запись'), findsOneWidget);
    expect(find.text('23'), findsOneWidget);
    expect(find.text('НОЯ'), findsOneWidget);
    expect(find.text('АРЕНДА ЗАЛА'), findsOneWidget);
    expect(find.text('Средний зал'), findsOneWidget);
    expect(find.text("D'arky Dance · Главный"), findsNothing);
    expect(find.text('19:00–20:00'), findsOneWidget);
    expect(find.text('ПН'), findsOneWidget);
    expect(find.textContaining('понедельник'), findsNothing);
    expect(find.text('Отменить запись'), findsNothing);
    expect(find.text('Для отмены свяжитесь с администратором'), findsOneWidget);
    expect(find.textContaining('не позднее чем за 30 минут'), findsOneWidget);
    expect(find.textContaining('Запись на групповые'), findsNothing);
    expect(find.text('Хотите записаться?'), findsNothing);

    expect(find.text('Малый зал'), findsNothing);
    expect(find.text('19'), findsNothing);
  });

  testWidgets('weekday sits in a colored square below the date', (
    tester,
  ) async {
    await pumpScreen(tester, load: () => [rentBooking]);

    final badge = find.byKey(bookingWeekdayBadgeKey);
    expect(badge, findsOneWidget);
    expect(tester.getSize(badge), const Size(24, 24));
    expect(
      tester.getTopLeft(badge).dy,
      greaterThan(tester.getBottomLeft(find.text('НОЯ')).dy),
    );

    final decoration =
        tester.widget<Container>(badge).decoration! as BoxDecoration;
    expect(decoration.color, AppPalette.light.pinkDeep);
    expect(decoration.borderRadius, BorderRadius.circular(6));
    final label = tester.widget<Text>(
      find.descendant(of: badge, matching: find.text('ПН')),
    );
    expect(label.style?.color, AppPalette.light.surface);
  });

  testWidgets('booking time sits under the hall beside the date badge', (
    tester,
  ) async {
    await pumpScreen(tester, load: () => [rentBooking]);

    final badge = tester.getRect(find.byKey(bookingWeekdayBadgeKey));
    final hall = tester.getRect(find.text('Средний зал'));
    final time = tester.getRect(find.text('19:00–20:00'));

    expect(time.left, greaterThan(badge.right));
    expect(time.top, greaterThanOrEqualTo(hall.bottom));
    expect(time.bottom, lessThan(badge.bottom));
    expect(find.byIcon(Icons.calendar_today_outlined), findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('booking-card-4001'))).height,
      lessThan(160),
    );
  });

  testWidgets('compact group booking keeps its action and is shorter', (
    tester,
  ) async {
    await pumpScreen(tester, load: () => [lessonBooking]);

    final card = find.byKey(const ValueKey('booking-card-4002'));
    expect(
      find.descendant(of: card, matching: find.text('Отменить запись')),
      findsOneWidget,
    );
    expect(tester.getSize(card).height, lessThan(195));
    expect(tester.takeException(), isNull);
  });

  testWidgets('branch line appears under time only when enabled', (
    tester,
  ) async {
    await pumpScreen(tester, load: () => [rentBooking], showBranch: true);

    final branch = find.text("D'arky Dance · Главный");
    final time = tester.getRect(find.text('19:00–20:00'));
    final branchRect = tester.getRect(branch);

    expect(branch, findsOneWidget);
    expect(
      branchRect.left,
      greaterThan(tester.getRect(find.byKey(bookingWeekdayBadgeKey)).right),
    );
    expect(branchRect.top, greaterThan(time.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pull-to-refresh reloads bookings', (tester) async {
    var loads = 0;
    await pumpScreen(
      tester,
      load: () {
        loads++;
        return loads == 1 ? [rentBooking] : [lessonBooking];
      },
    );

    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.text('Средний зал'), findsOneWidget);
    expect(find.text('Большой зал'), findsNothing);
    final before = loads;

    await tester.fling(find.byType(ListView), const Offset(0, 320), 1000);
    await tester.pumpAndSettle();

    expect(loads, greaterThan(before));
    expect(find.text('Средний зал'), findsNothing);
    expect(find.text('Большой зал'), findsOneWidget);
    expect(find.text('ВТ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cards are sorted by date and time', (tester) async {
    final later = Booking(
      id: '2',
      type: 0,
      title: 'Бачата Beginner',
      hallName: 'Большой зал',
      startsAt: DateTime.parse('2026-11-25T19:00:00+07:00'),
      minutesBegin: 19 * 60,
      minutesEnd: 20 * 60,
    );
    final sooner = Booking(
      id: '1',
      type: 1,
      hallName: 'Малый зал',
      startsAt: DateTime.parse('2026-11-21T10:00:00+07:00'),
      minutesBegin: 10 * 60,
      minutesEnd: 11 * 60,
    );

    await pumpScreen(tester, load: () => [later, sooner]);

    expect(find.text('2 записи'), findsOneWidget);
    expect(find.text('БАЧАТА BEGINNER'), findsOneWidget);
    expect(find.text('ИНДИВИДУАЛЬНОЕ ЗАНЯТИЕ'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Малый зал')).dy,
      lessThan(tester.getTopLeft(find.text('Большой зал')).dy),
    );
  });

  testWidgets('cancel button opens the cabinet sheet and launches the URL', (
    tester,
  ) async {
    Uri? launched;
    Future<bool> launcher(Uri uri) async {
      launched = uri;
      return true;
    }

    await pumpScreen(
      tester,
      load: () => [lessonBooking],
      launchExternalUrl: launcher,
    );

    await tester.tap(find.text('Отменить запись'));
    await tester.pumpAndSettle();

    expect(find.text('Отмена записи'), findsOneWidget);
    expect(
      find.textContaining('В приложении отмена пока недоступна'),
      findsOneWidget,
    );
    expect(find.text('Открыть кабинет клуба'), findsOneWidget);

    await tester.tap(find.text('Открыть кабинет клуба'));
    await tester.pumpAndSettle();

    expect(
      launched,
      Uri.parse('https://4621c03198bd6735334088.impulsemini.ru/widget/2'),
    );
    expect(find.text('Отмена записи'), findsNothing);
  });

  testWidgets('failed browser launch is reported, not silently dropped', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      load: () => [lessonBooking],
      launchExternalUrl: (uri) async => false,
    );

    await tester.tap(find.text('Отменить запись'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Открыть кабинет клуба'));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось открыть браузер'), findsOneWidget);
  });

  testWidgets('empty state offers the schedule button', (tester) async {
    var opened = false;
    await pumpScreen(
      tester,
      load: () => [],
      onOpenSchedule: () => opened = true,
    );

    expect(find.text('0 записей'), findsOneWidget);
    expect(find.text('Пока нет записей'), findsOneWidget);
    expect(find.text('Хотите записаться?'), findsNothing);

    await tester.tap(find.text('Открыть расписание'));
    await tester.pumpAndSettle();

    expect(opened, isTrue);
  });

  testWidgets('error state shows a reason and retries the provider', (
    tester,
  ) async {
    var attempts = 0;
    await pumpScreen(
      tester,
      load: () {
        attempts++;
        if (attempts == 1) throw const NetworkFailure();
        return [rentBooking];
      },
    );

    expect(find.text('Не удалось загрузить записи'), findsWidgets);
    expect(find.text('Нет соединения с интернетом'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);

    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('1 запись'), findsOneWidget);
    expect(find.text('23'), findsOneWidget);
    expect(find.text('НОЯ'), findsOneWidget);
  });

  testWidgets('reveals the loaded state after a pending future', (
    tester,
  ) async {
    final completer = Completer<List<Booking>>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchClockProvider.overrideWithValue(clock),
          bookingsProvider.overrideWith((ref) => completer.future),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const BookingsScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('Загружаем записи…'), findsWidgets);

    completer.complete([]);
    await tester.pumpAndSettle();

    expect(find.text('Пока нет записей'), findsOneWidget);
  });

  testWidgets('fits a 360 dp screen at 1.3 text scale', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final later = Booking(
      id: '2',
      type: 0,
      title: 'Бачата Beginner',
      hallName: 'Большой зал',
      branchName: "D'arky Dance · Главный",
      startsAt: DateTime.parse('2026-11-25T19:00:00+07:00'),
      minutesBegin: 19 * 60,
      minutesEnd: 20 * 60,
    );

    await pumpScreen(
      tester,
      load: () => [rentBooking, later],
      onOpenSchedule: () {},
      textScale: 1.3,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('2 записи'), findsOneWidget);
    expect(find.text('Отменить запись'), findsOneWidget);
    expect(find.text('Для отмены свяжитесь с администратором'), findsOneWidget);
    expect(find.text('Хотите записаться?'), findsNothing);
  });
}
