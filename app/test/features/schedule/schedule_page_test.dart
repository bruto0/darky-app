import 'package:dance/app/providers.dart';
import 'package:dance/core/data/data_providers.dart';
import 'package:dance/core/ui/theme.dart';
import 'package:dance/features/schedule/schedule_screen.dart';
import 'package:dance/features/schedule/schedule_section.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_support.dart';

void main() {
  testWidgets('schedule tab is one scroll with no floating refresh button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchClockProvider.overrideWithValue(fixedClock()),
          scheduleDayProvider.overrideWith((ref, day) async {
            return [
              for (var index = 0; index < 6; index++)
                scheduleItem(
                  id: '$index',
                  type: 0,
                  clientId: 999,
                  hallName: 'Большой зал',
                  minutesBegin: 540 + index * 30,
                  minutesEnd: 570 + index * 30,
                ),
            ];
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ScheduleScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ScheduleSection), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule_fab_button')), findsNothing);
    expect(find.byType(Scrollable), findsOneWidget);
  });

  testWidgets('pulling the schedule down reloads the selected day', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var calls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          branchClockProvider.overrideWithValue(fixedClock()),
          scheduleDayProvider.overrideWith((ref, day) async {
            calls++;
            return [
              scheduleItem(
                id: 'one',
                type: 0,
                clientId: 999,
                hallName: 'Большой зал',
                minutesBegin: 540,
                minutesEnd: 600,
              ),
            ];
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ScheduleScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = calls;

    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(calls, greaterThan(before));
  });
}
