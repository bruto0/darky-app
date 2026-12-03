/// Public entry point of the schedule feature.
///
/// The schedule lives on its own tab. `ScheduleScreen` owns the scrollable
/// refreshable page; `ScheduleSection` provides the sliver body:
///
/// ```dart
/// CustomScrollView(
///   slivers: [ScheduleSection()],
/// )
/// ```
///
/// `ScheduleSection` returns slivers and must not be wrapped in a box or a
/// nested scrollable.
library;

export 'schedule_card.dart';
export 'schedule_filters.dart';
export 'schedule_format.dart';
export 'schedule_providers.dart';
export 'schedule_screen.dart';
export 'schedule_section.dart';
