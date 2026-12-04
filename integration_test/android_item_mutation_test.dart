import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/reminders/notification_delivery.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const record = bool.fromEnvironment('REMEMBER_ITEM_MUTATION_RECORD');
  const reduced = bool.fromEnvironment('REMEMBER_ITEM_MUTATION_REDUCED');
  binding.framePolicy = record
      ? LiveTestWidgetsFlutterBindingFramePolicy.fullyLive
      : LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');

  if (const bool.fromEnvironment('REMEMBER_ITEM_MUTATION_SCROLL_ONLY')) {
    testWidgets('物品长列表删除局部记录后保留滚动位置', (tester) async {
      final db = RememberDatabase(
        databaseName:
            'remember-qa-item-scroll-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      for (var index = 32; index > 0; index--) {
        await db.addItem(ItemDraft(name: '夹具 $index'));
      }
      await tester.pumpWidget(
        MainApp(
          dateEntries: db,
          items: db,
          timeZones: db,
          initialPreferences: const UiPreferences(itemGrid: false),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, '物品'));
      await tester.pumpAndSettle();
      final scrollable = find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first;
      final target = find.text('夹具 12');
      await tester.scrollUntilVisible(target, 250, scrollable: scrollable);
      await Scrollable.ensureVisible(tester.element(target), alignment: .35);
      await tester.pumpAndSettle();
      double offset() =>
          tester.state<ScrollableState>(scrollable).position.pixels;
      final before = offset();
      expect(before, greaterThan(100));
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('物品详情'), findsOneWidget);
      final delete = find.text('删除物品');
      await tester.ensureVisible(delete);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('删除'),
        ),
      );
      for (
        var frame = 0;
        frame < 40 &&
            (target.evaluate().isNotEmpty ||
                (await db.readItems()).length != 31);
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 75));
      }
      await tester.pumpAndSettle();
      expect(target, findsNothing);
      expect(
        (await db.readItems()).map((item) => item.name),
        isNot(contains('夹具 12')),
      );
      expect(find.text('夹具 13').hitTestable(), findsOneWidget);
      expect(offset(), closeTo(before, 1));
      debugPrint(
        'QA_ITEM_SCROLL kept viewport offset ${before.toStringAsFixed(2)} → ${offset().toStringAsFixed(2)} dp, following item visible',
      );
    });
    return;
  }

  testWidgets('物品删除与新增过渡，确认后清理照片和提醒', (tester) async {
    final speed = timeDilation;
    timeDilation = record || reduced ? 1 : 4;
    try {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      Future<void> shot(String name) async {
        if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
      }

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      final db = RememberDatabase(
        databaseName:
            'remember-qa-item-mutation-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final now = record ? DateTime.now() : DateTime.utc(2026, 11, 30);
      final expiry = beijingDayAt(now).date.add(const Duration(days: 5));
      final photo = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jmsgAAAAASUVORK5CYII=',
      );
      await db.addItem(
        ItemDraft(
          name: '待删除的相机',
          photos: [photo],
          expiry: ItemExpiry.direct(expiry),
        ),
      );
      final item = (await db.readItems()).single;
      final reminderKey = (scope: ReminderScope.item, id: item.id);
      const namespace = 'remember-qa-item-mutation:';
      final probe = _Delivery();
      final native = record
          ? NotificationDelivery(history: db, namespace: namespace)
          : null;
      final plugin = FlutterLocalNotificationsPlugin();
      if (native != null) {
        addTearDown(() => native.replacePending([]));
        expect(await native.requestPermission(), isTrue);
        expect(
          (await plugin.pendingNotificationRequests()).where(
            (job) => job.id ~/ 8 == item.id,
          ),
          isEmpty,
        );
      }
      Future<int> scheduledCount() async => native == null
          ? probe.pending.length
          : (await plugin.pendingNotificationRequests())
                .where((job) => job.payload?.startsWith(namespace) ?? false)
                .length;
      final reminders = Reminders(
        store: db,
        dates: db,
        readItems: db.readItems,
        timeZones: db,
        delivery: native ?? probe,
        deviceDayAt: (instant) async => beijingDayAt(instant),
        deviceInstantAt: (date, hour, minute) async =>
            beijingInstantAt(date, hour, minute),
        now: () => now,
      );
      expect(
        await reminders.save(reminderKey, const ReminderOptions()),
        ReminderSaveResult.saved,
      );
      expect(await scheduledCount(), 1);
      await tester.pumpWidget(
        MainApp(
          dateEntries: db,
          items: db,
          timeZones: db,
          reminders: reminders,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(NavigationDestination, '物品'));
      if (reduced) {
        expect(
          MediaQuery.disableAnimationsOf(tester.element(find.text(item.name))),
          isTrue,
        );
      }
      if (record) {
        debugPrint('QA_ITEM_MUTATION_RECORD_READY speed=$timeDilation');
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      await tap(find.text(item.name));
      final delete = find.text('删除物品');
      Finder inSheet(String label) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(label),
      );
      await tester.ensureVisible(delete);
      await tap(delete);
      await tap(inSheet('取消'));
      expect(find.text('物品详情'), findsOneWidget);
      expect((await db.readItems()).single.id, item.id);
      expect((await db.readItemPhotos(item.id)).single, photo);
      expect((await db.readReminders()).single.key, reminderKey);
      expect(await scheduledCount(), 1);

      await tap(delete);
      await tester.tap(inSheet('删除'));
      final empty = find.text('还没有物品记录');
      final deleting = record || reduced
          ? null
          : await _sampleFade(tester, empty);
      await shot('M09-item-delete-process');
      if (record || reduced) await _waitVisible(tester, empty);
      if (reduced) expect(_resultSwitcher, findsNothing);
      await tester.pumpAndSettle();
      expect(empty, findsOneWidget);
      expect(find.text(item.name), findsNothing);
      expect(await db.readItems(), isEmpty);
      expect(await db.readItemPhotos(item.id), isEmpty);
      expect(await db.readReminders(), isEmpty);
      expect(await scheduledCount(), 0);
      await shot('M09-item-delete-end');

      await tap(find.byTooltip('添加物品'));
      await tester.enterText(find.byType(TextFormField), '新建的水杯');
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存物品'));
      final inserted = find.text('新建的水杯');
      final inserting = record || reduced
          ? null
          : await _sampleFade(tester, inserted);
      await shot('M09-item-insert-process');
      if (record || reduced) await _waitVisible(tester, inserted);
      if (reduced) expect(_resultSwitcher, findsNothing);
      await tester.pumpAndSettle();
      expect(inserted, findsOneWidget);
      expect(empty, findsNothing);
      expect((await db.readItems()).single.name, '新建的水杯');
      await shot('M09-item-insert-end');
      debugPrint(
        'QA_ITEM_MUTATION deleteOpacity=$deleting insertOpacity=$inserting; cancel retained item/photo/rule; delete cleared item/photo/rule/delivery; native=${native != null}; reduced=$reduced; speed=$timeDilation',
      );
    } finally {
      timeDilation = speed;
    }
  });
}

Future<void> _waitVisible(WidgetTester tester, Finder finder) async {
  for (var index = 0; index < 80 && finder.evaluate().isEmpty; index++) {
    await tester.pump(const Duration(milliseconds: 75));
  }
}

final _resultSwitcher = find.byWidgetPredicate(
  (widget) =>
      widget is AnimatedSwitcher &&
      widget.duration == const Duration(milliseconds: 220),
);

Future<double> _sampleFade(WidgetTester tester, Finder target) async {
  final fade = find.descendant(
    of: _resultSwitcher,
    matching: find.ancestor(of: target, matching: find.byType(FadeTransition)),
  );
  for (var frame = 0; frame < 180; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    for (final element in fade.evaluate()) {
      final opacity = (element.widget as FadeTransition).opacity;
      if (opacity.status == AnimationStatus.forward &&
          opacity.value > 0 &&
          opacity.value < 1) {
        return opacity.value;
      }
    }
  }
  fail('没有捕捉到物品列表的局部淡入');
}

class _Delivery implements ReminderDelivery {
  List<PlannedReminder> pending = [];

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> replacePending(List<PlannedReminder> reminders) async {
    pending = reminders;
  }
}
