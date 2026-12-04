import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment(
    'REMEMBER_ANNUAL_PHASE',
    defaultValue: 'save',
  );
  const requestedRun = String.fromEnvironment('REMEMBER_ANNUAL_RUN');
  final runId = requestedRun.isEmpty
      ? DateTime.now().microsecondsSinceEpoch.toString()
      : requestedRun;
  final store = RememberDatabase(databaseName: 'remember-annual-$runId.db');

  testWidgets('公历生日和纪念日跨进程保留类别、原始日期和倒计时', (tester) async {
    if (phase == 'save') {
      if (Platform.isAndroid) await _createOldDatabase(store.databaseName);
      await _openApp(tester, store, DateTime.utc(2026, 2, 28));
      await _addEntry(tester, type: '生日', title: '母亲生日');
      await _addEntry(tester, type: '纪念日', title: '相识纪念日');
      expect(find.textContaining('· 生日'), findsOneWidget);
      expect(find.textContaining('· 纪念日'), findsOneWidget);
      expect(
        find.ancestor(of: find.text('今天'), matching: find.byType(ListTile)),
        findsNWidgets(2),
      );
    } else {
      expect(phase, 'verify');
      expect(
        requestedRun,
        isNotEmpty,
        reason: 'Use the run ID from the save phase',
      );
      await _openApp(tester, store, DateTime.utc(2026, 3, 1));
      for (final (title, type) in [('母亲生日', '生日'), ('相识纪念日', '纪念日')]) {
        await tester.tap(find.widgetWithText(ListTile, title));
        await tester.pumpAndSettle();
        expect(find.text('$type · 公历'), findsNWidgets(2));
        expect(find.text('2026年2月28日星期六'), findsOneWidget);
        expect(find.text('2027年2月28日星期日'), findsOneWidget);
        expect(find.text('364  天', findRichText: true), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }
    }
    if (Platform.isAndroid) {
      final past = find.textContaining('已过去 ·');
      await tester.ensureVisible(past);
      await tester.tap(past);
      await tester.pumpAndSettle();
      final record = find.widgetWithText(ListTile, '升级前的一次性日期');
      await tester.ensureVisible(record);
      await tester.tap(record);
      await tester.pumpAndSettle();
      expect(find.text('2026年2月27日星期五'), findsNWidgets(2));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await store.close();
  });
}

Future<void> _openApp(
  WidgetTester tester,
  RememberDatabase store,
  DateTime now,
) async {
  await tester.pumpWidget(
    MainApp(dateEntries: store, items: store, timeZones: store, now: () => now),
  );
  await tester.pumpAndSettle();
}

Future<void> _addEntry(
  WidgetTester tester, {
  required String type,
  required String title,
}) async {
  await tester.tap(find.byTooltip('添加日期'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(type).last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField), title);
  await tester.tap(find.text('保存'));
  await tester.pumpAndSettle();
}

Future<void> _createOldDatabase(String name) async {
  final db = await openDatabase(
    name,
    version: 2,
    onCreate: (db, _) async {
      await db.execute('''
        CREATE TABLE date_entries (
          id INTEGER PRIMARY KEY,
          title TEXT NOT NULL,
          target_date INTEGER NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)
      ''');
      await db.insert('date_entries', {
        'title': '升级前的一次性日期',
        'target_date': DateTime.utc(2026, 2, 27).millisecondsSinceEpoch,
      });
    },
  );
  await db.close();
}
