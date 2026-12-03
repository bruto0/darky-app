import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/data_providers.dart';
import '../../core/ui/theme.dart';
import 'schedule_providers.dart';
import 'schedule_section.dart';

/// Schedule tab: one scrollable day schedule, refreshed by pulling down.
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.scheduleBg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: palette.pink,
          backgroundColor: palette.surface,
          onRefresh: () async {
            final day = ref.read(scheduleSelectedDayProvider);
            ref.invalidate(scheduleDayProvider(day));
            try {
              await ref.read(scheduleDayProvider(day).future);
            } catch (_) {
              // The error state is rendered by ScheduleSection.
            }
          },
          child: const CustomScrollView(
            physics: AlwaysScrollableScrollPhysics(),
            slivers: [ScheduleSection(bottomPadding: 24)],
          ),
        ),
      ),
    );
  }
}
