import 'package:flutter/material.dart';

/// Shared responsive breakpoints for phone, tablet, and desktop layouts.
class AppBreakpoints {
  const AppBreakpoints._();

  static const double compact = 360;
  static const double tablet = 640;
  static const double rail = 760;
  static const double desktop = 1040;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compact;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  static bool useRail(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= rail;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktop;
}

/// Centers content cleanly on tablets/desktop while remaining full-width on
/// phones. Always uses [LayoutBuilder] constraints cleanly without breaking
/// scroll views.
class ResponsiveCenter extends StatelessWidget {
  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = 860,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

/// Adaptive multi-column grid powered by [LayoutBuilder] (never relies on raw
/// screen width so it works accurately beside a [NavigationRail] or inside
/// split-screen windows).
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.phoneColumns = 1,
    this.tabletColumns = 2,
    this.desktopColumns = 3,
    this.spacing = 8,
    this.runSpacing = 8,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final int phoneColumns;
  final int tabletColumns;
  final int desktopColumns;
  final double spacing;
  final double runSpacing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final cols = width >= AppBreakpoints.desktop
              ? desktopColumns
              : (width >= AppBreakpoints.tablet ? tabletColumns : phoneColumns);
          final safeCols = cols < 1 ? 1 : cols;
          if (safeCols == 1) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) SizedBox(height: runSpacing),
                  children[i],
                ],
              ],
            );
          }

          final rows = <Widget>[];
          for (var i = 0; i < children.length; i += safeCols) {
            final rowItems = <Widget>[];
            for (var c = 0; c < safeCols; c++) {
              final idx = i + c;
              if (c > 0) rowItems.add(SizedBox(width: spacing));
              rowItems.add(
                Expanded(
                  child: idx < children.length
                      ? children[idx]
                      : const SizedBox.shrink(),
                ),
              );
            }
            if (i > 0) rows.add(SizedBox(height: runSpacing));
            rows.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: rowItems,
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          );
        },
      ),
    );
  }
}
