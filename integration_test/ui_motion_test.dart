import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/date_picker_sheet.dart';
import 'package:remember/dates/date_share_page.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:flutter/services.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const savedPinsRun = String.fromEnvironment('REMEMBER_PINS_RESTART_RUN');
  if (savedPinsRun.isNotEmpty) {
    _testSavedPinsAfterRestart(binding, run: savedPinsRun, capture: capture);
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_SHARE_MOTION_ONLY')) {
    _testShareMotion(binding, capture: capture);
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_SHEET_DISMISSAL_ONLY')) {
    _testSheetDismissal(binding, capture: capture);
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_PINS_MOTION_ONLY')) {
    _testPinsMotion(binding, capture: capture);
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_PINS_GAP_ONLY')) {
    _testPinnedGap(binding, capture: capture);
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_REALTIME_RECORD')) {
    _testRealtimeMotion();
  }

  testWidgets('Android 导航滑块、外观弹层及主题有可观测中间态', (tester) async {
    final speed = timeDilation;
    timeDilation = 4;
    try {
      final fixture = _MotionFixture();
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }

      Future<void> shot(String name) async {
        if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
      }

      await tester.pumpWidget(
        MainApp(
          dateEntries: fixture,
          items: fixture,
          timeZones: fixture,
          initialPreferences: const UiPreferences(appearance: ThemeMode.light),
          now: () => DateTime.utc(2026, 11, 30),
        ),
      );
      await tester.pumpAndSettle();

      Finder tab(String label) =>
          find.widgetWithText(NavigationDestination, label);
      final pill = find.byKey(const ValueKey('remember-navigation-pill'));
      double pillX() => tester.getCenter(pill).dx;
      final initial = pillX();
      expect(
        tester
            .widget<AnimatedAlign>(
              find.byKey(const ValueKey('remember-navigation-alignment')),
            )
            .duration,
        const Duration(milliseconds: 300),
      );
      await shot('M02-nav-start');
      await tester.tap(tab('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final middle = pillX();
      await shot('M02-nav-intermediate');
      await tester.pumpAndSettle();
      final complete = pillX();
      debugPrint('UI_MOTION M02 center-x: $initial, $middle, $complete');
      expect(initial, lessThan(middle));
      expect(middle, lessThan(complete));
      await shot('M02-nav-end');

      await tester.tap(tab('物品'));
      await tester.pump(const Duration(milliseconds: 65));
      await tester.tap(tab('设置'));
      await tester.pumpAndSettle();
      expect(pillX(), closeTo(complete, 1));

      final appearance = find.text('应用外观');
      final header = find.text('偏好与数据');
      Color background() =>
          Theme.of(tester.element(header)).scaffoldBackgroundColor;
      final light = background();
      await tester.tap(appearance);
      await tester.pump();
      final sheet = find.byType(BottomSheet);
      final first = tester.getTopLeft(sheet).dy;
      await shot('M05-sheet-start');
      await tester.pump(const Duration(milliseconds: 130));
      final moved = tester.getTopLeft(sheet).dy;
      await shot('M05-sheet-intermediate');
      await tester.pumpAndSettle();
      final docked = tester.getTopLeft(sheet).dy;
      debugPrint('UI_MOTION M05 top-y: $first, $moved, $docked');
      expect(first, greaterThan(moved));
      expect(moved, greaterThan(docked));
      await shot('M05-sheet-end');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);

      await shot('M19-theme-start');
      await tester.tap(appearance);
      await tester.pumpAndSettle();
      timeDilation = 8;
      await tester.tap(find.text('深色'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      var mixed = background();
      for (var attempt = 0; attempt < 8 && mixed == light; attempt++) {
        await tester.pump(const Duration(milliseconds: 70));
        mixed = background();
      }
      await shot('M19-theme-intermediate');
      await tester.pumpAndSettle();
      final dark = background();
      debugPrint('UI_MOTION M19 background: $light, $mixed, $dark');
      expect(mixed, isNot(light));
      expect(mixed, isNot(dark));
      await shot('M19-theme-end');
      await tester.tap(appearance);
      await tester.pumpAndSettle();
      await tester.tap(find.text('浅色'));
      await tester.pumpAndSettle();
      expect(background(), light);

      await tester.tap(tab('日期'));
      await tester.pumpAndSettle();
      expect(pillX(), closeTo(initial, 1));
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      timeDilation = speed;
    }
  });
}

void _testShareMotion(
  IntegrationTestWidgetsFlutterBinding binding, {
  required bool capture,
}) {
  testWidgets('Android 分享标识过程帧与即时导出的 PNG', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> shot(String name) async {
      if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
    }

    final exported = <Uint8List>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(DateSharePage.channel, (call) async {
      expect(call.method, 'save');
      exported.add(call.arguments as Uint8List);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(DateSharePage.channel, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: rememberTheme(Brightness.light),
        home: DateSharePage(
          entry: DateEntry(
            title: '模拟器测试日期',
            targetDate: DateTime(2026, 12, 13),
          ),
          today: DateTime(2026, 11, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final speed = timeDilation;
    try {
      if (capture) timeDilation = 8;
      final brandToggle = find.text('显示莫忘标识');
      await tester.ensureVisible(brandToggle);
      final footer = find.text('记住每一个值得记住的日子');
      await shot('M21-brand-before');
      await tester.tap(brandToggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final opacity = find.ancestor(of: footer, matching: find.byType(Opacity));
      expect(
        tester.widget<Opacity>(opacity.first).opacity,
        allOf(greaterThan(0), lessThan(1)),
      );
      await shot('M21-brand-intermediate');
      await tester.pumpAndSettle();
      expect(footer, findsNothing);
      await shot('M21-brand-after');

      final export = find.text('保存图片');
      Future<void> save() async {
        final expected = exported.length + 1;
        await tester.tap(export);
        for (var i = 0; i < 60 && exported.length < expected; i++) {
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(exported.length, expected);
        await tester.pumpAndSettle();
      }

      await save();
      await tester.tap(brandToggle);
      await tester.pumpAndSettle();
      await tester.tap(brandToggle);
      await tester.pump();
      await save();
      expect(exported.last, orderedEquals(exported.first));
      final png = ByteData.sublistView(exported.last);
      expect([png.getUint32(16), png.getUint32(20)], [1080, 1080]);
      debugPrint(
        'UI_MOTION M21 immediate/stable PNG bytes: ${exported.last.length}',
      );
    } finally {
      timeDilation = speed;
    }
  });
}

void _testSheetDismissal(
  IntegrationTestWidgetsFlutterBinding binding, {
  required bool capture,
}) {
  testWidgets('Android 弹层拖动回弹、滚轮手势隔离和遮罩退出', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> shot(String name) async {
      if (!capture || !Platform.isAndroid) return;
      debugPrint('UI_MOTION capturing $name');
      final frame = binding.takeScreenshot(name);
      // The Android image reader needs a new Flutter frame even after the
      // wheel has settled and no other widgets are painting.
      await tester.pump(const Duration(milliseconds: 40));
      await frame.timeout(const Duration(seconds: 12));
    }

    final speed = timeDilation;
    timeDilation = 4;
    try {
      var opens = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: rememberTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => Align(
                alignment: Alignment.topCenter,
                child: SafeArea(
                  child: TextButton(
                    onPressed: () {
                      opens++;
                      pickGregorianDate(
                        context,
                        initialDate: DateTime(2026, 12, 1),
                        today: DateTime(2026, 12, 1),
                      );
                    },
                    child: const Text('打开测试月历'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final open = find.text('打开测试月历');
      await tester.tap(open);
      await tester.pumpAndSettle();
      final sheet = find.byKey(const ValueKey('remember-sheet-motion'));
      final handle = find.byKey(const ValueKey('remember-sheet-handle'));
      double travel() =>
          tester.widget<FractionalTranslation>(sheet).translation.dy;

      await tester.tap(find.text('滚轮'));
      await tester.pumpAndSettle();
      final wheel = find.byType(CupertinoPicker).last;
      final lastDay = find.byType(DateWheel).last;
      expect(tester.widget<DateWheel>(lastDay).value, 1);
      timeDilation = 1;
      await tester.drag(wheel, const Offset(0, -128));
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      expect(tester.widget<DateWheel>(lastDay).value, greaterThan(1));
      expect(travel(), 0);
      await shot('M06-sheet-wheel-isolated');
      timeDilation = 4;

      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(0, 24));
      await gesture.moveBy(const Offset(0, 52));
      await tester.pump(const Duration(milliseconds: 40));
      final dragged = travel();
      expect(dragged, allOf(greaterThan(0), lessThan(1 / 3)));
      await shot('M06-sheet-short-drag');
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(travel(), 0);
      await shot('M06-sheet-drag-cancelled');

      final outside = tester.getCenter(open);
      await shot('M05-sheet-barrier-before');
      await tester.tapAt(outside);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 115));
      final closing = travel();
      expect(closing, allOf(greaterThan(0), lessThan(1)));
      await tester.tapAt(outside);
      await shot('M05-sheet-barrier-closing');
      await tester.pumpAndSettle();
      expect(opens, 1);
      expect(find.byType(BottomSheet), findsNothing);
      await shot('M05-sheet-barrier-removed');
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(opens, 2);
      debugPrint(
        'UI_MOTION M05 barrier close=$closing; M06 short drag=$dragged -> 0',
      );
    } finally {
      timeDilation = speed;
    }
  });
}

void _testSavedPinsAfterRestart(
  IntegrationTestWidgetsFlutterBinding binding, {
  required String run,
  required bool capture,
}) {
  testWidgets('Android 应用新进程读取上次拖动的置顶顺序', (tester) async {
    expect(run, matches(RegExp(r'^\d+$')));
    final database = RememberDatabase(databaseName: 'remember-pins-qa-$run.db');
    final dates = await database.read();
    final idsByTitle = {for (final date in dates) date.title: date.id};
    final order = [
      for (var number = 2; number <= 10; number++) number,
      1,
      for (var number = 11; number <= 22; number++) number,
    ];
    final pins = await database.readDatePins();
    expect(idsByTitle, hasLength(order.length));
    expect(pins.manual, isTrue);
    expect(pins.ids, [for (final number in order) idsByTitle['模拟器置顶 $number']]);
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    await tester.pumpWidget(
      MainApp(
        dateEntries: database,
        items: database,
        timeZones: database,
        now: () => DateTime.utc(2026, 11, 30),
      ),
    );
    final first = find.widgetWithText(ListTile, '模拟器置顶 2');
    final second = find.widgetWithText(ListTile, '模拟器置顶 3');
    for (var i = 0; i < 60 && second.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
    expect(find.text('模拟器置顶 2  还有', findRichText: true), findsOneWidget);
    debugPrint('UI_MOTION M13 restarted pid=$pid run=$run order=${pins.ids}');
    if (capture && Platform.isAndroid) {
      await binding.takeScreenshot('M13-pins-restart');
    }
  });
}

void _testPinsMotion(
  IntegrationTestWidgetsFlutterBinding binding, {
  required bool capture,
}) {
  testWidgets('Android 长列表置顶拖拽滚动与真实数据库保存', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> shot(String name) async {
      if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
    }

    final database = RememberDatabase(
      databaseName:
          'remember-pins-qa-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    final ids = <int>[];
    for (var i = 1; i <= 22; i++) {
      ids.add(
        await database.createDate(
          DateEntry(title: '模拟器置顶 $i', targetDate: DateTime.utc(2026, 12, i)),
        ),
      );
    }
    await database.writeDatePins((ids: ids, manual: false));

    await tester.pumpWidget(
      MainApp(
        dateEntries: database,
        items: database,
        timeZones: database,
        now: () => DateTime.utc(2026, 11, 30),
      ),
    );
    final sort = find.text('排序置顶');
    for (var i = 0; i < 60 && sort.hitTestable().evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(sort);
    await tester.pumpAndSettle();
    final scrollView = find.byType(Scrollable).first;
    final scroll = tester.state<ScrollableState>(scrollView);
    scroll.position.jumpTo(160);
    await tester.pumpAndSettle();
    final before = scroll.position.pixels;
    final first = find.widgetWithText(ListTile, '模拟器置顶 1');
    final handle = find.descendant(
      of: find.ancestor(of: first, matching: find.byType(Stack)).first,
      matching: find.byIcon(Icons.drag_handle),
    );
    expect(handle.hitTestable(), findsOneWidget);
    final start = tester.getCenter(handle);
    final viewportBottom = tester.getBottomLeft(scrollView).dy;
    await shot('M13-pins-before');
    final drag = await tester.startGesture(start);
    await tester.pump();
    for (var i = 1; i <= 6; i++) {
      await drag.moveTo(
        Offset(start.dx, start.dy + (viewportBottom - start.dy - 4) * i / 6),
      );
      await tester.pump(const Duration(milliseconds: 35));
    }
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(scroll.position.pixels, greaterThan(before + 100));
    await shot('M13-pins-edge-scroll');
    await drag.up();
    await tester.pumpAndSettle();

    var persisted = await database.readDatePins();
    for (var i = 0; i < 40 && !persisted.manual; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      persisted = await database.readDatePins();
    }
    expect(persisted.manual, isTrue);
    expect(persisted.ids.indexOf(ids.first), greaterThan(1));
    expect(persisted.ids.toSet(), ids.toSet());
    debugPrint(
      'UI_MOTION M13 scroll from $before to ${scroll.position.pixels}; '
      'first pin saved at ${persisted.ids.indexOf(ids.first)}',
    );
    await shot('M13-pins-after');
  });
}

void _testPinnedGap(
  IntegrationTestWidgetsFlutterBinding binding, {
  required bool capture,
}) {
  const reduced = bool.fromEnvironment('REMEMBER_EXPECT_REDUCED_MOTION');
  testWidgets('Android 置顶拖动的相邻卡片让位', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    final db = RememberDatabase(
      databaseName:
          'remember-qa-pin-gap-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    final ids = <int>[];
    for (var i = 1; i <= 3; i++) {
      ids.add(
        await db.createDate(
          DateEntry(title: '置顶让位 $i', targetDate: DateTime.utc(2026, 12, i)),
        ),
      );
    }
    await db.writeDatePins((ids: ids, manual: false));
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: db,
        timeZones: db,
        now: () => DateTime.utc(2026, 11, 30),
      ),
    );
    final sort = find.text('排序置顶');
    for (var i = 0; i < 60 && sort.hitTestable().evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(sort);
    await tester.pumpAndSettle();
    Finder row(int index) => find.widgetWithText(ListTile, '置顶让位 $index');
    expect(MediaQuery.disableAnimationsOf(tester.element(row(2))), reduced);
    final handle = find.byIcon(Icons.drag_handle).first;
    final start = tester.getCenter(handle);
    final target = tester.getCenter(row(3)).dy + 16;
    final neighborHome = tester.getCenter(row(2)).dy;
    final extent = tester.getSize(row(1)).height;
    final clock = Stopwatch();
    Future<double> sample(String frame) async {
      final displacement = neighborHome - tester.getCenter(row(2)).dy;
      debugPrint(
        'M13_GAP $frame t=${clock.elapsedMilliseconds}ms y=$displacement',
      );
      if (capture && Platform.isAndroid) await binding.takeScreenshot(frame);
      return displacement;
    }

    final originalSpeed = timeDilation;
    if (!reduced) timeDilation = 8;
    try {
      final drag = await tester.startGesture(start);
      await tester.pump();
      clock.start();
      expect(await sample('M13-pins-gap-before'), closeTo(0, .5));
      await drag.moveTo(Offset(start.dx, target));
      await tester.pump();
      if (reduced) {
        await tester.pump(const Duration(milliseconds: 45));
        expect(await sample('M13-pins-gap-reduced'), closeTo(extent, 1));
        expect(
          find.ancestor(
            of: row(1),
            matching: find.byWidgetPredicate(
              (w) => w is Transform && w.transform.storage[0] > 1.001,
            ),
          ),
          findsNothing,
        );
      } else {
        await tester.pump(const Duration(milliseconds: 480));
        final middle = await sample('M13-pins-gap-middle');
        expect(middle, inExclusiveRange(.5, extent - .5));
        await tester.pump(const Duration(milliseconds: 2300));
        expect(await sample('M13-pins-gap-open'), closeTo(extent, 1));
        final lifted = find.ancestor(
          of: row(1),
          matching: find.byWidgetPredicate(
            (w) => w is Material && w.elevation > 0,
          ),
        );
        expect(tester.widget<Material>(lifted.first).elevation, closeTo(3, .1));
      }
      if (reduced) {
        await drag.up();
        await tester.pumpAndSettle();
        var persisted = await db.readDatePins();
        for (var i = 0; i < 40 && !persisted.manual; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          persisted = await db.readDatePins();
        }
        expect(persisted.ids, [ids[1], ids[0], ids[2]]);
        expect(persisted.manual, isTrue);
      } else {
        await drag.cancel();
        await tester.pumpAndSettle();
        expect(tester.getCenter(row(2)).dy, closeTo(neighborHome, .5));
        expect((await db.readDatePins()).ids, ids);
        expect(find.text('日期详情'), findsNothing);
      }
    } finally {
      timeDilation = originalSpeed;
    }
  });
}

void _testRealtimeMotion() {
  testWidgets('Android 正常速度操作链', (tester) async {
    final fixture = _MotionFixture(
      items: const [
        ItemEntry(id: 1, name: '相机'),
        ItemEntry(id: 2, name: '耳机'),
      ],
    );
    await tester.pumpWidget(
      MainApp(
        dateEntries: fixture,
        items: fixture,
        timeZones: fixture,
        initialPreferences: const UiPreferences(appearance: ThemeMode.light),
        now: () => DateTime.utc(2026, 11, 30),
      ),
    );
    await tester.pumpAndSettle();
    expect(timeDilation, 1);

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 430));
    }

    Finder tab(String name) => find.widgetWithText(NavigationDestination, name);
    Finder inSheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );

    debugPrint('REMEMBER_MOTION_RECORDING_READY');
    await tester.pump(const Duration(seconds: 3));

    await tap(find.byTooltip('添加日期'));
    expect(find.text('新建日期'), findsOneWidget);
    await tap(find.text('生日'));
    expect(find.text('历法'), findsOneWidget);
    await tap(find.text('历法'));
    await tap(inSheet('取消'));
    await tap(find.text('取消'));
    await tap(tab('物品'));
    await tap(find.byTooltip('切换到列表'));
    expect(find.byTooltip('切换到网格'), findsOneWidget);
    await tap(find.byTooltip('切换到网格'));
    await tap(tab('设置'));
    await tap(find.text('应用外观'));
    await tester.drag(
      find.byKey(const ValueKey('remember-sheet-handle')),
      const Offset(0, 210),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tap(find.text('应用外观'));
    await tap(inSheet('深色'));
    expect(
      Theme.of(tester.element(find.text('偏好与数据'))).brightness,
      Brightness.dark,
    );
    await tap(tab('日期'));
    await tester.pump(const Duration(seconds: 1));
    debugPrint('REMEMBER_MOTION_RECORDING_DONE');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _MotionFixture implements DateEntries, ItemEntries, AppTimeZoneStore {
  _MotionFixture({this.items = const []});

  final List<ItemEntry> items;

  @override
  Future<List<DateEntry>> read() async => [
    DateEntry(title: '音乐会', targetDate: DateTime.utc(2026, 12, 13)),
  ];

  @override
  Future<void> add(DateEntry entry) async {}

  @override
  Future<List<ItemEntry>> readItems() async => items;

  @override
  Future<void> addItem(ItemDraft item) async {}

  @override
  Future<void> updateItemExpiry(int itemId, _) async {}

  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) async => [];

  @override
  Future<AppTimeZone> readTimeZone() async => AppTimeZone.beijing;

  @override
  Future<void> writeTimeZone(AppTimeZone timeZone) async {}
}
