import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const warningOnly = bool.fromEnvironment('REMEMBER_ITEM_WARNING_ONLY');

  testWidgets('物品布局、照片重试、到期筛选与通知隔离', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> screenshot(String name) async {
      if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
    }

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final db = RememberDatabase(
      databaseName:
          'remember-qa-item-list-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    final today = DateTime.utc(2026, 12, 1);
    ItemExpiry expiry(int days) =>
        ItemExpiry.direct(today.add(Duration(days: days)));
    final photo = warningOnly ? null : await _fixturePhoto();
    await db.addItem(ItemDraft(name: '工具 已过期', expiry: expiry(-1)));
    await db.addItem(ItemDraft(name: '工具 今天', expiry: expiry(0)));
    await db.addItem(const ItemDraft(name: '收纳 无到期日'));
    await db.addItem(
      ItemDraft(
        name: 'Tea 七天边界',
        expiry: expiry(7),
        photos: [
          if (!warningOnly) Uint8List.fromList([1, 2, 3]),
        ],
      ),
    );
    await db.addItem(
      ItemDraft(
        name: 'Tea 八天边界',
        purchasedOn: today,
        expiry: expiry(8),
        photos: [?photo],
      ),
    );
    final entries = await db.readItems();
    final damaged = entries.singleWhere((item) => item.name == 'Tea 七天边界');
    final key = (scope: ReminderScope.item, id: damaged.id);
    final delivery = _DeliveryProbe();
    final reminders = Reminders(
      store: db,
      dates: db,
      readItems: db.readItems,
      timeZones: db,
      delivery: delivery,
      deviceDayAt: (instant) async => beijingDayAt(instant),
      deviceInstantAt: (date, hour, minute) async =>
          beijingInstantAt(date, hour, minute),
      now: () => today,
    );
    expect(
      await reminders.save(key, const ReminderOptions(leadDays: 2)),
      ReminderSaveResult.saved,
    );
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: db,
        timeZones: db,
        reminders: reminders,
        deviceDayAt: (instant) async => beijingDayAt(instant),
        now: () => today,
        savePreferences: (prefs) => db.writeUiPreferences(prefs.values),
      ),
    );
    await tester.pumpAndSettle();
    Finder tab(String label) =>
        find.widgetWithText(NavigationDestination, label);
    await tap(tab('物品'));
    Finder tile(String name) => find
        .ancestor(of: find.text(name), matching: find.byType(InkWell))
        .first;
    Finder within(Finder parent, Finder child) =>
        find.descendant(of: parent, matching: child);
    final damagedTile = tile(damaged.name);
    if (!warningOnly) {
      expect(find.text('5 件物品 · 私人档案'), findsOneWidget);
      final normalTile = tile('Tea 八天边界');
      final missingTile = tile('收纳 无到期日');
      Finder square(Finder card) => within(card, find.byType(AspectRatio));
      final left = tester.getRect(square(normalTile));
      final right = tester.getRect(square(damagedTile));
      expect(left.size, right.size);
      expect(left.width, left.height);
      expect(right.left - left.right, 11);
      expect(right.top, left.top);
      for (final card in [normalTile, damagedTile]) {
        final material = tester.widget<Material>(
          find.ancestor(of: card, matching: find.byType(Material)).first,
        );
        expect(material.borderRadius, BorderRadius.circular(20));
        expect(material.clipBehavior, Clip.antiAlias);
      }
      final decodedPhoto = within(normalTile, find.byType(RawImage));
      await _waitForPhoto(tester, decodedPhoto);
      expect(tester.widget<RawImage>(decodedPhoto).fit, BoxFit.cover);
      final retry = find.byTooltip('照片加载失败，重试');
      for (var frame = 0; frame < 60 && retry.evaluate().isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 35));
      }
      expect(within(damagedTile, retry), findsOneWidget);
      expect(
        within(missingTile, find.byIcon(Icons.inventory_2_outlined)),
        findsOneWidget,
      );
      expect(within(missingTile, retry), findsNothing);
      await screenshot('I01-02-android-item-grid-geometry');

      await tap(find.byTooltip('切换到列表'));
      Finder thumbnail(Finder card) => within(card, find.byType(ClipRRect));
      expect(tester.getSize(thumbnail(normalTile)), const Size.square(56));
      expect(tester.getSize(thumbnail(damagedTile)), const Size.square(56));
      expect(within(normalTile, find.textContaining('购入日期 ')), findsOneWidget);
      expect(within(damagedTile, find.text('未设置购入日期')), findsOneWidget);
      expect(
        within(normalTile, find.byIcon(Icons.chevron_right)),
        findsOneWidget,
      );
      expect(within(normalTile, find.text('有效期 8 天')), findsOneWidget);
      expect(within(damagedTile, find.text('7 天后到期')), findsOneWidget);
      expect(within(missingTile, find.text('未设置到期日')), findsOneWidget);
      expect(within(tile('工具 今天'), find.text('今天到期')), findsOneWidget);
      expect(within(tile('工具 已过期'), find.text('已过期 1 天')), findsOneWidget);
      await screenshot('I01-03-android-item-list-geometry');

      await db.updateItem(
        damaged.id,
        ItemDraft(name: damaged.name, expiry: damaged.expiry, photos: [photo!]),
      );
      await tap(within(damagedTile, retry));
      await _waitForPhoto(tester, within(damagedTile, find.byType(RawImage)));
      expect(find.text('物品详情'), findsNothing);
      expect(retry, findsNothing);
      await screenshot('I01-05-android-item-photo-recovered');

      final search = find.byType(TextField);
      await tester.enterText(search, '  tEA  ');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.text(damaged.name), findsOneWidget);
      expect(find.text('Tea 八天边界'), findsOneWidget);
      expect(find.text('工具 今天'), findsNothing);
      await tap(find.text('即将到期'));
      expect(find.text(damaged.name), findsOneWidget);
      expect(find.text('Tea 八天边界'), findsNothing);
      await tap(find.text('已过期'));
      expect(find.text('没有符合条件的物品'), findsOneWidget);
      await screenshot('I01-08-android-item-filter-no-match');
      await tap(find.byTooltip('清空搜索'));
      expect(find.text('工具 已过期'), findsOneWidget);
      expect(find.text('工具 今天'), findsNothing);
      debugPrint(
        'QA_I01_GRID ${left.size} gap=11 radius=20; LIST 56x56; 5 statuses; corrupt photo recovered; combined filter verified',
      );
    }
    await tap(find.text('即将到期'));
    expect(find.text(damaged.name), findsOneWidget);
    expect(find.text('工具 今天'), findsOneWidget);

    await tap(tab('设置'));
    final baselineCalls = delivery.replacements;
    final pending = delivery.pending.single;
    final rule = (await db.readReminders()).single;
    await tap(find.text('到期预警'));
    await tester.enterText(find.byType(TextFormField), '1');
    await tap(find.text('完成'));
    expect(
      UiPreferences.fromValues(await db.readUiPreferences()).expiryWarningDays,
      1,
    );
    final updatedRule = (await db.readReminders()).single;
    expect(updatedRule.key, rule.key);
    expect(updatedRule.options.leadDays, rule.options.leadDays);
    expect(updatedRule.options.hour, rule.options.hour);
    expect(updatedRule.options.minute, rule.options.minute);
    await tap(tab('物品'));
    expect(find.text(damaged.name), findsNothing);
    expect(find.text('工具 今天'), findsOneWidget);
    await tap(find.text('全部'));
    expect(within(damagedTile, find.text('有效期 7 天')), findsOneWidget);
    expect(delivery.replacements, baselineCalls);
    expect(delivery.pending, [pending]);
    debugPrint(
      'QA_I01_WARNING threshold 7→1 with unchanged reminder rule and delivery',
    );
  });
}

Future<Uint8List> _fixturePhoto() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 90, 48),
    Paint()..color = const Color(0xff114d55),
  );
  canvas.drawCircle(
    const Offset(45, 24),
    18,
    Paint()..color = const Color(0xffeeb05b),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(90, 48);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

Future<void> _waitForPhoto(WidgetTester tester, Finder photo) async {
  for (var frame = 0; frame < 60; frame++) {
    if (photo.evaluate().isNotEmpty &&
        tester.widget<RawImage>(photo).image != null) {
      return;
    }
    await tester.pump(const Duration(milliseconds: 35));
  }
  fail('物品缩略图没有解码');
}

class _DeliveryProbe implements ReminderDelivery {
  List<PlannedReminder> pending = [];
  int replacements = 0;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> replacePending(List<PlannedReminder> reminders) async {
    pending = List.unmodifiable(reminders);
    replacements++;
  }
}
