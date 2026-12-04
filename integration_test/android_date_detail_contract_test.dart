import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/lunar_date.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');

  testWidgets('日期详情布局、闰月字段、三个快捷入口和返回偏移', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> screenshot(String name) async {
      if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
    }

    final db = RememberDatabase(
      databaseName:
          'remember-qa-date-detail-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    final now = DateTime.utc(2026);
    const title = '闰月纪念日夹具';
    final lunar = LunarDate(year: 2023, month: 2, day: 10, isLeapMonth: true);
    final entry = DateEntry.lunar(
      title: title,
      type: DateEntryType.anniversary,
      originalDate: lunar,
    );
    final id = await db.createDate(entry);
    final occurrence = entry.occurrenceFor(now);
    final days = occurrence.difference(now).inDays;
    for (var index = 0; index < 30; index++) {
      await db.add(
        DateEntry(
          title: '长列表纪念日 $index',
          type: DateEntryType.anniversary,
          targetDate: now.add(Duration(days: index + 1)),
        ),
      );
    }
    await db.add(
      DateEntry(title: '筛选外日期', targetDate: now.add(const Duration(days: 2))),
    );
    final reminderKey = (scope: ReminderScope.date, id: id);
    await db.writeReminder(reminderKey, const ReminderOptions(leadDays: 3));
    final reminders = Reminders(
      store: db,
      dates: db,
      readItems: db.readItems,
      timeZones: db,
      delivery: _Delivery(),
      deviceDayAt: (date) async => beijingDayAt(date),
      deviceInstantAt: (date, hour, minute) async =>
          beijingInstantAt(date, hour, minute),
      now: () => now,
    );
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: db,
        timeZones: db,
        now: () => now,
        reminders: reminders,
      ),
    );
    await tester.pumpAndSettle();
    final filter = find.widgetWithText(ChoiceChip, '纪念日');
    await _tap(tester, filter);
    final target = find.widgetWithText(ListTile, title);
    final upcoming = find.byType(CustomScrollView);
    final scroller = find
        .descendant(
          of: upcoming,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    await tester.scrollUntilVisible(target, 260, scrollable: scroller);
    await Scrollable.ensureVisible(tester.element(target), alignment: .42);
    await tester.pumpAndSettle();
    double offset() => tester.state<ScrollableState>(scroller).position.pixels;
    final before = offset();
    expect(before, greaterThan(100));
    expect(target.hitTestable(), findsOneWidget);
    final ordinary = tester.widget<ListTile>(target);
    expect(
      (ordinary.leading! as Container).child,
      isA<Icon>().having(
        (icon) => icon.icon,
        'type icon',
        Icons.favorite_border,
      ),
    );
    expect((ordinary.title! as Text).data, title);
    expect((ordinary.subtitle! as Text).data, '${lunar.label} · 纪念日 · 已设提醒');
    expect(_under(target, find.text('$days 天')), findsOneWidget);
    expect(_under(target, find.byIcon(Icons.chevron_right)), findsOneWidget);
    await screenshot('D01-12-android-date-row-reminder');

    await _tap(tester, target.hitTestable());
    expect(find.text('日期详情'), findsOneWidget);
    final hero = find.byWidgetPredicate(
      (widget) =>
          widget is Material &&
          widget.shape is RoundedRectangleBorder &&
          (widget.shape! as RoundedRectangleBorder).borderRadius ==
              BorderRadius.circular(25),
    );
    final locale = MaterialLocalizations.of(tester.element(hero));
    final count = find.byWidgetPredicate(
      (widget) => widget is Text && widget.semanticsLabel == '还有 $days 天',
    );
    final visibleCount = tester.widget<Text>(count).textSpan! as TextSpan;
    expect((visibleCount.children!.first as TextSpan).style?.fontSize, 96);
    final center = tester.getCenter(hero).dx;
    for (final content in [
      find.text(title),
      find.text('还有'),
      count,
      find.text(locale.formatFullDate(occurrence)),
      find.text('农历原始日期 · ${lunar.label}'),
    ]) {
      expect(_under(hero, content), findsOneWidget);
      expect(tester.getCenter(_under(hero, content)).dx, closeTo(center, .5));
    }
    expect(_under(hero, find.text('纪念日 · 农历')), findsOneWidget);
    final labels = ['置顶', '提醒', '分享 / 存图'];
    final tiles = labels
        .map(
          (label) => find
              .ancestor(of: find.text(label), matching: find.byType(InkWell))
              .first,
        )
        .toList();
    expect(
      tester.getSize(tiles[0]).width,
      closeTo(tester.getSize(tiles[1]).width, .5),
    );
    expect(
      tester.getSize(tiles[1]).width,
      closeTo(tester.getSize(tiles[2]).width, .5),
    );
    await screenshot('D06-01-android-lunar-detail-hero');

    final originalRow = find.widgetWithText(ListTile, '原始日期');
    await tester.ensureVisible(originalRow);
    await tester.pumpAndSettle();
    expect(
      (tester.widget<ListTile>(originalRow).subtitle! as Text).data,
      lunar.label,
    );
    for (final row in [originalRow, find.widgetWithText(ListTile, '条目类型')]) {
      final tile = tester.widget<ListTile>(row);
      expect(tile.onTap, isNull);
      expect(tile.trailing, isNull);
    }
    final reminderRow = find.widgetWithText(ListTile, '设置提醒');
    final formatted = const TimeOfDay(
      hour: 9,
      minute: 0,
    ).format(tester.element(reminderRow));
    expect(
      (tester.widget<ListTile>(reminderRow).subtitle! as Text).data,
      '提前 3 天 · $formatted',
    );
    final delete = find.text('删除日期');
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    expect(find.text('管理'), findsOneWidget);
    expect(
      tester.widget<Text>(delete).style?.color,
      Theme.of(tester.element(delete)).colorScheme.error,
    );
    await screenshot('D06-04-android-date-info-management');

    await _tap(tester, find.text('提醒'));
    final sheet = find.byType(BottomSheet);
    expect(_under(sheet, find.text('设置提醒')), findsOneWidget);
    await _tap(tester, _under(sheet, find.text('取消')));
    expect((await db.readReminders()).single.options.leadDays, 3);
    await _tap(tester, find.text('分享 / 存图'));
    expect(find.text('分享卡片'), findsOneWidget);
    await _tap(tester, find.byType(BackButton));
    expect(find.text('日期详情'), findsOneWidget);
    await _tap(tester, find.byType(BackButton));
    expect(offset(), closeTo(before, 1));
    expect(target.hitTestable(), findsOneWidget);
    debugPrint(
      'QA_D06_RETURN filtered list offset $before → ${offset()} dp after detail/share return',
    );
    final listPosition = tester.state<ScrollableState>(scroller).position;
    listPosition.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(filter).selected, isTrue);
    expect(find.widgetWithText(ListTile, '筛选外日期'), findsNothing);
    listPosition.jumpTo(before);
    await tester.pumpAndSettle();

    await _tap(tester, target.hitTestable());
    await _tap(tester, find.text('置顶'));
    expect(await _until(tester, find.text('取消置顶')), isTrue);
    expect((await db.readDatePins()).ids, [id]);
    expect(_under(hero, find.text('纪念日 · 农历 · 已置顶')), findsOneWidget);
    await _tap(tester, find.byType(BackButton));
    tester.state<ScrollableState>(scroller).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('置顶'), findsOneWidget);
    expect(target, findsOneWidget);
    await _tap(tester, target);
    await _tap(tester, find.text('取消置顶'));
    expect(await _until(tester, find.text('置顶')), isTrue);
    expect((await db.readDatePins()).ids, isEmpty);
    await _tap(tester, find.byType(BackButton));
    expect(find.text('置顶'), findsNothing);
    expect(
      (await db.read()).singleWhere((date) => date.id == id).lunarDate?.label,
      lunar.label,
    );
    debugPrint(
      'QA_D06_CENTER $center dp, three equal actions, lunar leap info, reminder and share opened, pin and unpin reached SQLite',
    );
  });
}

Finder _under(Finder parent, Finder child) =>
    find.descendant(of: parent, matching: child);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(finder);
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<bool> _until(WidgetTester tester, Finder finder) async {
  for (var frame = 0; frame < 40 && finder.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  return finder.evaluate().isNotEmpty;
}

class _Delivery implements ReminderDelivery {
  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> replacePending(List<PlannedReminder> reminders) async {}
}
