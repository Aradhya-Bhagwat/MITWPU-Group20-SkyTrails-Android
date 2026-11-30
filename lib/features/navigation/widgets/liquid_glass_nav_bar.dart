import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/profile_location_header.dart';

/// Carries shell chrome layout hints to the 3 root tab screens so they adapt
/// seamlessly between iPadOS-style top floating liquid glass navigation on
/// tablets and iPhone-style floating bottom liquid glass navigation on phones.
class RootShellScope extends InheritedWidget {
  final bool isTabletTopNav;
  final double bottomPadding;

  const RootShellScope({
    super.key,
    required this.isTabletTopNav,
    required this.bottomPadding,
    required super.child,
  });

  static RootShellScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RootShellScope>();

  @override
  bool updateShouldNotify(covariant RootShellScope oldWidget) =>
      oldWidget.isTabletTopNav != isTabletTopNav ||
      oldWidget.bottomPadding != bottomPadding;
}

class NavTabItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const NavTabItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

const List<NavTabItem> skyTrailsNavTabs = [
  NavTabItem(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
  ),
  NavTabItem(
    label: 'Watchlist',
    icon: Icons.format_list_numbered_rounded,
    selectedIcon: Icons.format_list_numbered_rounded,
  ),
  NavTabItem(
    label: 'Identification',
    icon: Icons.manage_search_rounded,
    selectedIcon: Icons.manage_search_rounded,
  ),
];

/// Frosted Liquid Glass capsule shell matching iOS 26 / iPadOS 26 glass material.
class _LiquidGlassSurface extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  const _LiquidGlassSurface({
    required this.child,
    required this.borderRadius,
    required this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = isDark
        ? const Color(0xFF1E1E22).withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.74);
    final highlightTop = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.90);
    final border = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.92);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.11),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [highlightTop, tint],
              ),
              border: Border.all(color: border, width: 1.0),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// iPadOS-style centered floating top liquid glass pill bar for Android tablets.
class LiquidGlassTabletTopBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const LiquidGlassTabletTopBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedBg = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : const Color(0xFFDCE7F4).withValues(alpha: 0.78);
    final unselectedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85);

    return _LiquidGlassSurface(
      borderRadius: 28,
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < skyTrailsNavTabs.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selectedIndex == i ? selectedBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Text(
                  skyTrailsNavTabs[i].label,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight:
                        selectedIndex == i ? FontWeight.w600 : FontWeight.w500,
                    color: selectedIndex == i
                        ? AppTheme.systemBlue
                        : unselectedColor,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// iPhone iOS 26-style floating bottom liquid glass tab bar for Android phones.
class LiquidGlassPhoneBottomBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const LiquidGlassPhoneBottomBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedBg = isDark
        ? Colors.white.withValues(alpha: 0.15)
        : const Color(0xFFDCE7F4).withValues(alpha: 0.78);
    final unselectedColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75);

    return _LiquidGlassSurface(
      borderRadius: 34,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Row(
        children: [
          for (var i = 0; i < skyTrailsNavTabs.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: selectedIndex == i ? selectedBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        selectedIndex == i
                            ? skyTrailsNavTabs[i].selectedIcon
                            : skyTrailsNavTabs[i].icon,
                        size: 22,
                        color: selectedIndex == i
                            ? AppTheme.systemBlue
                            : unselectedColor,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        skyTrailsNavTabs[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selectedIndex == i
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: selectedIndex == i
                              ? AppTheme.systemBlue
                              : unselectedColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared root-tab sliver header: scrolls large title below the top floating
/// Liquid Glass navigation bar on tablets, or keeps a pinned `SliverAppBar`
/// with `ProfileLocationHeader` on phones and standalone screens.
class RootScreenHeaderSliver extends StatelessWidget {
  final String title;
  final VoidCallback onProfileTap;

  const RootScreenHeaderSliver({
    super.key,
    required this.title,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final isTabletTopNav =
        RootShellScope.of(context)?.isTabletTopNav ?? false;

    if (isTabletTopNav) {
      return SliverToBoxAdapter(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 60, 16, 4),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.4,
              ),
            ),
          ),
        ),
      );
    }

    return SliverAppBar(
      floating: false,
      pinned: true,
      expandedHeight: 96,
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsetsDirectional.only(start: 16, bottom: 14),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12, top: 6),
          child: ProfileLocationHeader(onProfileTap: onProfileTap),
        ),
      ],
    );
  }
}
