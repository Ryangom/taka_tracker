import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/more/backup_export_screen.dart';
import 'package:taka_tracker/presentation/screens/more/more_screen.dart';

Widget _wrapScreen(AppDatabase db, Widget screen) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentUserProvider.overrideWithValue(null),
    ],
    child: MaterialApp(home: screen),
  );
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
}

void main() {
  group('BackupExportScreen', () {
    testWidgets(
      'renders Excel Backup, Restore/Merge, and Monthly PDF sections without overflow',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        final tempDir = Directory.systemTemp.createTempSync('taka_backup_ui_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        await tester.pumpWidget(
          _wrapScreen(
            db,
            BackupExportScreen(
              backupsDirectoryResolver: () async => tempDir,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Backup & Export'), findsOneWidget);
        expect(find.text('Excel Workbook Backup (.xlsx)'), findsOneWidget);
        expect(find.text('Export & Share .xlsx'), findsOneWidget);
        expect(find.text('Save Local Backup'), findsOneWidget);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Restore / Merge from .xlsx Backup'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Restore / Merge from .xlsx Backup'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Share PDF'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Monthly Financial Statement (PDF)'), findsOneWidget);
        expect(find.text('Preview / Print PDF'), findsOneWidget);
        expect(find.text('Share PDF'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Save Local Backup creates .xlsx file and Preview & Import merges cleanly',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        final tempDir =
            Directory.systemTemp.createTempSync('taka_backup_roundtrip_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        await tester.pumpWidget(
          _wrapScreen(
            db,
            BackupExportScreen(
              backupsDirectoryResolver: () async => tempDir,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save Local Backup'));
        await _pumpUntilFound(
          tester,
          find.textContaining('Saved local backup:'),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Saved local backup:'), findsOneWidget);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Preview & Import'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();

        expect(find.text('Preview & Import'), findsOneWidget);
        await tester.tap(find.text('Preview & Import'));
        await _pumpUntilFound(tester, find.text('Preview & Merge Backup'));
        await tester.pumpAndSettle();

        expect(find.text('Preview & Merge Backup'), findsOneWidget);
        expect(find.text('Merge into App'), findsOneWidget);

        await tester.tap(find.text('Merge into App'));
        await _pumpUntilFound(tester, find.textContaining('conflicts resolved'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('conflicts resolved'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('MoreScreen Backup & Export tile', () {
    testWidgets(
      'Sync & Data section includes Backup & Export and navigates to /backup',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        final tempDir = Directory.systemTemp.createTempSync('taka_more_nav_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final router = GoRouter(
          initialLocation: '/more',
          routes: [
            GoRoute(
              path: '/more',
              builder: (context, state) => const MoreScreen(),
            ),
            GoRoute(
              path: '/backup',
              builder: (context, state) => BackupExportScreen(
                backupsDirectoryResolver: () async => tempDir,
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              currentUserProvider.overrideWithValue(null),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Sync & Data'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Sync & Data'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Backup & Export'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();

        expect(find.text('Backup & Export'), findsOneWidget);
        expect(
          find.text('Excel (.xlsx) backup & Monthly PDF'),
          findsOneWidget,
        );

        await tester.tap(find.text('Backup & Export'));
        await tester.pumpAndSettle();

        expect(find.text('Excel Workbook Backup (.xlsx)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
