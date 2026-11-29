import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:taka_tracker/presentation/widgets/scaffold_with_nav.dart';

class _BranchStub extends StatelessWidget {
  const _BranchStub(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Center(child: Text(label));
}

Widget _wrap({DateTime Function()? nowProvider}) {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => ScaffoldWithNav(
          navigationShell: navigationShell,
          nowProvider: nowProvider,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const _BranchStub('Home Branch'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) =>
                    const _BranchStub('Activity Branch'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/plan',
                builder: (context, state) => const _BranchStub('Plan Branch'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                builder: (context, state) => const _BranchStub('More Branch'),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  return MaterialApp.router(routerConfig: router);
}

Future<void> _invokeBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
}

void main() {
  testWidgets('back on a non-root tab navigates to Home', (tester) async {
    var exited = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') {
        exited = true;
        return null;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();

    // Navigate to the Services tab.
    await tester.tap(find.text('Services').first);
    await tester.pumpAndSettle();
    expect(find.text('More Branch'), findsOneWidget);

    // Simulate system back: should return to Home, not exit.
    await _invokeBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('Home Branch'), findsOneWidget);
    expect(exited, isFalse);
  });

  testWidgets('double back on Home prompts and exits via SystemNavigator',
      (tester) async {
    var exited = false;
    var fakeNow = DateTime(2026, 11, 29, 12, 0, 0);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') {
        exited = true;
        return null;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(_wrap(nowProvider: () => fakeNow));
    await tester.pumpAndSettle();

    // First back press: shows the exit prompt, does not exit.
    await _invokeBack(tester);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(exited, isFalse);

    // Second press within the confirm window: exits.
    fakeNow = fakeNow.add(const Duration(seconds: 1));
    await _invokeBack(tester);
    expect(exited, isTrue);
  });

  testWidgets('back after the confirm window re-prompts instead of exiting',
      (tester) async {
    var exited = false;
    var fakeNow = DateTime(2026, 11, 29, 12, 0, 0);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') {
        exited = true;
        return null;
      }
      return null;
    });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(_wrap(nowProvider: () => fakeNow));
    await tester.pumpAndSettle();

    await _invokeBack(tester);
    await tester.pumpAndSettle();
    expect(find.text('Press back again to exit'), findsOneWidget);

    // Advance fake clock past the 2s confirm window and let snackbar dismiss.
    fakeNow = fakeNow.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Press back again to exit'), findsNothing);

    // Back again: re-prompts, still not exited.
    await _invokeBack(tester);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(exited, isFalse);
  });
}
