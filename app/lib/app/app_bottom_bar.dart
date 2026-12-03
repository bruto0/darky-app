import 'package:material_ui/material_ui.dart';

import '../core/ui/theme.dart';
import 'shell_tabs.dart';

/// Bottom navigation with a stable primary row and an optional second row
/// for the points-only tabs.
///
/// The primary row contains Абонементы, Расписание, Посещения, Покупки and
/// Записи. When points are enabled, a second row with Баллы and Товары за
/// баллы is rendered below it; when points are disabled, that row is removed
/// completely.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({
    super.key,
    required this.showPoints,
    required this.currentBranch,
    required this.onSelected,
  });

  final bool showPoints;
  final int currentBranch;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final primary = [
      for (final tab in visibleShellTabs(showPoints: false)) tab,
    ];
    final points = showPoints
        ? [
            for (final tab in visibleShellTabs(showPoints: true))
              if (tab.branchIndex == bonusesBranchIndex ||
                  tab.branchIndex == productsBranchIndex)
                tab,
          ]
        : const <ShellTab>[];

    return Material(
      color: palette.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: palette.line)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KeyedSubtree(
                key: const ValueKey('bottom-tabs-primary'),
                child: _TabRow(
                  tabs: primary,
                  currentBranch: currentBranch,
                  onSelected: onSelected,
                ),
              ),
              if (points.isNotEmpty) ...[
                Divider(height: 1, thickness: 1, color: palette.line),
                KeyedSubtree(
                  key: const ValueKey('bottom-tabs-points'),
                  child: _TabRow(
                    tabs: points,
                    currentBranch: currentBranch,
                    onSelected: onSelected,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TabRow extends StatelessWidget {
  const _TabRow({
    required this.tabs,
    required this.currentBranch,
    required this.onSelected,
  });

  final List<ShellTab> tabs;
  final int currentBranch;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final tab in tabs)
          Expanded(
            child: _TabButton(
              tab: tab,
              selected: tab.branchIndex == currentBranch,
              onTap: () => onSelected(tab.branchIndex),
            ),
          ),
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final ShellTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final color = selected ? palette.pinkDeep : palette.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 44,
                height: 27,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? palette.pinkSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  selected ? tab.selectedIcon : tab.icon,
                  size: 21,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.labelSmall?.copyWith(
                  color: color,
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
