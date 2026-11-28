import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Opens a keyboard-safe Material 3 modal bottom sheet that always rises
/// synchronously above the on-screen keyboard (`viewInsets.bottom`) and keeps
/// the focused input visible.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _KeyboardAwareSheet(child: builder(ctx)),
  );
}

class _KeyboardAwareSheet extends StatefulWidget {
  const _KeyboardAwareSheet({required this.child});

  final Widget child;

  @override
  State<_KeyboardAwareSheet> createState() => _KeyboardAwareSheetState();
}

class _KeyboardAwareSheetState extends State<_KeyboardAwareSheet>
    with WidgetsBindingObserver {
  double _lastInset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    // Rebuild immediately when OS IME metrics change even if an ancestor
    // Scaffold consumed MediaQuery.viewInsets.
    setState(() {});
  }

  void _ensureFocusedVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focusContext = FocusManager.instance.primaryFocus?.context;
      if (focusContext == null || !focusContext.mounted) return;
      final scrollable = Scrollable.maybeOf(focusContext);
      if (scrollable == null) return;
      unawaited(
        Scrollable.ensureVisible(
          focusContext,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final mqInset = MediaQuery.viewInsetsOf(context).bottom;
    final view = View.of(context);
    final rawInset = view.devicePixelRatio > 0
        ? view.viewInsets.bottom / view.devicePixelRatio
        : 0.0;
    final bottomInset = math.max(mqInset, rawInset);

    if (bottomInset > _lastInset) {
      _ensureFocusedVisible();
    }
    _lastInset = bottomInset;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: widget.child,
      ),
    );
  }
}
