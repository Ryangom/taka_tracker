import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../l10n/app_localizations.dart';
import 'app_logo.dart';
import 'responsive_layout.dart';

/// Adaptive navigation shell:
/// - Phones (`< 760px`): Material 3 center-docked FAB + [BottomAppBar].
/// - Tablets & desktops (`>= 760px`): [NavigationRail] (extended on desktop)
///   with brand logo and Quick Add FAB.
///
/// Pops nothing when system back is pressed at a root destination; instead
/// warns the user once ("Press back again to exit") and exits on the second
/// press within the [exitConfirmWindow].
class ScaffoldWithNav extends StatefulWidget {
  const ScaffoldWithNav({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  /// How long the second back press must follow the first one.
  static const exitConfirmWindow = Duration(seconds: 2);

  @override
  State<ScaffoldWithNav> createState() => _ScaffoldWithNavState();
}

class _ScaffoldWithNavState extends State<ScaffoldWithNav> {
  DateTime? _lastBackAt;

  bool _confirmExit() {
    final now = DateTime.now();
    final last = _lastBackAt;
    _lastBackAt = now;
    if (last != null &&
        now.difference(last) <= ScaffoldWithNav.exitConfirmWindow) {
      return true;
    }
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n?.exitPrompt ?? 'Press back again to exit'),
          duration: ScaffoldWithNav.exitConfirmWindow,
        ),
      );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final homeLabel = l10n?.navHome ?? 'Home';
    final activityLabel = l10n?.navActivity ?? 'Activity';
    final planLabel = l10n?.navPlan ?? 'Plan';
    final moreLabel = l10n?.navMore ?? 'More';
    final quickAddLabel = l10n?.quickAddTitle ?? 'Quick Add';

    if (AppBreakpoints.useRail(context)) {
      final isDesktop = AppBreakpoints.isDesktop(context);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _confirmExit()) {
            SystemNavigator.pop();
          }
        },
        child: Scaffold(
          body: Row(
            children: [
              SafeArea(
                right: false,
                child: NavigationRail(
                  extended: isDesktop,
                  labelType: isDesktop
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  selectedIndex: widget.navigationShell.currentIndex,
                  onDestinationSelected: widget.navigationShell.goBranch,
                  leading: Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AppLogo(size: 36),
                        const SizedBox(height: 12),
                        if (isDesktop)
                          FloatingActionButton.extended(
                            onPressed: () async => showQuickAdd(context),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(quickAddLabel),
                          )
                        else
                          FloatingActionButton(
                            onPressed: () async => showQuickAdd(context),
                            tooltip: quickAddLabel,
                            elevation: 2,
                            child: const Icon(Icons.add_rounded, size: 26),
                          ),
                      ],
                    ),
                  ),
                  destinations: [
                    NavigationRailDestination(
                      icon: const Icon(Icons.home_outlined),
                      selectedIcon: const Icon(Icons.home_rounded),
                      label: Text(homeLabel),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.receipt_long_outlined),
                      selectedIcon: const Icon(Icons.receipt_long_rounded),
                      label: Text(activityLabel),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.savings_outlined),
                      selectedIcon: const Icon(Icons.savings_rounded),
                      label: Text(planLabel),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.grid_view_outlined),
                      selectedIcon: const Icon(Icons.grid_view_rounded),
                      label: Text(moreLabel),
                    ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1, thickness: 1),
              Expanded(child: widget.navigationShell),
            ],
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _confirmExit()) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: widget.navigationShell,
        floatingActionButton: FloatingActionButton(
          onPressed: () async => showQuickAdd(context),
          tooltip: quickAddLabel,
          elevation: 4,
          highlightElevation: 2,
          shape: const CircleBorder(),
          child: const Icon(Icons.add_rounded, size: 28),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: BottomAppBar(
          shape: const CircularNotchedRectangle(),
          notchMargin: 8,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                Expanded(
                  child: _NavItem(
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    label: homeLabel,
                    selected: widget.navigationShell.currentIndex == 0,
                    onTap: () => widget.navigationShell.goBranch(0),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.receipt_long_outlined,
                    activeIcon: Icons.receipt_long_rounded,
                    label: activityLabel,
                    selected: widget.navigationShell.currentIndex == 1,
                    onTap: () => widget.navigationShell.goBranch(1),
                  ),
                ),
                const SizedBox(width: 56), // notch space
                Expanded(
                  child: _NavItem(
                    icon: Icons.savings_outlined,
                    activeIcon: Icons.savings_rounded,
                    label: planLabel,
                    selected: widget.navigationShell.currentIndex == 2,
                    onTap: () => widget.navigationShell.goBranch(2),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.grid_view_outlined,
                    activeIcon: Icons.grid_view_rounded,
                    label: moreLabel,
                    selected: widget.navigationShell.currentIndex == 3,
                    onTap: () => widget.navigationShell.goBranch(3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(selected ? activeIcon : icon, color: color, size: 24),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
