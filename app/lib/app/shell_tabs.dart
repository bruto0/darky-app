import 'package:material_ui/material_ui.dart';

/// Stable branch indices of the shell router (see `router.dart`).
const int homeBranchIndex = 0;
const int scheduleBranchIndex = 1;
const int visitsBranchIndex = 2;
const int purchasesBranchIndex = 3;
const int bonusesBranchIndex = 4;
const int productsBranchIndex = 5;
const int bookingsBranchIndex = 6;

/// One bottom-navigation tab, addressed by its [branchIndex] in the
/// [StatefulShellRoute] built by `router.dart`.
class ShellTab {
  const ShellTab({
    required this.branchIndex,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final int branchIndex;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// All tabs in branch order: home, schedule, visits, purchases, bonuses,
/// products, bookings. The bottom bar shows a filtered view of this list.
const List<ShellTab> shellTabs = [
  ShellTab(
    branchIndex: homeBranchIndex,
    label: 'Абонементы',
    icon: Icons.account_balance_wallet_outlined,
    selectedIcon: Icons.account_balance_wallet,
  ),
  ShellTab(
    branchIndex: scheduleBranchIndex,
    label: 'Расписание',
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month,
  ),
  ShellTab(
    branchIndex: visitsBranchIndex,
    label: 'Посещения',
    icon: Icons.directions_walk_outlined,
    selectedIcon: Icons.directions_walk,
  ),
  ShellTab(
    branchIndex: purchasesBranchIndex,
    label: 'Покупки',
    icon: Icons.shopping_bag_outlined,
    selectedIcon: Icons.shopping_bag,
  ),
  ShellTab(
    branchIndex: bonusesBranchIndex,
    label: 'Баллы',
    icon: Icons.stars_outlined,
    selectedIcon: Icons.stars,
  ),
  ShellTab(
    branchIndex: productsBranchIndex,
    label: 'Товары за баллы',
    icon: Icons.inventory_2_outlined,
    selectedIcon: Icons.inventory_2,
  ),
  ShellTab(
    branchIndex: bookingsBranchIndex,
    label: 'Записи',
    icon: Icons.event_outlined,
    selectedIcon: Icons.event,
  ),
];

/// Tabs shown in the bottom bar for the current settings.
///
/// With [showPoints] the bar shows all seven tabs; without it the bonuses
/// (branch 4) and products (branch 5) tabs are hidden.
List<ShellTab> visibleShellTabs({required bool showPoints}) {
  if (showPoints) return shellTabs;
  return [
    for (final tab in shellTabs)
      if (tab.branchIndex != bonusesBranchIndex &&
          tab.branchIndex != productsBranchIndex)
        tab,
  ];
}

/// Position of [branchIndex] in the visible tab list, or -1 if the branch is
/// hidden.
int visibleTabIndexForBranch(int branchIndex, {required bool showPoints}) {
  final tabs = visibleShellTabs(showPoints: showPoints);
  for (var i = 0; i < tabs.length; i++) {
    if (tabs[i].branchIndex == branchIndex) return i;
  }
  return -1;
}

/// Branch index behind a visible tab position, or null if [visibleIndex] is
/// out of range.
int? branchIndexForVisibleTab(int visibleIndex, {required bool showPoints}) {
  final tabs = visibleShellTabs(showPoints: showPoints);
  if (visibleIndex < 0 || visibleIndex >= tabs.length) return null;
  return tabs[visibleIndex].branchIndex;
}

/// Branch to switch to when the active [branchIndex] is not visible, or null
/// when it is still visible.
///
/// Hidden branches (bonuses and products) fall back to purchases.
int? hiddenBranchFallback(int branchIndex, {required bool showPoints}) {
  if (visibleTabIndexForBranch(branchIndex, showPoints: showPoints) >= 0) {
    return null;
  }
  return purchasesBranchIndex;
}
