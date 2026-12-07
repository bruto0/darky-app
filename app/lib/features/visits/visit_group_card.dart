import 'package:material_ui/material_ui.dart';

import '../../core/time/branch_clock.dart';
import '../../core/ui/theme.dart';
import 'visit_history_utils.dart';
import 'visits_screen.dart';

/// One month card. The summary is visible in both states; visits are only
/// rendered when [expanded] is true.
class VisitGroupCard extends StatelessWidget {
  const VisitGroupCard({
    super.key,
    required this.group,
    required this.expanded,
    required this.clock,
    required this.onToggle,
  });

  final VisitMonthGroup group;
  final bool expanded;
  final BranchClock clock;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final summary = group.directions;

    return Container(
      key: ValueKey('visit-group-${group.key}'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.line),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                group.label,
                                style: text.titleLarge?.copyWith(
                                  fontSize: 19,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                formatVisitsCount(group.visits.length),
                                style: text.bodySmall?.copyWith(
                                  color: palette.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: expanded
                                ? palette.bg
                                : palette.pinkSoft,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: AnimatedRotation(
                            turns: expanded ? 0 : 0.5,
                            duration: const Duration(milliseconds: 160),
                            child: Icon(
                              Icons.keyboard_arrow_up_rounded,
                              size: 19,
                              color: expanded
                                  ? palette.ink2
                                  : palette.pinkDeep,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          for (final item in summary)
                            _DirectionChip(item: item),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (expanded && group.visits.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                children: [
                  for (var index = 0;
                      index < group.visits.length;
                      index++)
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: index == group.visits.length - 1 ? 0 : 8,
                      ),
                      child: VisitCard(
                        visit: group.visits[index],
                        clock: clock,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DirectionChip extends StatelessWidget {
  const _DirectionChip({required this.item});

  final VisitDirectionCount item;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final label = item.label.toLowerCase();
    final Color background;
    final Color foreground;
    if (label == 'индив') {
      background = palette.violetSoft;
      foreground = palette.violet;
    } else if (label == 'сампо') {
      background = palette.yellow.withValues(alpha: 0.24);
      foreground = palette.brightness == Brightness.dark
          ? const Color(0xFFF0D36A)
          : const Color(0xFF7F6511);
    } else {
      background = palette.pinkSoft;
      foreground = palette.pinkDeep;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        '${item.label} ${item.count}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}
