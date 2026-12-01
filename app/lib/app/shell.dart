import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/settings/app_settings.dart';
import '../core/ui/theme.dart';
import 'shell_tabs.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int? _pendingFallbackBranch;

  @override
  Widget build(BuildContext context) {
    final showPoints = ref.watch(appSettingsProvider).showPoints;
    final currentBranch = widget.navigationShell.currentIndex;
    final fallback = hiddenBranchFallback(
      currentBranch,
      showPoints: showPoints,
    );
    if (fallback != null) {
      _scheduleFallback(fallback);
    }

    final selectedIndex = visibleTabIndexForBranch(
      currentBranch,
      showPoints: showPoints,
    );
    // While the post-frame fallback is pending the current branch has no
    // visible destination; highlight the branch we are switching to so
    // selectedIndex never falls outside the visible destinations.
    final effectiveSelected = selectedIndex >= 0
        ? selectedIndex
        : visibleTabIndexForBranch(
            fallback ?? purchasesBranchIndex,
            showPoints: showPoints,
          );

    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: effectiveSelected < 0 ? 0 : effectiveSelected,
        onDestinationSelected: (index) {
          final branch = branchIndexForVisibleTab(
            index,
            showPoints: showPoints,
          );
          if (branch == null) return;
          widget.navigationShell.goBranch(
            branch,
            initialLocation: branch == currentBranch,
          );
        },
        destinations: [
          for (final tab in visibleShellTabs(showPoints: showPoints))
            NavigationDestination(
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.selectedIcon),
              label: tab.label,
            ),
        ],
      ),
    );
  }

  void _scheduleFallback(int branch) {
    if (_pendingFallbackBranch == branch) return;
    _pendingFallbackBranch = branch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pendingFallbackBranch = null;
      widget.navigationShell.goBranch(branch);
    });
  }
}

class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.child,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: palette.ink,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'D',
                    style: text.titleMedium?.copyWith(
                      color: palette.bg,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  "D'arky",
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            Text(eyebrow.toUpperCase(), style: text.labelSmall),
            const SizedBox(height: 6),
            Text(title, style: text.headlineLarge),
            const SizedBox(height: 8),
            Text(subtitle, style: text.bodyLarge),
            const SizedBox(height: 22),
            child ?? const SizedBox.shrink(),
            const SizedBox(height: 18),
            _ContractCard(icon: icon),
          ],
        ),
      ),
    );
  }
}

class _ContractCard extends StatelessWidget {
  const _ContractCard({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: palette.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: palette.violetSoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, size: 21, color: palette.violet),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Раздел в разработке', style: text.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Каркас, темы и контракты готовы. Экран собирается на следующем этапе.',
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
