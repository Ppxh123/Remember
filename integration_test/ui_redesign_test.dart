import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/local_preferences.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/dates/date_detail.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/date_page.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('多置顶排序与外观跨数据库重开保存', (tester) async {
    final db = RememberDatabase(
      databaseName: 'ui-pins-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    await db.add(
      DateEntry(title: '远日期', targetDate: DateTime.utc(2026, 12, 12)),
    );
    await db.add(
      DateEntry(title: '近日期', targetDate: DateTime.utc(2026, 12, 2)),
    );

    Future<void> open() async {
      await tester.pumpWidget(
        MainApp(
          dateEntries: db,
          items: db,
          timeZones: db,
          preferences: db,
          now: () => DateTime.utc(2026, 11, 30),
        ),
      );
      await tester.pumpAndSettle();
      await _waitFor(tester, find.byType(DateCountdownCard));
    }

    Finder row(String title) => find.widgetWithText(ListTile, title);
    final dateScroll = find
        .descendant(
          of: find.byType(DatePage),
          matching: find.byType(Scrollable),
        )
        .first;
    await open();
    for (final title in ['远日期', '近日期']) {
      await tester.scrollUntilVisible(row(title), 130, scrollable: dateScroll);
      await tester.tap(row(title));
      await tester.pumpAndSettle();
      final detail = find.byType(DateDetail);
      expect(tester.widget<DateDetail>(detail).entry.title, title);
      final pinAction = find.widgetWithText(ListTile, '置顶日期');
      await tester.ensureVisible(pinAction);
      await tester.pumpAndSettle();
      expect(pinAction.hitTestable(), findsOneWidget, reason: title);
      await tester.tap(pinAction);
      await tester.pumpAndSettle();
      await _waitFor(tester, find.text('取消置顶'), reason: '置顶 $title');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await _waitFor(tester, find.byType(DatePage));
      await _waitFor(tester, find.byType(DateCountdownCard));
    }
    final hero = find.byType(DateCountdownCard);
    expect(tester.widget<DateCountdownCard>(hero).entry.title, '近日期');

    final pins = await db.readDatePins();
    final entries = await db.read();
    final far = entries.singleWhere((entry) => entry.title == '远日期');
    final near = entries.singleWhere((entry) => entry.title == '近日期');
    expect(pins.ids, unorderedEquals([far.id, near.id]));
    expect(pins.manual, isFalse);
    final reorder = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    reorder.onReorderItem!(1, 0);
    await tester.pumpAndSettle();
    await _waitFor(
      tester,
      find.byWidgetPredicate(
        (widget) => widget is DateCountdownCard && widget.entry.title == '远日期',
      ),
    );
    expect((await db.readDatePins()).ids, [far.id, near.id]);
    expect((await db.readDatePins()).manual, isTrue);

    await tester.tap(find.widgetWithText(NavigationDestination, '设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '应用外观'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '深色'));
    await tester.pumpAndSettle();
    expect(await db.readPreference(appearancePreference), 'dark');
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(NavigationBar))).brightness,
      Brightness.dark,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
    await open();
    expect(tester.widget<DateCountdownCard>(hero).entry.title, '远日期');
    expect(
      Theme.of(tester.element(find.byType(NavigationBar))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('Android 分享编辑页将 PNG 写入系统相册', (tester) async {
    final db = RememberDatabase(
      databaseName: 'ui-share-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    await db.add(
      DateEntry(title: '旅行倒计时', targetDate: DateTime.utc(2026, 12, 12)),
    );
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: db,
        timeZones: db,
        now: () => DateTime.utc(2026, 11, 30),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DateCountdownCard));
    await tester.pumpAndSettle();
    final share = find.text('分享或保存图片');
    await tester.ensureVisible(share);
    await tester.tap(share);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('9:16'));
    await tester.tap(find.text('9:16'));
    await tester.pumpAndSettle();
    final save = find.text('保存图片');
    await tester.ensureVisible(save);
    await tester.tap(save);
    for (var attempt = 0; attempt < 50; attempt++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('图片已保存到系统相册').evaluate().isNotEmpty) break;
    }
    expect(find.text('图片已保存到系统相册'), findsOneWidget);
  }, skip: !Platform.isAndroid);
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  String? reason,
}) async {
  for (var attempt = 0; attempt < 60; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 80));
  }
  expect(finder, findsWidgets, reason: reason);
}
