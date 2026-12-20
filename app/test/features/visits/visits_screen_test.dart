import 'package:dance/core/data/data_providers.dart';
import 'package:dance/core/models/paged.dart';
import 'package:dance/core/models/visit.dart';
import 'package:dance/core/settings/app_settings.dart';
import 'package:dance/core/ui/theme.dart';
import 'package:dance/core/ui/theme_controller.dart';
import 'package:dance/features/visits/visits_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs({bool showBranch = false}) async {
  SharedPreferences.setMockInitialValues(
    showBranch ? {AppSettingsController.showBranchKey: true} : const {},
  );
  return SharedPreferences.getInstance();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ru_RU');
  });

  testWidgets('renders the first page with branch hidden by default', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final visits = [
      Visit(
        id: '2001',
        title: 'Бачата Dominican flow',
        visitedAt: DateTime.utc(2026, 11, 17, 18, 30),
        byAccount: true,
        serviceNumber: 514,
        teacherNames: const ['Кальдерон Диего', 'Губина Наталья'],
        branchName: 'Главный',
        styleColor: 'C27BA0',
      ),
      Visit(
        id: '2002',
        title: 'Малый зал',
        visitedAt: DateTime.utc(2026, 11, 16, 10),
        byAccount: false,
        branchName: 'Главный',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(await _prefs()),
          visitsPageProvider.overrideWith(
            (ref, page) async => Paged(
              items: page == 1 ? visits : const <Visit>[],
              total: visits.length,
              page: page,
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const VisitsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Посещения'), findsOneWidget);
    expect(find.text('2 посещения'), findsNWidgets(2));
    // 18:30 UTC is the next day in the UTC+7 branch.
    expect(find.text('18.11.2026 · Ср'), findsOneWidget);
    expect(find.text('Абонемент № 514'), findsOneWidget);
    expect(find.text('Разовое занятие'), findsOneWidget);
    expect(find.text('Бачата Dominican flow'), findsOneWidget);
    expect(find.text('Главный'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the branch line when the setting is enabled', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final visit = Visit(
      id: '2001',
      title: 'Бачата Dominican flow',
      visitedAt: DateTime.utc(2026, 11, 17, 18, 30),
      byAccount: true,
      serviceNumber: 514,
      teacherNames: const ['Кальдерон Диего', 'Губина Наталья'],
      branchName: 'Главный',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await _prefs(showBranch: true),
          ),
          visitsPageProvider.overrideWith(
            (ref, page) async => Paged(
              items: page == 1 ? [visit] : const <Visit>[],
              total: 1,
              page: page,
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const VisitsScreen()),
        ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Главный'), findsOneWidget);
    expect(find.byIcon(Icons.place_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the empty state when there are no visits', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(await _prefs()),
          visitsPageProvider.overrideWith(
            (ref, page) async =>
                Paged<Visit>(items: const [], total: 0, page: page),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const VisitsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 посещений'), findsOneWidget);
    expect(find.text('Пока нет посещений'), findsOneWidget);
    expect(find.text('Обновить'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('collapses all month groups except the newest at launch', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final visits = [
      Visit(
        id: 'nov',
        title: 'Ноябрьский визит',
        visitedAt: DateTime.utc(2026, 11, 20, 9),
      ),
      Visit(
        id: 'oct',
        title: 'Октябрьский визит',
        visitedAt: DateTime.utc(2026, 10, 20, 9),
      ),
      Visit(
        id: 'sep',
        title: 'Сентябрьский визит',
        visitedAt: DateTime.utc(2026, 9, 20, 9),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(await _prefs()),
          visitsPageProvider.overrideWith(
            (ref, page) async => Paged(
              items: page == 1 ? visits : const <Visit>[],
              total: visits.length,
              page: page,
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const VisitsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ноябрь 2026'), findsOneWidget);
    expect(find.text('Октябрь 2026'), findsOneWidget);
    expect(find.text('Сентябрь 2026'), findsOneWidget);
    expect(find.text('Ноябрьский визит'), findsOneWidget);
    expect(find.text('Октябрьский визит'), findsNothing);
    expect(find.text('Сентябрьский визит'), findsNothing);

    await tester.tap(find.text('Сентябрь 2026'));
    await tester.pumpAndSettle();

    expect(find.text('Сентябрьский визит'), findsOneWidget);
  });

  testWidgets('expanding the last loaded group requests the next page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final firstPage = [
      Visit(
        id: 'nov-first',
        title: 'Ноябрьский визит',
        visitedAt: DateTime.utc(2026, 11, 20, 9),
      ),
      Visit(
        id: 'oct-last-loaded',
        title: 'Последний загруженный визит',
        visitedAt: DateTime.utc(2026, 10, 20, 9),
      ),
    ];
    final requestedPages = <int>[];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(await _prefs()),
          visitsPageProvider.overrideWith((ref, page) async {
            requestedPages.add(page);
            return Paged(
              items: page == 1 ? firstPage : const <Visit>[],
              total: 25,
              page: page,
            );
          }),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const VisitsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestedPages, [1]);
    expect(find.text('Последний загруженный визит'), findsNothing);

    // Expand the oldest group that contains the last loaded visit.
    await tester.tap(find.text('Октябрь 2026'));
    await tester.pumpAndSettle();

    expect(requestedPages, contains(2));
  });

  testWidgets(
    'loads the next page on scroll and drops page-boundary duplicates',
    (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Visit fakeVisit(int index) {
      return Visit(
        id: 'visit-$index',
        title: 'Визит $index',
        visitedAt: DateTime.utc(2026, 11, 17, 10),
        byAccount: true,
        serviceNumber: 514,
        branchName: 'Главный',
      );
    }

      final firstPage = [
        for (var index = 0; index < 20; index++) fakeVisit(index),
      ];
    final secondPage = [
      fakeVisit(19), // duplicate on the page boundary
      for (var index = 20; index < 25; index++) fakeVisit(index),
    ];
    final requestedPages = <int>[];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
            sharedPreferencesProvider.overrideWithValue(await _prefs()),
          visitsPageProvider.overrideWith((ref, page) async {
            requestedPages.add(page);
            final items = switch (page) {
              1 => firstPage,
              2 => secondPage,
              _ => const <Visit>[],
            };
            return Paged(items: items, total: 25, page: page);
          }),
        ],
          child: MaterialApp(theme: AppTheme.light, home: const VisitsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestedPages, [1]);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(requestedPages, contains(2));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();

    expect(find.text('25 посещений'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    },
  );
}
