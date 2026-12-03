import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';

/// Currently selected schedule day, shared by the schedule screen and its
/// section.
///
/// The section owns the week strip and writes this value; the screen reads it
/// for pull-to-refresh. The initial value is the branch-local today (never the
/// device date).
final scheduleSelectedDayProvider = StateProvider<DateTime>((ref) {
  final clock = ref.watch(branchClockProvider);
  final today = clock.dayStart(clock.branchNow());
  return today;
});
