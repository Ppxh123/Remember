import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/date_picker_sheet.dart';
import 'package:remember/dates/lunar_date.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const liveTheme = bool.fromEnvironment('REMEMBER_THEME_LIVE_TRANSITION_ONLY');

  Future<void> screenshot(String name) async {
    if (!capture || !Platform.isAndroid) return;
    final bytes = await binding.takeScreenshot(name);
    if (liveTheme) {
      final directory = Directory(
        '${Directory.systemTemp.parent.path}/files/remember-theme-captures',
      );
      await directory.create(recursive: true);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(bytes, flush: true);
      (binding.reportData!['screenshots'] as List).removeLast();
    }
  }

  Future<RememberDatabase> open(
    WidgetTester tester,
    String name, {
    Future<void> Function(RememberDatabase)? seed,
    DateEntries Function(RememberDatabase)? dateSource,
    ThemeMode appearance = ThemeMode.light,
    DateTime Function()? now,
  }) async {
    final db = RememberDatabase(
      databaseName:
          'remember-qa-$name-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    await seed?.call(db);
    await tester.pumpWidget(
      MainApp(
        dateEntries: dateSource?.call(db) ?? db,
        items: db,
        timeZones: db,
        savePreferences: (value) => db.writeUiPreferences(value.values),
        initialPreferences: UiPreferences(appearance: appearance),
        now: now ?? () => DateTime.utc(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  if (const bool.fromEnvironment('REMEMBER_FORM_PRESS_ONLY')) {
    const reduced = bool.fromEnvironment('REMEMBER_EXPECT_REDUCED_MOTION');
    testWidgets('Android 表单按钮按压、取消、禁用和实际触控区', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final db = await open(
        tester,
        'form-press',
        now: () => DateTime.utc(2200, 1, 5),
      );
      await _press(tester, find.byTooltip('添加日期'));
      final save = find.widgetWithText(TextButton, '保存');
      final press = find.ancestor(
        of: save,
        matching: find.byType(RememberPress),
      );
      final transform = find.descendant(
        of: press,
        matching: find.byWidgetPredicate(
          (w) => w is Transform && !w.transformHitTests,
        ),
      );
      double scale() =>
          tester.widget<Transform>(transform).transform.storage[0];
      final hitBox = tester.getRect(press);
      expect(hitBox.width, greaterThanOrEqualTo(48));
      expect(hitBox.height, greaterThanOrEqualTo(48));
      expect(MediaQuery.disableAnimationsOf(tester.element(save)), reduced);
      expect(scale(), closeTo(1, .001));
      final input = find.byType(TextFormField);
      const name = '按压反馈夹具';
      await tester.enterText(input, name);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final originalSpeed = timeDilation;
      if (!reduced) timeDilation = 5;
      try {
        final timer = Stopwatch()..start();
        final hold = await tester.startGesture(hitBox.center);
        await tester.pump();
        await tester.pump(Duration(milliseconds: reduced ? 0 : 325));
        final halfway = scale();
        if (reduced) {
          expect(halfway, closeTo(.97, .001));
        } else {
          expect(halfway, inExclusiveRange(.971, .999));
          debugPrint(
            'FORM_PRESS middle=$halfway t=${timer.elapsedMilliseconds}ms',
          );
          await screenshot('M07-android-form-press-middle');
          await tester.pump(const Duration(milliseconds: 650));
        }
        expect(scale(), closeTo(.97, .001));
        expect(tester.getRect(press), hitBox);
        debugPrint(
          'FORM_PRESS held=${scale()} bounds=$hitBox t=${timer.elapsedMilliseconds}ms',
        );
        await screenshot('M07-android-form-press-held');
        await hold.moveBy(const Offset(-100, 110));
        await tester.pumpAndSettle();
        expect(scale(), closeTo(1, .001));
        await hold.up();
        await tester.pumpAndSettle();
        expect(await db.read(), isEmpty);
        final cancel = await tester.startGesture(hitBox.center);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 750));
        await cancel.cancel();
        await tester.pumpAndSettle();
        expect(scale(), closeTo(1, .001));
        expect(await db.read(), isEmpty);
        await screenshot('M07-android-form-press-released');
      } finally {
        timeDilation = originalSpeed;
      }

      await _press(tester, find.text('生日'));
      await _press(tester, find.text('历法'));
      await _press(tester, find.text('农历'));
      expect(tester.widget<TextButton>(save).onPressed, isNull);
      final unavailable = await tester.startGesture(tester.getCenter(press));
      await tester.pump(const Duration(milliseconds: 160));
      expect(scale(), closeTo(1, .001));
      await unavailable.up();
      expect(await db.read(), isEmpty);
      await _press(tester, find.text('历法'));
      await _press(tester, find.text('公历'));
      final activeBounds = tester.getRect(press);
      final edge = Offset(activeBounds.left + 1, activeBounds.center.dy);
      final edgePress = await tester.startGesture(edge);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(scale(), closeTo(.97, .001));
      await edgePress.up();
      await tester.pumpAndSettle();
      expect((await db.read()).single.title, name);
      debugPrint(
        'FORM_PRESS reduced=$reduced; release/reset, disabled no-op, edge touch saved exactly once',
      );
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_HOME_LOAD_RETRY_ONLY')) {
    testWidgets('Android 应用时区与物品列表首读失败后重试', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final db = RememberDatabase(
        databaseName:
            'remember-qa-home-retry-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      await db.add(
        DateEntry(title: '时区重试夹具', targetDate: DateTime.utc(2026, 12, 12)),
      );
      await db.addItem(const ItemDraft(name: '物品重试夹具'));
      final timeZones = _DelayedTimeZoneRead(db);
      final items = _DelayedItemsRead(db);
      await tester.pumpWidget(
        MainApp(
          dateEntries: db,
          items: items,
          timeZones: timeZones,
          now: () => DateTime.utc(2026, 12, 1),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(timeZones.reads, 1);
      timeZones.first.completeError(StateError('QA time-zone read failed'));
      await tester.pumpAndSettle();
      final zoneRetry = find.text('读取应用时区失败，重试');
      expect(zoneRetry, findsOneWidget);
      await tester.tap(zoneRetry);
      final dateResult = find.textContaining('时区重试夹具', findRichText: true);
      for (var i = 0; i < 40 && dateResult.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 75));
      }
      expect(dateResult, findsWidgets);
      expect(timeZones.reads, 2);

      await tester.tap(find.widgetWithText(NavigationDestination, '物品'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(items.reads, 1);
      items.first.completeError(StateError('QA item-list read failed'));
      await tester.pumpAndSettle();
      final itemRetry = find.text('读取失败，重试');
      expect(itemRetry, findsOneWidget);
      await screenshot('S01-08-android-item-list-load-error');
      await _press(tester, itemRetry);
      expect(find.text('物品重试夹具'), findsOneWidget);
      expect(items.reads, 2);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      debugPrint(
        'HOME_LOAD_RETRY zones=2 items=2; loading and error cleared; records from SQLite',
      );
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_DATE_FORM_ERRORS_ONLY')) {
    testWidgets('Android 日期拒绝超范围农历、重复提交并保留故障草稿', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final firstWrite = Completer<void>();
      late _DelayedFirstDateWrite dates;
      final db = await open(
        tester,
        'date-form-errors',
        dateSource: (db) =>
            dates = _DelayedFirstDateWrite(db, firstWrite.future),
        now: () => DateTime.utc(2200, 1, 5),
      );
      await _press(tester, find.byTooltip('添加日期'));
      const draft = '超范围历法夹具';
      await tester.enterText(find.byType(TextFormField), draft);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _press(tester, find.text('生日'));
      await _press(tester, find.text('历法'));
      await _press(tester, find.text('农历'));

      final save = find.widgetWithText(TextButton, '保存');
      expect(tester.widget<TextButton>(save).onPressed, isNull);
      expect(find.text('请选择 1901–2100 年的农历日期'), findsOneWidget);
      expect(dates.attempts, 0);
      await screenshot('D07-08-android-out-of-range-lunar');

      await _press(tester, find.text('历法'));
      await _press(tester, find.text('公历'));
      final saveAt = tester.getCenter(save);
      await tester.tapAt(saveAt);
      await tester.pump();
      final saving = find.widgetWithText(TextButton, '正在保存');
      expect(tester.widget<TextButton>(saving).onPressed, isNull);
      await tester.tapAt(saveAt);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('新建日期'), findsOneWidget);
      expect(dates.attempts, 1);
      expect(await db.read(), isEmpty);
      firstWrite.completeError(StateError('QA first write failed'));
      await tester.pumpAndSettle();
      expect(find.text('保存失败，请重试'), findsOneWidget);
      expect(find.text(draft), findsOneWidget);
      expect(await db.read(), isEmpty);
      await screenshot('D07-08-android-date-save-failed');

      await _press(tester, save);
      final entries = await db.read();
      expect(dates.attempts, 2);
      expect(entries.single.title, draft);
      expect(entries.single.type, DateEntryType.birthday);
      expect(entries.single.targetDate, DateTime.utc(2200, 1, 5));
      debugPrint(
        'DATE_FORM_ERRORS invalid lunar blocked; only one concurrent write; failure preserved draft; retry saved one record',
      );
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_ITEM_DETAIL_FALLBACKS_ONLY')) {
    testWidgets('Android 物品详情隐去空数字并优先显示到期天数', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      const undated = '无日期档案';
      const bothDates = '有购入和到期日的档案';
      await open(
        tester,
        'item-detail-date-fallbacks',
        seed: (db) async {
          await db.addItem(const ItemDraft(name: undated));
          await db.addItem(
            ItemDraft(
              name: bothDates,
              purchasedOn: DateTime.utc(2026, 11, 20),
              expiry: ItemExpiry.direct(DateTime.utc(2026, 12, 5)),
            ),
          );
        },
      );
      await _press(tester, find.widgetWithText(NavigationDestination, '物品'));
      await _press(tester, find.text(undated));
      final digits = find.textContaining(RegExp(r'^\d+ 天$'));
      expect(find.byType(PageView), findsNothing);
      expect(digits, findsNothing);
      expect(find.text('已持有'), findsNothing);
      expect(find.text('未设置到期日'), findsOneWidget);
      await screenshot('I03-04-android-item-detail-undated');

      await _press(tester, find.byType(BackButton));
      await _press(tester, find.text(bothDates));
      expect(find.byType(PageView), findsNothing);
      expect(find.text('4 天'), findsOneWidget);
      expect(find.text('11 天'), findsNothing);
      expect(find.text('已持有'), findsNothing);
      expect(digits, findsOneWidget);
      await screenshot('I03-04-android-item-detail-expiry-priority');
      debugPrint(
        'ITEM_DETAIL_FALLBACKS undated: no day card; both: expiry 4 days, no holding 11 days',
      );
    });
    return;
  }

  if (liveTheme) {
    testWidgets('Android 系统主题跟随详情和弹层并支持快速反向', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      const dateFixture = '主题切换日期夹具';
      const itemFixture = '主题切换物品夹具';
      final db = await open(
        tester,
        'theme-live',
        appearance: ThemeMode.system,
        seed: (db) async {
          await db.add(
            DateEntry(
              title: dateFixture,
              targetDate: DateTime.utc(2026, 12, 19),
            ),
          );
          await db.addItem(
            ItemDraft(
              name: itemFixture,
              expiry: ItemExpiry.direct(DateTime.utc(2026, 12, 8)),
            ),
          );
        },
      );
      List<Color> palette(ThemeData theme) => [
        theme.scaffoldBackgroundColor,
        theme.colorScheme.surfaceContainerLowest,
        theme.colorScheme.onSurface,
        theme.colorScheme.onSurfaceVariant,
        theme.colorScheme.outlineVariant,
        theme.colorScheme.surfaceContainer,
      ];
      final light = palette(rememberTheme(Brightness.light));
      final dark = palette(rememberTheme(Brightness.dark));
      ThemeData theme(Finder anchor) => Theme.of(tester.element(anchor));
      List<Color> current(Finder anchor) => palette(theme(anchor));
      expect(
        tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .themeAnimationDuration,
        const Duration(milliseconds: 250),
      );

      Future<void> switchSystem(
        Brightness target,
        Finder anchor,
        String marker,
      ) async {
        debugPrint(marker);
        for (
          var i = 0;
          i < 100 &&
              MediaQuery.platformBrightnessOf(tester.element(anchor)) != target;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(MediaQuery.platformBrightnessOf(tester.element(anchor)), target);
      }

      Future<List<Color>> halfway(
        Finder anchor,
        List<Color> from,
        List<Color> to,
      ) async {
        for (var i = 0; i < 22; i++) {
          await tester.pump(const Duration(milliseconds: 55));
          final seen = current(anchor);
          final fraction =
              (seen.first.r - from.first.r) / (to.first.r - from.first.r);
          if (fraction < .35) continue;
          expect(fraction, lessThan(.78));
          for (var j = 0; j < seen.length; j++) {
            final expected = Color.lerp(from[j], to[j], fraction)!;
            expect(seen[j].r, closeTo(expected.r, .012));
            expect(seen[j].g, closeTo(expected.g, .012));
            expect(seen[j].b, closeTo(expected.b, .012));
          }
          return seen;
        }
        fail('Theme did not reach a measured intermediate palette');
      }

      final speed = timeDilation;
      try {
        await _press(tester, find.widgetWithText(ListTile, dateFixture));
        final date = find.text('日期详情');
        final originalPosition = tester.getRect(date);
        expect(current(date), light);
        await screenshot('M19-android-date-detail-light');
        timeDilation = 8;
        await switchSystem(Brightness.dark, date, 'QA_THEME_NIGHT_DARK_DATE');
        final dateMiddle = await halfway(date, light, dark);
        final number = find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              w.text.toPlainText(includeSemanticsLabels: false) == '18  天',
        );
        final span = tester.widget<RichText>(number).text as TextSpan;
        Color? digitsColor;
        span.visitChildren((child) {
          if (child is TextSpan && child.text == '18') {
            digitsColor = child.style?.color;
          }
          return true;
        });
        expect(digitsColor, dateMiddle[2]);
        expect(tester.getRect(date), originalPosition);
        debugPrint(
          'M19_DATE middle=${dateMiddle.map((c) => c.toARGB32().toRadixString(16)).join(",")}',
        );
        await screenshot('M19-android-date-detail-middle');
        await tester.pumpAndSettle();
        expect(current(date), dark);
        await screenshot('M19-android-date-detail-dark');
        timeDilation = speed;
        await _press(tester, find.byType(BackButton));
        await _press(tester, find.widgetWithText(NavigationDestination, '物品'));
        await _press(tester, find.text(itemFixture));
        final item = find.text('物品详情');
        expect(current(item), dark);
        await screenshot('T01-08-android-dark-item-detail');
        await _press(tester, find.text('设置到期日'));
        final sheet = find.byType(BottomSheet);
        final sheetBounds = tester.getRect(sheet);
        final sheetWidget = tester.element(sheet);
        expect(current(sheet), dark);
        await screenshot('T01-08-android-dark-item-expiry-sheet');

        timeDilation = 8;
        await switchSystem(
          Brightness.light,
          sheet,
          'QA_THEME_NIGHT_LIGHT_EXPIRY',
        );
        final sheetMiddle = await halfway(sheet, dark, light);
        expect(current(item), sheetMiddle);
        expect(tester.getRect(sheet), sheetBounds);
        expect(tester.element(sheet), same(sheetWidget));
        debugPrint(
          'M19_EXPIRY reverse=${sheetMiddle.map((c) => c.toARGB32().toRadixString(16)).join(",")}',
        );
        await screenshot('M19-android-expiry-sheet-reverse-middle');
        await tester.pumpAndSettle();
        expect(current(sheet), light);
        expect(current(item), light);

        await switchSystem(
          Brightness.dark,
          sheet,
          'QA_THEME_NIGHT_DARK_RETARGET',
        );
        await halfway(sheet, light, dark);
        await switchSystem(
          Brightness.light,
          sheet,
          'QA_THEME_NIGHT_LIGHT_RETARGET',
        );
        await tester.pumpAndSettle();
        expect(tester.element(sheet), same(sheetWidget));
        expect(tester.getRect(sheet), sheetBounds);
        expect(current(sheet), light);
        expect(current(item), light);
        expect(await db.readUiPreferences(), isEmpty);
        debugPrint(
          'M19_RETARGET same sheet and detail; final light; system-only preference unchanged',
        );
      } finally {
        timeDilation = speed;
      }
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_CAPTURE_SYSTEM_DARK_ONLY')) {
    testWidgets('Android 跟随系统的四标签和日期弹层深色显示', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final db = await open(
        tester,
        'system-dark',
        appearance: ThemeMode.system,
        seed: (db) async {
          await db.add(
            DateEntry(title: '深色日期', targetDate: DateTime.utc(2026, 12, 19)),
          );
          await db.addItem(const ItemDraft(name: '深色物品'));
        },
      );
      Finder tab(String label) =>
          find.widgetWithText(NavigationDestination, label);
      void expectDark(Finder anchor) {
        final context = tester.element(anchor);
        expect(MediaQuery.platformBrightnessOf(context), Brightness.dark);
        expect(Theme.of(context).brightness, Brightness.dark);
      }

      final dates = tab('日期');
      expect(Theme.of(tester.element(dates)).brightness, Brightness.light);
      debugPrint('QA_SYSTEM_DARK_WAITING_FOR_ANDROID');
      for (
        var i = 0;
        i < 160 &&
            MediaQuery.platformBrightnessOf(tester.element(dates)) !=
                Brightness.dark;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await tester.pumpAndSettle();
      expectDark(tab('日期'));
      await screenshot('P37-android-system-dark-dates');
      await _press(tester, find.byTooltip('添加日期'));
      await _press(tester, find.text('目标日期'));
      final sheet = find.byType(BottomSheet);
      expectDark(sheet);
      await screenshot('T01-08-android-system-dark-date-sheet');
      await _press(
        tester,
        find.descendant(of: sheet, matching: find.text('取消')),
      );
      await _press(tester, find.text('取消'));
      await _press(tester, tab('物品'));
      expectDark(find.text('深色物品'));
      await screenshot('P38-android-system-dark-items');
      await _press(tester, tab('保险箱'));
      expectDark(tab('保险箱'));
      await screenshot('T01-08-android-system-dark-vault');
      await _press(tester, tab('设置'));
      expectDark(find.text('应用外观'));
      expect(find.text('跟随系统'), findsOneWidget);
      expect(await db.readUiPreferences(), isEmpty);
      await screenshot('P36-android-system-dark-settings');
      debugPrint(
        'QA_SYSTEM_DARK: four tabs and date sheet follow Android dark mode',
      );
    });
    return;
  }

  const legacyRun = String.fromEnvironment('REMEMBER_QA_LEGACY_DEFAULTS_RUN');
  if (legacyRun.isNotEmpty) {
    testWidgets('Android 旧数据库保留日期并采用未保存的界面默认值', (tester) async {
      expect(legacyRun, matches(RegExp(r'^[0-9]+$')));
      final db = RememberDatabase(
        databaseName: 'remember-annual-$legacyRun.db',
      );
      expect(await db.readUiPreferences(), isEmpty);
      final prefs = UiPreferences.fromValues(await db.readUiPreferences());
      expect(prefs.appearance, ThemeMode.system);
      expect(prefs.expiryWarningDays, 7);
      expect(prefs.itemGrid, isTrue);
      final pins = await db.readDatePins();
      expect(pins.ids, isEmpty);
      expect(pins.manual, isFalse);
      final dates = await db.read();
      final existing = dates.singleWhere((entry) => entry.title == '升级前的一次性日期');
      expect(existing.type, DateEntryType.oneTime);
      expect(existing.targetDate, DateTime.utc(2026, 2, 27));
      expect(
        dates.any((entry) => entry.type == DateEntryType.birthday),
        isTrue,
      );
      expect(
        dates.any((entry) => entry.type == DateEntryType.anniversary),
        isTrue,
      );
      debugPrint(
        'QA_LEGACY_DEFAULTS run=$legacyRun dateCount=${dates.length} system/7/grid/no-pins',
      );
      await db.close();
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_CAPTURE_DATE_LIST_GAPS_ONLY')) {
    testWidgets('Android 日期三种排序及过滤时的置顶保护', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final db = await open(
        tester,
        'date-order',
        seed: (db) async {
          for (final (title, day) in [
            ('Zulu', 4),
            ('Alpha', 7),
            ('Mike', 12),
          ]) {
            await db.add(
              DateEntry(title: title, targetDate: DateTime.utc(2026, 12, day)),
            );
          }
          final ids = [
            for (final (name, day) in [('置顶纪念甲', 17), ('置顶纪念乙', 20)])
              await db.createDate(
                DateEntry(
                  title: name,
                  targetDate: DateTime.utc(2024, 12, day),
                  type: DateEntryType.anniversary,
                ),
              ),
          ];
          await db.writeDatePins((ids: ids, manual: true));
        },
      );

      Finder row(String title) => find.widgetWithText(ListTile, title);
      Future<void> expectOrder(List<String> titles) async {
        final first = row(titles.first);
        await tester.ensureVisible(first);
        await tester.pumpAndSettle();
        final offsets = [
          for (final title in titles) tester.getTopLeft(row(title)).dy,
        ];
        expect(offsets, orderedEquals([...offsets]..sort()));
        expect(offsets.toSet(), hasLength(titles.length));
      }

      Finder orderOption(String name) => find.widgetWithText(ListTile, name);
      Future<void> expectChecked(String name) async {
        await _press(tester, find.text('排序'));
        expect(
          find.descendant(
            of: orderOption(name),
            matching: find.byIcon(Icons.check),
          ),
          findsOneWidget,
        );
      }

      await expectOrder(['Zulu', 'Alpha', 'Mike']);
      await expectChecked('最近优先');
      await _press(tester, orderOption('最远优先'));
      await expectOrder(['Mike', 'Alpha', 'Zulu']);
      await expectChecked('最远优先');
      await _press(tester, orderOption('按名称排序'));
      await expectOrder(['Alpha', 'Mike', 'Zulu']);
      await expectChecked('按名称排序');
      await screenshot('D01-11-android-name-order');
      await _press(tester, find.text('取消'));
      await expectOrder(['Alpha', 'Mike', 'Zulu']);

      final saved = await db.readDatePins();
      await _press(tester, find.text('排序置顶'));
      expect(find.byType(SliverReorderableList), findsOneWidget);
      await _press(tester, find.text('纪念日'));
      expect(find.byType(SliverReorderableList), findsNothing);
      final blocked = find
          .ancestor(
            of: find.text('排序置顶'),
            matching: find.byWidgetPredicate((widget) => widget is TextButton),
          )
          .first;
      expect(tester.widget<TextButton>(blocked).onPressed, isNull);
      expect(find.text('清除筛选后可调整置顶顺序。'), findsOneWidget);
      await screenshot('D01-10-android-filter-reorder-disabled');
      await _press(tester, find.text('全部'));
      await _press(tester, find.text('完成'));
      final vertical = find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first;
      tester.state<ScrollableState>(vertical).position.jumpTo(0);
      await tester.pumpAndSettle();
      await _press(tester, find.byTooltip('搜索日期'));
      await tester.enterText(find.byType(TextField), '置顶纪念');
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(blocked).onPressed, isNull);
      expect(find.byType(SliverReorderableList), findsNothing);
      expect((await db.readDatePins()).ids, orderedEquals(saved.ids));
    });

    testWidgets(
      'Android 日期读取失败重试与全部过去顺序',
      (tester) async {
        if (capture && Platform.isAndroid) {
          await binding.convertFlutterSurfaceToImage();
        }
        late _FailFirstDateRead repository;
        await open(
          tester,
          'date-past',
          dateSource: (db) => repository = _FailFirstDateRead(db),
          seed: (db) async {
            for (final (title, day) in [
              ('较早记录', 18),
              ('最近过去记录', 29),
              ('中间记录', 24),
            ]) {
              await db.add(
                DateEntry(
                  title: title,
                  targetDate: DateTime.utc(2026, 11, day),
                ),
              );
            }
          },
        );
        final retry = find.text('读取失败，重试');
        expect(retry, findsOneWidget);
        await screenshot('D01-15-android-date-read-error');
        await _press(tester, retry);
        final past = find.text('已过去 · 3');
        for (var i = 0; i < 15 && past.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(past, findsOneWidget);
        expect(repository.reads, 2);
        expect(find.text('即将到来'), findsNothing);
        expect(find.text('最近的日期'), findsNothing);
        expect(find.text('还没有日期条目'), findsNothing);
        expect(find.text('最近过去记录'), findsNothing);
        await _press(tester, past);
        final offsets = [
          for (final title in ['最近过去记录', '中间记录', '较早记录'])
            tester.getTopLeft(find.widgetWithText(ListTile, title)).dy,
        ];
        expect(offsets, orderedEquals([...offsets]..sort()));
        expect(offsets.toSet(), hasLength(3));
        await screenshot('D01-14-android-all-past');
        await _press(tester, past);
        expect(find.text('最近过去记录'), findsNothing);
      },
      skip: const bool.fromEnvironment('REMEMBER_DATE_LIST_ORDER_ONLY'),
    );
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_CAPTURE_DATE_DETAIL_ONLY')) {
    testWidgets('Android 公农历生日信息与普通日期详情', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final db = await open(
        tester,
        'date-detail',
        seed: (db) async {
          await db.add(
            DateEntry(
              title: '公历生日验收',
              type: DateEntryType.birthday,
              targetDate: DateTime.utc(1990, 1, 26),
            ),
          );
          await db.add(
            DateEntry.lunar(
              title: '农历生日验收',
              type: DateEntryType.birthday,
              originalDate: LunarDate(year: 1985, month: 1, day: 1),
            ),
          );
          await db.add(
            DateEntry(title: '普通日期验收', targetDate: DateTime.utc(2026, 12, 20)),
          );
        },
      );
      await _press(tester, find.text('生日'));
      await _press(tester, find.widgetWithText(ListTile, '公历生日验收'));
      expect(find.text('日期详情'), findsOneWidget);
      expect(find.text('37 岁'), findsOneWidget);
      expect(find.text('蛇'), findsOneWidget);
      expect(find.text('水瓶座'), findsOneWidget);
      await screenshot('P06-android-birthday-gregorian');
      await _press(tester, find.byType(BackButton));
      expect(find.widgetWithText(ListTile, '普通日期验收'), findsNothing);

      await _press(tester, find.widgetWithText(ListTile, '农历生日验收'));
      expect(find.text('42 岁'), findsOneWidget);
      expect(find.text('牛'), findsOneWidget);
      expect(find.text('双鱼座'), findsOneWidget);
      await screenshot('P06-android-birthday-lunar');
      await _press(tester, find.text('编辑'));
      final title = find.byType(TextFormField);
      expect(tester.widget<TextFormField>(title).controller?.text, '农历生日验收');
      await tester.enterText(title, '不应写入的日期草稿');
      await _press(tester, find.text('取消'));
      expect(
        (await db.read()).any((entry) => entry.title == '不应写入的日期草稿'),
        isFalse,
      );
      await _press(tester, find.byType(BackButton));

      await _press(tester, find.text('一次性'));
      await _press(tester, find.widgetWithText(ListTile, '普通日期验收'));
      expect(find.text('目标日年龄'), findsNothing);
      expect(find.text('生肖'), findsNothing);
      expect(find.text('星座'), findsNothing);
      await screenshot('P06-android-date-detail-one-time');
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_CAPTURE_DATE_PICKERS_ONLY')) {
    testWidgets('Android 公历跨年、滚轮恢复与农历选择状态', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final db = await open(tester, 'date-pickers');
      await _press(tester, find.byTooltip('添加日期'));
      await _press(tester, find.text('生日'));
      await tester.enterText(find.byType(TextFormField), '模拟器日期草稿');
      await _press(tester, find.text('历法'));
      await screenshot('P14-android-calendar-type');
      Finder inSheet(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );
      await _press(tester, inSheet('取消'));
      expect(find.text('模拟器日期草稿'), findsOneWidget);

      await _press(tester, find.text('目标日期'));
      final month = find.byKey(const ValueKey('remember-calendar-month'));
      final calendarContext = tester.element(month);
      final locale = MaterialLocalizations.of(calendarContext);
      await _press(tester, inSheet('回到今天'));
      expect(
        tester.widget<Text>(month).data,
        locale.formatMonthYear(DateTime(2026, 12)),
      );
      await screenshot('P11-android-gregorian-calendar');
      await _press(tester, find.byTooltip(locale.nextMonthTooltip));
      expect(
        tester.widget<Text>(month).data,
        locale.formatMonthYear(DateTime(2027)),
      );
      await _press(tester, find.byTooltip(locale.previousMonthTooltip));
      expect(
        tester.widget<Text>(month).data,
        locale.formatMonthYear(DateTime(2026, 12)),
      );
      await _press(tester, inSheet('滚轮'));
      final wheels = find.byType(DateWheel);
      final dayPicker = find.byType(CupertinoPicker).last;
      expect(tester.widget<DateWheel>(wheels.last).value, 1);
      await tester.drag(dayPicker, const Offset(0, -114));
      await tester.pumpAndSettle();
      final selectedDay = tester.widget<DateWheel>(wheels.last).value;
      expect(selectedDay, greaterThan(1));
      await screenshot('P12-android-gregorian-wheel');
      await _press(tester, inSheet('日历'));
      await _press(tester, inSheet('滚轮'));
      expect(tester.widget<DateWheel>(wheels.last).value, selectedDay);
      await _press(tester, inSheet('取消'));
      final targetTile = find.widgetWithText(ListTile, '目标日期');
      expect(
        find.descendant(
          of: targetTile,
          matching: find.text(locale.formatFullDate(DateTime(2026, 12, 1))),
        ),
        findsOneWidget,
      );

      await _press(tester, find.text('历法'));
      await _press(tester, inSheet('农历'));
      expect(find.text('模拟器日期草稿'), findsOneWidget);
      await screenshot('P15-android-date-lunar-form');
      await _press(tester, find.text('农历日期'));
      expect(find.byType(DateWheel), findsNWidgets(3));
      await screenshot('P16-android-lunar-wheel');
      await _press(tester, inSheet('取消'));
      await _press(tester, find.text('取消'));
      expect(await db.read(), isEmpty);
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_PHOTO_HIDDEN_SOURCE_ONLY')) {
    testWidgets('Android 原照片滚出视口后全屏以淡出返回', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final itemName = List.filled(15, '全屏返回夹具用于验证物品详情滚到较下方时的原图返回。').join();
      await open(
        tester,
        'photo-hidden-source',
        seed: (db) async {
          await db.addItem(
            ItemDraft(
              name: itemName,
              purchasedOn: DateTime.utc(2026, 11, 20),
              expiry: ItemExpiry.direct(DateTime.utc(2026, 12, 10)),
              photos: [
                await _samplePng(const Color(0xffdbc6a5)),
                await _samplePng(const Color(0xff968d85), markers: true),
              ],
            ),
          );
        },
      );
      await _press(tester, find.widgetWithText(NavigationDestination, '物品'));
      final card = find
          .ancestor(of: find.text(itemName), matching: find.byType(InkWell))
          .first;
      await tester.tapAt(tester.getTopLeft(card) + const Offset(45, 45));
      await tester.pumpAndSettle();
      await _press(tester, find.byTooltip('下一张照片'));
      final page = find.byType(PageView);
      final pageController = tester.widget<PageView>(page).controller!;
      final detailScrollable = find
          .ancestor(of: page, matching: find.byType(Scrollable))
          .first;
      final scroll = tester.state<ScrollableState>(detailScrollable).position;
      final source = find.byWidgetPredicate(
        (w) => w is Image && w.semanticLabel == '放大物品照片 2',
        skipOffstage: false,
      );
      final outsidePhoto = tester.getSize(source).height + 32;
      expect(scroll.maxScrollExtent, greaterThan(outsidePhoto));
      await _press(tester, source);
      final title = find.text('物品照片 2', skipOffstage: false);
      final route = ModalRoute.of(tester.element(title))!;
      final mode = find.ancestor(of: title, matching: find.byType(HeroMode));
      expect(tester.widget<HeroMode>(mode).enabled, isTrue);
      final photoView = find.byType(InteractiveViewer);

      // Reproduce a scroll offset change in the covered detail page while
      // its original image remains mounted in the viewport cache.
      scroll.jumpTo(outsidePhoto);
      await tester.pumpAndSettle();
      expect(source, findsOneWidget);
      final retainedViewport = find
          .ancestor(
            of: source,
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              skipOffstage: false,
            ),
          )
          .first;
      final originalRect = tester.getRect(source);
      final clipRect = tester.getRect(retainedViewport);
      expect(originalRect.bottom, lessThanOrEqualTo(clipRect.top));

      final originalSpeed = timeDilation;
      timeDilation = 5;
      try {
        final stamp = Stopwatch()..start();
        debugPrint(
          'M16_HIDDEN source-bottom=${originalRect.bottom} clip-top=${clipRect.top}',
        );
        await screenshot('M16-hidden-source-fullscreen');
        await tester.tap(find.byType(BackButton).hitTestable());
        await tester.pump(const Duration(milliseconds: 250));
        final transform = find
            .ancestor(
              of: title,
              matching: find.byKey(const ValueKey('remember-route-motion')),
            )
            .first;
        Transform transition() => tester.widget<Transform>(transform);
        double opacity() => (transition().child! as Opacity).opacity;
        for (var i = 0; i < 12 && opacity() > .85; i++) {
          await tester.pump(const Duration(milliseconds: 125));
        }
        expect(tester.widget<HeroMode>(mode).enabled, isFalse);
        expect(transition().transform.getTranslation().y, 0);
        expect(opacity(), inExclusiveRange(.05, .90));
        expect(photoView, findsOneWidget);
        expect(route.animation!.status, AnimationStatus.reverse);
        debugPrint(
          'M16_HIDDEN fade opacity=${opacity()} offset=0 t=${stamp.elapsedMilliseconds}ms',
        );
        await screenshot('M16-hidden-source-fade');
        await tester.pumpAndSettle();
        expect(find.text('物品详情'), findsOneWidget);
        expect(pageController.page, closeTo(1, .001));
        await screenshot('M16-hidden-source-returned');
      } finally {
        timeDilation = originalSpeed;
      }

      await tester.pumpAndSettle();
      if (scroll.pixels != 0) scroll.jumpTo(0);
      await tester.pumpAndSettle();
      await _press(tester, source);
      expect(tester.widget<HeroMode>(mode).enabled, isTrue);
      await _press(tester, find.byType(BackButton).hitTestable());
      expect(pageController.page, closeTo(1, .001));
      expect(tester.takeException(), isNull);
    });
    return;
  }

  const photoViewport = bool.fromEnvironment(
    'REMEMBER_CAPTURE_PHOTO_VIEWPORT_ONLY',
  );
  const photoMotion =
      photoViewport ||
      bool.fromEnvironment('REMEMBER_CAPTURE_PHOTO_MOTION_ONLY');
  const reducedMotion = bool.fromEnvironment('REMEMBER_EXPECT_REDUCED_MOTION');
  if (photoMotion ||
      reducedMotion ||
      const bool.fromEnvironment('REMEMBER_CAPTURE_ITEM_STATES_ONLY')) {
    testWidgets(
      reducedMotion
          ? 'Android 系统减少动态下的主题、筛选与照片'
          : photoMotion
          ? 'Android 照片拖动取消、Hero 往返与双指缩放'
          : 'Android 物品列表、轮播原图、到期和照片来源',
      (tester) async {
        if (capture && Platform.isAndroid) {
          await binding.convertFlutterSurfaceToImage();
        }
        final db = await open(
          tester,
          'items-supplemental',
          seed: (db) async {
            await db.addItem(
              ItemDraft(
                name: '测试茶具',
                purchasedOn: DateTime.utc(2026, 11, 20),
                photos: [
                  await _samplePng(
                    const Color(0xffdbc6a5),
                    markers: photoMotion,
                  ),
                  await _samplePng(
                    const Color(0xff968d85),
                    markers: photoMotion,
                  ),
                ],
              ),
            );
            await db.addItem(
              ItemDraft(
                name: '测试点心',
                expiry: ItemExpiry.calculated(
                  ShelfLife(
                    producedOn: DateTime.utc(2026, 11, 30),
                    amount: 1,
                    unit: ShelfLifeUnit.months,
                  ),
                ),
              ),
            );
            if (photoMotion) {
              await db.addItem(
                ItemDraft(
                  name: '测试单张照片',
                  photos: [await _samplePng(const Color(0xffdbc6a5))],
                ),
              );
            }
          },
        );
        if (reducedMotion) {
          await _checkReducedMotion(tester, screenshot);
          return;
        }
        await _press(tester, find.widgetWithText(NavigationDestination, '物品'));
        if (photoMotion) {
          await _press(tester, find.text('测试茶具'));
          await _capturePhotoMotion(
            tester,
            screenshot,
            touchPaging: !photoViewport,
          );
          if (photoViewport) return;
          await _press(tester, find.byType(BackButton));
          await _press(tester, find.text('测试单张照片'));
          expect(find.byType(PageView), findsOneWidget);
          expect(find.byTooltip('上一张照片'), findsNothing);
          expect(find.byTooltip('下一张照片'), findsNothing);
          expect(find.byTooltip('查看照片 1'), findsNothing);
          return;
        }
        await _press(tester, find.byTooltip('切换到列表'));
        expect(find.byTooltip('切换到网格'), findsOneWidget);
        expect(
          UiPreferences.fromValues(await db.readUiPreferences()).itemGrid,
          isFalse,
        );
        await screenshot('P19-android-items-list');
        await _press(tester, find.text('测试茶具'));
        expect(find.text('11 天'), findsOneWidget);
        final page = find.byType(PageView);
        expect(tester.getSize(page).aspectRatio, closeTo(4 / 3, .01));
        await screenshot('P20-android-item-purchased');
        await _press(tester, find.byTooltip('下一张照片'));
        expect(find.byKey(const ValueKey('current-photo-2')), findsOneWidget);
        expect(find.byTooltip('下一张照片'), findsNothing);
        await screenshot('P21-android-item-second-photo');
        final photo = find.byWidgetPredicate(
          (widget) => widget is Image && widget.semanticLabel == '放大物品照片 2',
        );
        await _press(tester, photo);
        expect(find.text('物品照片 2'), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);
        await screenshot('P22-android-item-photo-fullscreen');
        await _press(tester, find.byType(BackButton));
        expect(find.byKey(const ValueKey('current-photo-2')), findsOneWidget);
        await _press(tester, find.byType(BackButton));

        await _press(tester, find.text('测试点心'));
        expect(find.byType(PageView), findsNothing);
        expect(find.text('保质期 1 月'), findsOneWidget);
        expect(find.text('29 天'), findsOneWidget);
        await screenshot('P23-android-item-expiry');
        await _press(tester, find.text('设置到期日'));
        await screenshot('P25-android-item-expiry-calculated');
        await _press(tester, find.text('直接设置'));
        await screenshot('P24-android-item-expiry-direct');
        await _press(tester, find.text('取消'));
        expect(
          (await db.readItems())
              .firstWhere((item) => item.name == '测试点心')
              .expiry
              ?.shelfLife
              ?.amount,
          1,
        );
        await _press(tester, find.byType(BackButton));
        await _press(tester, find.byTooltip('添加物品'));
        await _press(tester, find.text('添加照片'));
        expect(find.byType(BottomSheet), findsOneWidget);
        await screenshot('P27-android-item-photo-source');
        await _press(
          tester,
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('取消'),
          ),
        );
        expect(find.byType(BottomSheet), findsNothing);
      },
    );
    return;
  }

  testWidgets('Android 日期真实空页、搜索、过期展开与排序', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    final db = await open(tester, 'dates-states');
    expect(await db.read(), isEmpty);
    expect(find.text('还没有日期条目'), findsOneWidget);
    expect(find.widgetWithText(NavigationDestination, '日期'), findsOneWidget);
    await screenshot('P48-android-empty-dates');

    await db.add(
      DateEntry(title: '项目验收日期', targetDate: DateTime.utc(2026, 12, 7)),
    );
    await db.add(
      DateEntry(title: '已完成的日期', targetDate: DateTime.utc(2026, 11, 29)),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: db,
        timeZones: db,
        now: () => DateTime.utc(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    await _press(tester, find.byTooltip('搜索日期'));
    final field = find.byType(TextField);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await tester.enterText(field, '不存在的结果');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的日期'), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await screenshot('P02-android-date-search-empty');
    await _press(tester, find.byTooltip('关闭搜索').first);
    expect(field, findsNothing);
    final past = find.text('已过去 · 1');
    expect(find.text('已完成的日期'), findsNothing);
    await _press(tester, past);
    expect(find.text('已完成的日期'), findsOneWidget);
    await screenshot('P04-android-past-dates');
    await _press(tester, past);
    expect(find.text('已完成的日期'), findsNothing);
    await _press(tester, find.text('排序'));
    expect(find.byType(BottomSheet), findsOneWidget);
    await screenshot('P03-android-date-sort');
    await _press(tester, find.text('取消'));
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('Android 空物品和设置页面补充状态', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    final db = await open(tester, 'settings-states');
    final items = find.widgetWithText(NavigationDestination, '物品');
    final settings = find.widgetWithText(NavigationDestination, '设置');
    await _press(tester, items);
    expect(find.text('还没有物品记录'), findsOneWidget);
    expect(await db.readItems(), isEmpty);
    await screenshot('P49-android-empty-items');

    await _press(tester, settings);
    await _press(tester, find.text('应用时区'));
    expect(find.byType(BottomSheet), findsOneWidget);
    await screenshot('P39-android-timezone-sheet');
    await _press(tester, find.text('取消'));
    await _press(tester, find.text('到期预警'));
    final field = find.byType(TextFormField);
    expect(tester.widget<TextFormField>(field).controller?.text, '7');
    await screenshot('P40-android-warning-sheet');
    for (final invalid in ['0', '366']) {
      await tester.enterText(field, invalid);
      await _press(tester, find.text('完成'));
      expect(find.text('请输入 1–365 之间的天数'), findsOneWidget);
    }
    await tester.enterText(field, '365');
    await _press(tester, find.text('完成'));
    expect(find.text('365 天'), findsOneWidget);
    final saved = UiPreferences.fromValues(await db.readUiPreferences());
    expect(saved.expiryWarningDays, 365);
    await _press(tester, find.text('到期预警'));
    await tester.enterText(field, '1');
    await _press(tester, find.text('取消'));
    expect(find.text('365 天'), findsOneWidget);
    await _press(tester, find.text('到期预警'));
    await tester.enterText(field, '1');
    await _press(tester, find.text('完成'));
    expect(find.text('1 天'), findsOneWidget);

    await _press(tester, find.text('设备身份保护'));
    expect(find.text('私人记录，设备保护'), findsOneWidget);
    await screenshot('P45-android-device-security');
    await _press(tester, find.byType(BackButton));
    await _press(tester, find.text('关于莫忘'));
    expect(find.textContaining('版本 0.1.0'), findsOneWidget);
    await screenshot('P46-android-about');
    await _press(tester, find.byType(BackButton));
    await _press(tester, find.text('启动画面预览'));
    expect(find.text('Remember'), findsOneWidget);
    await screenshot('P47-android-launch-preview');
  });
}

Future<void> _checkReducedMotion(
  WidgetTester tester,
  Future<void> Function(String) screenshot,
) async {
  final dates = find.widgetWithText(NavigationDestination, '日期');
  expect(MediaQuery.disableAnimationsOf(tester.element(dates)), isTrue);
  expect(
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeAnimationDuration,
    Duration.zero,
  );
  await _press(tester, find.widgetWithText(NavigationDestination, '设置'));
  await _press(tester, find.text('应用外观'));
  final sheet = find.byType(BottomSheet);
  expect(
    ModalRoute.of(tester.element(sheet))!.transitionDuration,
    Duration.zero,
  );
  await _press(tester, find.text('深色'));
  final settings = find.text('应用外观');
  expect(Theme.of(tester.element(settings)).brightness, Brightness.dark);
  await screenshot('M23-android-dark-reduced');

  await _press(tester, find.widgetWithText(NavigationDestination, '物品'));
  await _press(tester, find.text('已过期'));
  expect(find.text('没有符合条件的物品'), findsOneWidget);
  expect(find.byType(SliverOpacity), findsNothing);
  await _press(tester, find.text('全部'));
  await _press(tester, find.text('测试茶具'));
  final controller = tester.widget<PageView>(find.byType(PageView)).controller!;
  await tester.tap(find.byTooltip('下一张照片'));
  await tester.pump();
  expect(controller.page, closeTo(1, .001));
  final photo = find.byWidgetPredicate(
    (widget) => widget is Image && widget.semanticLabel == '放大物品照片 2',
  );
  await _press(tester, photo);
  final viewer = find.byType(InteractiveViewer);
  expect(
    ModalRoute.of(tester.element(viewer))!.transitionDuration,
    Duration.zero,
  );
  final heroMode = find
      .ancestor(of: viewer, matching: find.byType(HeroMode))
      .first;
  expect(tester.widget<HeroMode>(heroMode).enabled, isFalse);
  await screenshot('M23-android-photo-reduced');
  await _press(tester, find.byType(BackButton));
  expect(controller.page, closeTo(1, .001));
  debugPrint('UI_MOTION M23 platform flag=true theme=0 sheet=0 photo=0 page=1');
}

Future<void> _capturePhotoMotion(
  WidgetTester tester,
  Future<void> Function(String) screenshot, {
  required bool touchPaging,
}) async {
  final speed = timeDilation;
  timeDilation = 4;
  try {
    final page = find.byType(PageView);
    final controller = tester.widget<PageView>(page).controller!;
    final width = tester.getSize(page).width;
    final center = tester.getCenter(page);
    expect(find.byTooltip('上一张照片'), findsNothing);
    if (touchPaging) {
      final cancelled = await tester.startGesture(center);
      await cancelled.moveBy(const Offset(-24, 0));
      await cancelled.moveBy(Offset(-width * .32, 0));
      await tester.pump(const Duration(milliseconds: 50));
      final partial = controller.page!;
      expect(partial, allOf(greaterThan(.1), lessThan(.5)));
      await screenshot('M15-photo-drag-partial');
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(controller.page, closeTo(0, .001));
      await screenshot('M15-photo-drag-cancelled');

      final drag = await tester.startGesture(center);
      for (var step = 0; step < 5; step++) {
        await drag.moveBy(Offset(-width * .15, 0));
        await tester.pump(const Duration(milliseconds: 30));
      }
      final committed = controller.page!;
      expect(committed, allOf(greaterThan(.5), lessThan(1)));
      await screenshot('M15-photo-drag-over-half');
      await drag.up();
      await tester.pumpAndSettle();
      debugPrint('UI_MOTION M15 $partial -> 0, $committed -> 1');
    } else {
      await _press(tester, find.byTooltip('下一张照片'));
    }
    expect(controller.page, closeTo(1, .001));
    expect(find.byKey(const ValueKey('current-photo-2')), findsOneWidget);

    final photo = find.byWidgetPredicate(
      (widget) => widget is Image && widget.semanticLabel == '放大物品照片 2',
    );
    await screenshot('M16-hero-origin');
    await tester.ensureVisible(photo);
    await tester.tap(photo);
    final title = find.text('物品照片 2', skipOffstage: false);
    for (var i = 0; i < 6 && title.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 24));
    }
    expect(title, findsOneWidget);
    final route = ModalRoute.of(tester.element(title))!;
    expect(route.transitionDuration, const Duration(milliseconds: 320));
    await tester.pump(const Duration(milliseconds: 145));
    final entering = route.animation!.value;
    expect(entering, allOf(greaterThan(0), lessThan(1)));
    await screenshot('M16-hero-entering');
    await tester.pumpAndSettle();
    await screenshot('M16-hero-fullscreen');
    final viewer = find.byType(InteractiveViewer);
    expect(
      tester.getSize(viewer).height,
      greaterThan(tester.getSize(viewer).width),
    );
    final transform = find
        .descendant(of: viewer, matching: find.byType(Transform))
        .first;
    final pinchCenter = tester.getCenter(viewer);
    final left = await tester.startGesture(pinchCenter - const Offset(24, 0));
    final right = await tester.startGesture(pinchCenter + const Offset(24, 0));
    for (var step = 0; step < 5; step++) {
      await left.moveBy(const Offset(-12, 0));
      await right.moveBy(const Offset(12, 0));
      await tester.pump(const Duration(milliseconds: 30));
    }
    final zoomed = tester.widget<Transform>(transform).transform;
    expect(zoomed.getMaxScaleOnAxis(), greaterThan(1.3));
    await screenshot('M16-photo-pinched');
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    final beforePan = tester
        .widget<Transform>(transform)
        .transform
        .getTranslation()
        .x;
    await tester.drag(viewer, const Offset(55, 0));
    await tester.pumpAndSettle();
    final afterPan = tester
        .widget<Transform>(transform)
        .transform
        .getTranslation()
        .x;
    expect(afterPan, isNot(closeTo(beforePan, 1)));
    await screenshot('M16-photo-panned');

    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 145));
    final exiting = route.animation!.value;
    expect(exiting, allOf(greaterThan(0), lessThan(1)));
    await screenshot('M16-hero-exiting');
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(1, .001));
    expect(find.byKey(const ValueKey('current-photo-2')), findsOneWidget);
    await screenshot('M16-hero-returned');
    debugPrint(
      'UI_MOTION M16 enter=$entering exit=$exiting zoom=${zoomed.getMaxScaleOnAxis()} '
      'pan=$beforePan -> $afterPan',
    );
  } finally {
    timeDilation = speed;
  }
}

Future<Uint8List> _samplePng(Color color, {bool markers = false}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(color, BlendMode.src);
  if (markers) {
    final paint = Paint()..color = const Color(0xfff6f1e8);
    canvas.drawRect(const Rect.fromLTWH(18, 20, 60, 42), paint);
    canvas.drawCircle(const Offset(184, 133), 20, paint);
    canvas.drawRect(const Rect.fromLTWH(262, 190, 36, 26), paint);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(320, 240);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

class _FailFirstDateRead implements DateEntries {
  _FailFirstDateRead(this.source);

  final DateEntries source;
  int reads = 0;

  @override
  Future<List<DateEntry>> read() async {
    if (reads++ == 0) throw StateError('QA: first data read failed');
    return source.read();
  }

  @override
  Future<void> add(DateEntry entry) => source.add(entry);
}

class _DelayedFirstDateWrite implements DateEntries {
  _DelayedFirstDateWrite(this.source, this.firstWrite);

  final DateEntries source;
  final Future<void> firstWrite;
  int attempts = 0;

  @override
  Future<List<DateEntry>> read() => source.read();

  @override
  Future<void> add(DateEntry entry) {
    if (attempts++ == 0) return firstWrite;
    return source.add(entry);
  }
}

class _DelayedTimeZoneRead implements AppTimeZoneStore {
  _DelayedTimeZoneRead(this.source);

  final AppTimeZoneStore source;
  final first = Completer<AppTimeZone>();
  int reads = 0;

  @override
  Future<AppTimeZone> readTimeZone() =>
      reads++ == 0 ? first.future : source.readTimeZone();

  @override
  Future<void> writeTimeZone(AppTimeZone timeZone) =>
      source.writeTimeZone(timeZone);
}

class _DelayedItemsRead implements ItemEntries {
  _DelayedItemsRead(this.source);

  final ItemEntries source;
  final first = Completer<List<ItemEntry>>();
  int reads = 0;

  @override
  Future<List<ItemEntry>> readItems() =>
      reads++ == 0 ? first.future : source.readItems();

  @override
  Future<void> addItem(ItemDraft item) => source.addItem(item);

  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) =>
      source.readItemPhotos(itemId);

  @override
  Future<void> updateItemExpiry(int itemId, ItemExpiry? expiry) =>
      source.updateItemExpiry(itemId, expiry);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
