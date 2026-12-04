import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const restartDatabase = String.fromEnvironment(
    'REMEMBER_DATE_HOME_RESTART_DB',
  );
  if (restartDatabase.isNotEmpty) {
    testWidgets('Android 冷进程取消置顶回读与默认剩余时间顺序', (tester) async {
      expect(
        restartDatabase,
        matches(RegExp(r'^remember-qa-date-home-\d+\.db$')),
      );
      final stored = RememberDatabase(databaseName: restartDatabase);
      addTearDown(stored.close);
      expect(await stored.read(), hasLength(4));
      final pins = await stored.readDatePins();
      expect(pins.ids, isEmpty);
      expect(pins.manual, isFalse);
      final today = DateTime.utc(2026, 11, 30);
      await tester.pumpWidget(
        MainApp(
          dateEntries: stored,
          items: stored,
          timeZones: stored,
          now: () => today,
        ),
      );
      await tester.pumpAndSettle();
      await _wait(tester, find.text('最近的日期'));
      expect(find.text('置顶'), findsNothing);
      expect(find.widgetWithText(ListTile, '手动置顶的夹具'), findsOneWidget);

      final automatic = RememberDatabase(
        databaseName:
            'remember-qa-auto-pins-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(automatic.close);
      final late = await automatic.createDate(
        DateEntry(title: '日期较远', targetDate: DateTime.utc(2026, 12, 10)),
      );
      final early = await automatic.createDate(
        DateEntry(title: '日期较近', targetDate: DateTime.utc(2026, 12, 2)),
      );
      await automatic.writeDatePins((ids: [late, early], manual: false));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MainApp(
          dateEntries: automatic,
          items: automatic,
          timeZones: automatic,
          now: () => today,
        ),
      );
      await tester.pumpAndSettle();
      final nearRow = find.widgetWithText(ListTile, '日期较近');
      final farRow = find.widgetWithText(ListTile, '日期较远');
      await _wait(tester, nearRow);
      expect(
        tester.getTopLeft(nearRow).dy,
        lessThan(tester.getTopLeft(farRow).dy),
      );
      expect(find.text('日期较近  还有', findRichText: true), findsOneWidget);
      expect((await automatic.readDatePins()).ids, [late, early]);
      debugPrint(
        'QA_D01_RESTART pid=$pid database=$restartDatabase; unpin persisted; default near→far without rewriting pins',
      );
    });
    return;
  }
  testWidgets('Android 日期首页重点卡、跨日以及搜索重开', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> shot(String name) async {
      if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
    }

    final db = RememberDatabase(
      databaseName:
          'remember-qa-date-home-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    final clockEvents = StreamController<void>();
    addTearDown(clockEvents.close);
    await db.writeTimeZone(AppTimeZone.beijing);
    var now = DateTime.utc(2026, 11, 30, 15, 59);
    final oldDate = DateTime.utc(2026, 11, 29);
    final currentDate = DateTime.utc(2026, 11, 30);
    final nextDate = DateTime.utc(2026, 12, 1);
    final lastDate = DateTime.utc(2026, 12, 2);
    final oldId = await db.createDate(
      DateEntry(title: '已经过去的夹具', targetDate: oldDate),
    );
    await db.createDate(DateEntry(title: '今天的夹具', targetDate: currentDate));
    await db.createDate(DateEntry(title: '明天的夹具', targetDate: nextDate));
    final lastId = await db.createDate(
      DateEntry(title: '手动置顶的夹具', targetDate: lastDate),
    );
    await db.writeDatePins((ids: [lastId, oldId], manual: true));
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: db,
        timeZones: db,
        now: () => now,
        deviceTimeChanges: clockEvents.stream,
        initialPreferences: const UiPreferences(appearance: ThemeMode.light),
      ),
    );
    await tester.pumpAndSettle();

    final hero = find.byWidgetPredicate(
      (widget) =>
          widget is Material &&
          widget.shape is RoundedRectangleBorder &&
          (widget.shape! as RoundedRectangleBorder).borderRadius ==
              BorderRadius.circular(25),
    );
    Finder inHero(Finder matching) =>
        find.descendant(of: hero, matching: matching);
    final locale = MaterialLocalizations.of(tester.element(hero));
    Finder caption(DateTime date) =>
        find.text('${locale.formatMediumDate(date)} · 北京时间');
    Finder title(String name) =>
        inHero(find.textContaining(name, findRichText: true));
    Finder count(String semantics) => inHero(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.semanticsLabel == semantics,
      ),
    );
    void expectCount(String semantic, String visible) {
      expect(count(semantic), findsOneWidget);
      expect(
        tester.widget<Text>(count(semantic)).textSpan!.toPlainText(),
        visible,
      );
    }

    expect(caption(currentDate), findsOneWidget);
    expect(find.byTooltip('搜索日期').hitTestable(), findsOneWidget);
    expect(find.byTooltip('添加日期').hitTestable(), findsOneWidget);
    expect(title('手动置顶的夹具'), findsOneWidget);
    expectCount('还有 2 天', '2  天');
    final badge = inHero(find.text('置顶 · 重点日期'));
    final pin = inHero(find.byIcon(Icons.push_pin_outlined));
    final right = inHero(find.byIcon(Icons.chevron_right));
    final footer = inHero(find.text(locale.formatFullDate(lastDate)));
    final center = tester.getCenter(hero).dx;
    expect(tester.getCenter(badge).dx, lessThan(center));
    expect(tester.getCenter(pin).dx, greaterThan(center));
    expect(
      tester.getCenter(right).dx,
      greaterThan(tester.getBottomRight(footer).dx),
    );
    for (final value in [title('手动置顶的夹具'), footer, count('还有 2 天')]) {
      expect(tester.getCenter(value).dx, closeTo(center, .5));
    }
    expect(tester.widget<Material>(hero).color, Colors.white);
    await shot('D01-02-android-date-home-pinned-geometry');

    Future<void> unpin(String nextTitle) async {
      await _tap(tester, hero);
      expect(find.text('日期详情'), findsOneWidget);
      await _tap(tester, find.text('取消置顶'));
      await _wait(tester, find.text('置顶'));
      await _tap(tester, find.byType(BackButton));
      await _wait(tester, title(nextTitle));
      await tester.pumpAndSettle();
      expect(title(nextTitle), findsOneWidget);
    }

    await unpin('已经过去的夹具');
    expectCount('已过 1 天', '1  天');
    await shot('D01-04-android-date-home-pinned-past');
    await unpin('今天的夹具');
    expect(inHero(find.text('最近的日期')), findsOneWidget);
    expectCount('今天', '今天');

    await _tap(tester, find.byTooltip('搜索日期'));
    final field = find.byType(TextField);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await tester.enterText(field, '无匹配夹具');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的日期'), findsOneWidget);
    expect(title('今天的夹具'), findsOneWidget);
    await _tap(tester, find.byTooltip('清空搜索'));
    expect(tester.widget<TextField>(field).controller?.text, isEmpty);
    expect(find.text('没有符合条件的日期'), findsNothing);
    await tester.enterText(field, '无匹配夹具');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的日期'), findsOneWidget);
    await _tap(tester, find.byTooltip('关闭搜索'));
    expect(field, findsNothing);
    await _tap(tester, find.byTooltip('搜索日期'));
    expect(tester.widget<TextField>(field).controller?.text, isEmpty);
    expect(find.text('没有符合条件的日期'), findsNothing);
    await _tap(tester, find.byTooltip('关闭搜索'));

    now = DateTime.utc(2026, 11, 30, 16, 1);
    clockEvents.add(null);
    await _wait(tester, caption(nextDate));
    await tester.pumpAndSettle();
    expect(title('明天的夹具'), findsOneWidget);
    expectCount('今天', '今天');
    expect(caption(currentDate), findsNothing);
    await shot('D01-01-android-date-home-cross-midnight');

    now = DateTime.utc(2026, 12, 3);
    clockEvents.add(null);
    await _wait(tester, caption(DateTime.utc(2026, 12, 3)));
    await tester.pumpAndSettle();
    expect(hero, findsNothing);
    expect(find.text('已过去 · 4'), findsOneWidget);
    expect(await db.read(), hasLength(4));
    expect((await db.readDatePins()).ids, isEmpty);
    debugPrint(
      'QA_D01 manual first, expired pinned, next today and all past; center=$center; header crossed Beijing midnight; search cleared on reopen',
    );
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _wait(WidgetTester tester, Finder finder) async {
  for (var frame = 0; frame < 40 && finder.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  expect(finder, findsOneWidget);
}
