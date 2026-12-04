import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/backup/backup_exporter.dart';
import 'package:remember/backup/backup_importer.dart';
import 'package:remember/backup/backup_snapshot.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/date_share_page.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const refreshReferences = bool.fromEnvironment(
    'REMEMBER_REFRESH_REFERENCE_GAPS',
  );
  const darkSurfaces = bool.fromEnvironment('REMEMBER_DARK_SURFACES_ONLY');
  final log = <String>[];

  testWidgets('Android 四入口、日期筛选、物品到期筛选和应用偏好', (tester) async {
    final database = RememberDatabase(
      databaseName:
          'remember-ui-qa-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    const time = 2026;
    final today = DateTime.utc(time, 11, 30);
    final vault = CredentialVault(database);
    final birthday = await database.createDate(
      DateEntry(
        title: '妈妈的生日',
        type: DateEntryType.birthday,
        targetDate: DateTime.utc(1980, 12, 12),
      ),
    );
    final newYear = await database.createDate(
      DateEntry(title: '2027 元旦', targetDate: DateTime.utc(2027, 1, 1)),
    );
    await database.add(
      DateEntry(
        title: '相识纪念日',
        type: DateEntryType.anniversary,
        targetDate: DateTime.utc(time, 12, 25),
      ),
    );
    await database.add(
      DateEntry(title: '已结束的预约', targetDate: DateTime.utc(time, 11, 24)),
    );

    await database.writeDatePins((ids: [birthday, newYear], manual: false));

    final messenger = tester.binding.defaultBinaryMessenger;
    if (capture) {
      // The OS prevents screenshots during an authenticated vault session.
      // These three visual fixtures exercise the same Flutter UI with test data.
      for (final credential in [
        ['GitHub', 'demo@example.com', 'test-only'],
        ['QQ', '123456789', 'test-only'],
        ['邮箱', 'hello@example.com', 'test-only'],
      ].reversed) {
        await database.addCredentialCiphertext(
          Uint8List.fromList(utf8.encode(jsonEncode(credential))),
        );
      }
      messenger.setMockMethodCallHandler(CredentialVault.channel, (call) async {
        return switch (call.method) {
          'usesLegacyCredentialActivity' => false,
          'unlock' => 42,
          'encrypt' || 'decrypt' => (call.arguments as Map)['bytes'],
          'lock' || 'redacted' => null,
          _ => throw MissingPluginException(call.method),
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(CredentialVault.channel, null),
      );
    }

    await database.addItem(
      ItemDraft(
        name: '旅行耳机',
        purchasedOn: today,
        photos: [
          await _fixturePhoto(const Color(0xFFDCDDE0), Icons.headphones),
        ],
      ),
    );
    await database.addItem(
      ItemDraft(
        name: '相机',
        purchasedOn: today,
        photos: [
          await _fixturePhoto(const Color(0xFFD9D9DC), Icons.camera_alt),
          await _fixturePhoto(const Color(0xFFDBDBDF), Icons.camera),
        ],
      ),
    );
    await database.addItem(
      ItemDraft(
        name: '咖啡豆',
        photos: [await _fixturePhoto(const Color(0xFFE6DED4), Icons.coffee)],
        expiry: ItemExpiry.direct(DateTime.utc(time, 12, 10)),
      ),
    );
    await database.addItem(
      ItemDraft(
        name: '护手霜',
        photos: [
          await _fixturePhoto(const Color(0xFFE9E5DF), Icons.spa_outlined),
        ],
        expiry: ItemExpiry.direct(DateTime.utc(time, 12, 3)),
      ),
    );

    await database.writeReminder((
      scope: ReminderScope.date,
      id: birthday,
    ), const ReminderOptions(leadDays: 3));
    final reminders = Reminders(
      store: database,
      dates: database,
      readItems: database.readItems,
      timeZones: database,
      delivery: _VisualReminderDelivery(),
      deviceDayAt: (_) async =>
          (date: today, nextStart: today.add(const Duration(days: 1))),
      deviceInstantAt: (day, hour, minute) async =>
          day.add(Duration(hours: hour, minutes: minute)),
      now: () => today,
    );

    Widget app(UiPreferences preferences) => MainApp(
      dateEntries: database,
      items: database,
      timeZones: database,
      vault: vault,
      reminders: reminders,
      backupExporter: BackupExporter(
        source: BackupSource(database.databaseName),
        vault: vault,
      ),
      backupImporter: BackupImporter(
        databaseName: database.databaseName,
        vault: vault,
      ),
      initialPreferences: preferences,
      savePreferences: (value) => database.writeUiPreferences(value.values),
      now: () => today,
    );

    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> screenshot(String name, {bool settle = true}) async {
      if (!capture || !Platform.isAndroid) return;
      if (settle) await tester.pumpAndSettle();
      final bytes = await binding.takeScreenshot(name);
      if (darkSurfaces) {
        final directory = Directory(
          '${Directory.systemTemp.parent.path}/files/remember-dark-captures',
        );
        await directory.create(recursive: true);
        await File(
          '${directory.path}/$name.png',
        ).writeAsBytes(bytes, flush: true);
        (binding.reportData!['screenshots'] as List).removeLast();
      }
      log.add(name);
      debugPrint('UI_QA captured $name');
    }

    await tester.pumpWidget(
      app(
        UiPreferences(
          appearance: darkSurfaces ? ThemeMode.dark : ThemeMode.light,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (darkSurfaces) {
      await _captureDarkSurfaces(tester, (name) => screenshot(name));
      await tester.pumpWidget(const SizedBox.shrink());
      await database.close();
      return;
    }
    if (refreshReferences) {
      void checkName() {
        final label = find.descendant(
          of: find.byType(RememberNameField),
          matching: find.text('名称'),
        );
        final input = find.byType(TextFormField);
        expect(label.hitTestable(), findsOneWidget);
        expect(
          tester.getBottomLeft(label).dy,
          lessThanOrEqualTo(tester.getTopLeft(input).dy),
        );
      }

      await _tap(tester, find.byTooltip('添加日期'));
      checkName();
      await screenshot('R01-07-current-02-date-create-once');
      await _tap(tester, find.text('生日'));
      checkName();
      expect(find.text('历法'), findsOneWidget);
      await screenshot('R01-07-current-05-date-create-birthday');
      await _tap(tester, find.text('取消'));
      await _tab(tester, '物品');
      await _tap(tester, find.byTooltip('添加物品'));
      checkName();
      await screenshot('R01-07-current-04-item-create');
      await _tap(tester, find.text('取消'));

      await _tab(tester, '保险箱');
      await _tap(tester, find.text('验证身份'));
      await _waitFor(tester, () => find.text('GitHub').evaluate().isNotEmpty);
      final add = find.byTooltip('添加凭据').hitTestable();
      final lock = find.byTooltip('立即上锁').hitTestable();
      expect(add, findsOneWidget);
      expect(lock, findsOneWidget);
      expect(tester.getCenter(add).dx, greaterThan(tester.getCenter(lock).dx));
      await tester.pump(const Duration(milliseconds: 400));
      await screenshot('R01-07-current-07-vault-unlocked');
      await _tap(tester, add);
      expect(find.text('添加凭据'), findsOneWidget);
      await _tap(tester, find.text('取消'));
      debugPrint(
        'REFERENCE_REFRESH three visible name labels; vault add and lock available',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await database.close();
      return;
    }
    expect(find.text('置顶 · 重点日期'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '妈妈的生日'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '2027 元旦'), findsOneWidget);
    await screenshot('01-date-home');
    await _tap(tester, find.byTooltip('添加日期'));
    expect(find.text('新建日期'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '提醒'), findsOneWidget);
    await screenshot('02-date-create-once');
    await _tap(tester, find.text('生日'));
    expect(find.text('历法'), findsOneWidget);
    await screenshot('05-date-create-birthday');
    await _tap(tester, find.text('取消'));
    await _tap(tester, find.text('纪念日'));
    expect(find.widgetWithText(ListTile, '相识纪念日'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '2027 元旦'), findsNothing);
    await _tap(tester, find.widgetWithText(ListTile, '相识纪念日'));
    await _tap(tester, find.text('置顶'));
    expect((await database.readDatePins()).ids, hasLength(3));
    await _tap(tester, find.text('编辑'));
    await tester.enterText(find.byType(TextFormField), '周年纪念');
    await _tap(tester, find.text('保存'));
    expect(
      (await database.read()).any((entry) => entry.title == '周年纪念'),
      isTrue,
    );
    await _waitFor(tester, () => find.text('分享 / 存图').evaluate().isNotEmpty);
    await _tap(tester, find.text('分享 / 存图'));
    await screenshot('date-share');
    final dimensions = <(int, int)>[];
    messenger.setMockMethodCallHandler(DateSharePage.channel, (call) async {
      final data = ByteData.sublistView(call.arguments as Uint8List);
      expect(data.getUint32(0), 0x89504e47);
      dimensions.add((data.getUint32(16), data.getUint32(20)));
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(DateSharePage.channel, null),
    );
    await _tap(tester, find.text('保存图片'));
    await _waitFor(tester, () => dimensions.length == 1);
    await _dismissMessage(tester);
    for (final ratio in ['4:5', '9:16']) {
      final target = find.text(ratio);
      final scrollable = find
          .byWidgetPredicate(
            (node) =>
                node is Scrollable &&
                axisDirectionToAxis(node.axisDirection) == Axis.vertical,
          )
          .first;
      await tester.scrollUntilVisible(target, 180, scrollable: scrollable);
      await _tap(tester, target);
      final count = dimensions.length + 1;
      await _tap(tester, find.text('保存图片'));
      await _waitFor(tester, () => dimensions.length == count);
      await _dismissMessage(tester);
    }
    expect(dimensions, [(1080, 1080), (1080, 1350), (1080, 1920)]);
    messenger.setMockMethodCallHandler(DateSharePage.channel, null);
    if (Platform.isAndroid) {
      await _tap(tester, find.text('保存图片'));
      await _waitFor(tester, () => find.text('图片已保存到相册').evaluate().isNotEmpty);
    }
    await _dismissMessage(tester);
    await _tap(tester, find.byType(BackButton));
    await tester.scrollUntilVisible(
      find.text('删除日期'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await _tap(tester, find.text('删除日期'));
    await _tap(tester, find.text('取消'));
    expect(
      (await database.read()).any((entry) => entry.title == '周年纪念'),
      isTrue,
    );
    await _tap(tester, find.text('删除日期'));
    await _tap(tester, find.text('删除'));
    expect(
      (await database.read()).any((entry) => entry.title == '周年纪念'),
      isFalse,
    );
    expect((await database.readDatePins()).ids, [birthday, newYear]);

    await _tab(tester, '物品');
    expect(find.text('护手霜'), findsOneWidget);
    await screenshot('03-items-grid');
    await tester.scrollUntilVisible(
      find.text('相机'),
      220,
      scrollable: find
          .byWidgetPredicate(
            (node) =>
                node is Scrollable &&
                axisDirectionToAxis(node.axisDirection) == Axis.vertical,
          )
          .hitTestable()
          .first,
    );
    await _tap(tester, find.text('相机'));
    await _tap(tester, find.byTooltip('下一张照片'));
    expect(find.byKey(const ValueKey('current-photo-2')), findsOneWidget);
    await _tap(tester, find.text('编辑'));
    await tester.enterText(find.byType(TextFormField), '胶片相机');
    await _tap(tester, find.text('保存物品'));
    expect(
      (await database.readItems()).any((item) => item.name == '胶片相机'),
      isTrue,
    );
    await _waitFor(tester, () => find.byType(BackButton).evaluate().isNotEmpty);
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('即将到期'));
    expect(find.text('护手霜'), findsOneWidget);
    expect(find.text('咖啡豆'), findsNothing);
    await _tap(tester, find.byTooltip('切换到列表'));
    expect(find.byTooltip('切换到网格'), findsOneWidget);
    await _tap(tester, find.byTooltip('添加物品'));
    expect(find.text('新建物品'), findsOneWidget);
    await screenshot('04-item-create');
    await _tap(tester, find.text('取消'));

    await _tab(tester, '保险箱');
    expect(find.text('保险箱已锁定'), findsOneWidget);
    await screenshot('06-vault-locked');
    if (capture) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _tap(tester, find.text('验证身份'));
      await _waitFor(tester, () => find.text('GitHub').evaluate().isNotEmpty);
      await screenshot('07-vault-unlocked');
      await _tap(tester, find.text('GitHub'));
      expect(find.text('••••••••••••'), findsOneWidget);
      expect(find.text('test-only'), findsNothing);
      await screenshot('08-credential-detail');
      await _tap(tester, find.text('编辑'));
      await screenshot('09-credential-edit');
      await _tap(tester, find.text('取消'));
      await _tap(
        tester,
        find.byTooltip(
          MaterialLocalizations.of(
            tester.element(find.text('凭据详情')),
          ).backButtonTooltip,
        ),
      );
    }
    await _tab(tester, '设置');
    await screenshot('10-settings');
    await _tap(tester, find.text('应用外观'));
    await screenshot('11-appearance-sheet');
    await _tap(tester, find.text('深色'));
    expect(
      Theme.of(tester.element(find.text('偏好与数据'))).brightness,
      ui.Brightness.dark,
    );
    await screenshot('settings-dark');
    final prefs = UiPreferences.fromValues(await database.readUiPreferences());
    expect(prefs.appearance, ThemeMode.dark);
    expect(prefs.itemGrid, isFalse);

    await _tap(tester, find.text('应用外观'));
    await _tap(tester, find.text('浅色'));
    await _tap(tester, find.text('备份与恢复'));
    await screenshot('12-backup-home');
    await _tap(tester, find.text('导出加密备份'));
    await screenshot('13-backup-export');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('从备份恢复'));
    await screenshot('14-backup-restore');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '校验备份'))
          .onPressed,
      isNull,
    );
    final metrics = tester.view.physicalSize / tester.view.devicePixelRatio;
    debugPrint(
      'UI_QA viewport ${metrics.width} × ${metrics.height} / ${tester.view.devicePixelRatio}; ${log.length} captures',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await database.close();
  });
}

Future<void> _captureDarkSurfaces(
  WidgetTester tester,
  Future<void> Function(String) screenshot,
) async {
  final sheet = find.byType(BottomSheet).last;
  Future<void> shot(String suffix, {bool modal = false}) async {
    final anchor = modal ? sheet : find.byType(Scaffold).last;
    final theme = Theme.of(tester.element(anchor));
    expect(theme.brightness, Brightness.dark, reason: suffix);
    expect(theme.scaffoldBackgroundColor, Colors.black, reason: suffix);
    expect(theme.colorScheme.surfaceContainerLowest, const Color(0xFF1C1C1E));
    if (modal) {
      final panel = find
          .descendant(of: sheet, matching: find.byType(Material))
          .first;
      expect(
        tester.widget<Material>(panel).color,
        Colors.black,
        reason: suffix,
      );
    }
    await screenshot('T01-08-dark-$suffix');
    debugPrint('DARK_SURFACE $suffix');
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> tapText(String text) async {
    final label = find.text(text);
    if (label.evaluate().length == 1) await tester.ensureVisible(label);
    await _tap(tester, label.hitTestable());
  }

  Future<void> openSheet(String entry, String name) async {
    await tapText(entry);
    await shot(name, modal: true);
    await back();
  }

  await _tap(tester, find.byTooltip('添加日期'));
  await shot('date-create');
  await tapText('生日');
  await tapText('历法');
  await shot('calendar-type', modal: true);
  await tapText('农历');
  await openSheet('农历日期', 'lunar-wheel');
  await _tap(tester, find.widgetWithText(ListTile, '提醒').hitTestable());
  await shot('reminder-disabled', modal: true);
  await tapText('启用提醒');
  await shot('reminder-enabled', modal: true);
  await openSheet('提醒时间', 'reminder-time');
  await back();
  await back();
  await openSheet('排序', 'date-sort');
  await _tap(tester, find.widgetWithText(ListTile, '妈妈的生日').hitTestable());
  await tapText('编辑');
  await shot('date-edit');
  await back();
  await tapText('分享 / 存图');
  await shot('date-share-editor');
  final charcoal = find.byTooltip('炭黑');
  await tester.ensureVisible(charcoal);
  await _tap(tester, charcoal.hitTestable());
  expect(
    find.descendant(of: charcoal, matching: find.byIcon(Icons.check)),
    findsOneWidget,
  );
  await shot('share-charcoal');
  await _tap(tester, find.byTooltip('自定义颜色').hitTestable());
  await shot('share-custom-color', modal: true);
  await back();
  await back();
  await back();

  await _tab(tester, '物品');
  await _tap(tester, find.byTooltip('添加物品'));
  await shot('item-create');
  await openSheet('添加照片', 'item-photo-source');
  await back();
  await tapText('护手霜');
  await tapText('设置到期日');
  await shot('expiry-direct', modal: true);
  await tapText('保质期推算');
  await shot('expiry-calculated', modal: true);
  await back();
  await tapText('编辑');
  await shot('item-edit');
  await back();
  await back();

  await _tab(tester, '设置');
  await openSheet('应用外观', 'appearance');
  await openSheet('应用时区', 'timezone');
  await openSheet('到期预警', 'expiry-warning');
  for (final (entry, name) in [
    ('设备身份保护', 'device-security'),
    ('关于莫忘', 'about'),
    ('启动画面预览', 'launch-preview'),
  ]) {
    final finder = find.text(entry);
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        160,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
    }
    await tapText(entry);
    await shot(name);
    await back();
  }
  final backup = find.text('备份与恢复');
  if (backup.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      backup,
      -160,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
  }
  await tapText('备份与恢复');
  await shot('backup-home');
  await tapText('导出加密备份');
  await shot('backup-export');
  await back();
  await tapText('从备份恢复');
  await shot('backup-restore');
}

Future<void> _tab(WidgetTester tester, String label) => _tap(
  tester,
  find.widgetWithText(NavigationDestination, label).hitTestable(),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().length != 1) {
    await _waitFor(tester, () => finder.evaluate().length == 1);
  }
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<Uint8List> _fixturePhoto(Color background, IconData icon) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(background, BlendMode.src);
  final painter = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        color: const Color(0xFF444449),
        fontFamily: icon.fontFamily,
        fontSize: 128,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(
    canvas,
    Offset((240 - painter.width) / 2, (240 - painter.height) / 2),
  );
  painter.dispose();
  final picture = recorder.endRecording();
  final image = await picture.toImage(240, 240);
  picture.dispose();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

Future<void> _dismissMessage(WidgetTester tester) async {
  final context = tester.element(find.text('分享卡片'));
  dismissRememberToast(context);
  await tester.pumpAndSettle();
}

Future<void> _waitFor(WidgetTester tester, bool Function() ready) async {
  for (var frame = 0; frame < 80 && !ready(); frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(
    ready(),
    isTrue,
    reason: 'Android action did not finish within 8 seconds',
  );
  await tester.pumpAndSettle();
}

class _VisualReminderDelivery implements ReminderDelivery {
  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> replacePending(List<PlannedReminder> reminders) async {}
}
