import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/backup/backup_exporter.dart';
import 'package:remember/backup/backup_importer.dart';
import 'package:remember/backup/backup_snapshot.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/date_picker_sheet.dart';
import 'package:remember/dates/date_share_page.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/items_page.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

void main() {
  testWidgets('设置和备份的六个全屏列表入口使用侧滑，底栏留在设置首页', (tester) async {
    tester.view.physicalSize = const Size(430, 1060);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = _MotionData();
    const database = RememberDatabase();
    const vault = CredentialVault(database);
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        backupExporter: const BackupExporter(
          source: BackupSource('unused.db'),
          vault: vault,
        ),
        backupImporter: const BackupImporter(
          databaseName: 'unused.db',
          vault: vault,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '设置'));
    await tester.pumpAndSettle();

    Future<void> open(String label, {required bool fromSettings}) async {
      await tester.tap(find.widgetWithText(ListTile, label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      final title = find.widgetWithText(AppBar, label);
      expect(
        ModalRoute.of(tester.element(title)),
        isA<RememberListDetailRoute>(),
      );
      final nav = find.byKey(const ValueKey('remember-navigation-visibility'));
      if (fromSettings) {
        expect(tester.widget<Opacity>(nav).opacity, 1);
        final position = find.byKey(
          const ValueKey('remember-navigation-position'),
        );
        expect(
          tester.widget<Transform>(position).transform.getTranslation().y,
          0,
        );
      } else {
        expect(nav, findsNothing);
      }
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }

    for (final label in ['设备身份保护', '关于莫忘', '启动画面预览']) {
      await open(label, fromSettings: true);
      await back();
    }
    await open('备份与恢复', fromSettings: true);
    for (final label in ['导出加密备份', '从备份恢复']) {
      await open(label, fromSettings: false);
      await back();
    }
    await back();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
  });

  testWidgets('日期新建页从图标位置展开并保持表单状态', (tester) async {
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    final add = find.byTooltip('添加日期');
    final origin = tester.getCenter(add);
    await tester.tap(add);
    await tester.pump();
    await tester.pump();
    final zoom = find.byKey(const ValueKey('remember-zoom-scale'));
    expect(zoom, findsOneWidget);
    final title = find.text('新建日期');
    final scaffold = find
        .ancestor(of: title, matching: find.byType(Scaffold))
        .first;
    expect((tester.getCenter(scaffold) - origin).distance, lessThan(2));
    final firstFrame = tester.getRect(title);
    final field = tester.element(find.byType(TextFormField));
    await tester.pumpAndSettle();
    expect(tester.getRect(title).width, greaterThan(firstFrame.width));
    expect(tester.element(find.byType(TextFormField)), same(field));
    await tester.enterText(find.byType(TextFormField), '临时日期');
    final route = ModalRoute.of(tester.element(title));
    expect(route, isA<RememberZoomRoute<DateEntry>>());
  });

  testWidgets('日期封面保持尺寸随列表滚动，吸顶搜索和添加在标题右侧', (tester) async {
    final data = _LongDateList();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    final cover = find.text('置顶 · 重点日期');
    final list = find.byType(CustomScrollView).hitTestable();
    expect(cover.hitTestable(), findsOneWidget);
    final card = find.ancestor(of: cover, matching: find.byType(InkWell)).first;
    final initial = tester.getRect(card);
    final scrollable = find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(75);
    await tester.pumpAndSettle();
    final shifted = tester.getRect(card);
    expect(shifted.size, initial.size);
    expect(shifted.top, closeTo(initial.top - 75, .01));
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(cover.hitTestable(), findsNothing);
    final add = find.byTooltip('新建日期');
    final search = find.byTooltip('搜索日期');
    final title = find.text('日期').hitTestable().first;
    final pinnedPosition = tester.getCenter(add);
    expect(
      tester.getCenter(title).dx,
      closeTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio / 2,
        .01,
      ),
    );
    expect(
      tester.getCenter(search).dx,
      greaterThan(tester.getCenter(title).dx),
    );
    expect(
      tester.getRect(add).left - tester.getRect(search).right,
      greaterThanOrEqualTo(6),
    );
    await tester.drag(list, const Offset(0, -210));
    await tester.pumpAndSettle();
    expect(tester.getCenter(add), pinnedPosition);
    position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(cover.hitTestable(), findsOneWidget);
  });

  testWidgets('日期大卡片和详情编辑仍使用全屏缩放', (tester) async {
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();

    for (final source in [
      find
          .ancestor(of: find.text('置顶 · 重点日期'), matching: find.byType(InkWell))
          .first,
    ]) {
      final origin = tester.getCenter(source);
      await tester.tap(source);
      await tester.pump();
      await tester.pump();
      final title = find.text('日期详情');
      final scaffold = find
          .ancestor(of: title, matching: find.byType(Scaffold))
          .first;
      expect((tester.getCenter(scaffold) - origin).distance, lessThan(2));
      await tester.pumpAndSettle();
      final detail = ModalRoute.of(tester.element(title));
      expect(detail, isA<RememberZoomRoute<bool>>());
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      expect(
        ModalRoute.of(tester.element(find.text('编辑日期'))),
        isA<RememberZoomRoute<DateEntry>>(),
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 270));
      expect((tester.getCenter(scaffold) - origin).distance, lessThan(48));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('日期列表详情双向侧滑，原列表随进度左移和变暗', (tester) async {
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.widgetWithText(ListTile, '日期甲');
    final initial = tester.getRect(row);
    final nav = find.byType(NavigationBar);
    final navOrigin = tester.getCenter(nav);
    final navOpacity = find.byKey(
      const ValueKey('remember-navigation-visibility'),
    );
    final navPosition = find.byKey(
      const ValueKey('remember-navigation-position'),
    );
    void expectNoIndependentTabMotion() {
      expect(tester.widget<Opacity>(navOpacity).opacity, 1);
      expect(
        tester.widget<Transform>(navPosition).transform.getTranslation().y,
        0,
      );
      final position = tester.getCenter(nav);
      expect(position.dy, closeTo(navOrigin.dy, .01));
      expect(position.dx, lessThan(navOrigin.dx));
    }

    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    final title = find.text('日期详情');
    expect(
      ModalRoute.of(tester.element(title)),
      isA<RememberListDetailRoute<bool>>(),
    );
    final detail = find.byKey(const ValueKey('remember-list-push-detail'));
    final previous = find.byKey(const ValueKey('remember-list-push-previous'));
    final scrim = find.byKey(const ValueKey('remember-list-push-scrim'));
    expect(
      tester.widget<FractionalTranslation>(detail).translation.dx,
      inExclusiveRange(0, 1),
    );
    expect(
      tester.widget<FractionalTranslation>(previous).translation.dx,
      inExclusiveRange(-.045, 0),
    );
    expect(tester.widget<ColoredBox>(scrim).color.a, inExclusiveRange(0, .12));
    expectNoIndependentTabMotion();
    await tester.pumpAndSettle();
    expect(
      tester.widget<FractionalTranslation>(detail).translation,
      Offset.zero,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final offset = tester.widget<FractionalTranslation>(detail).translation.dx;
    final darkness = tester.widget<ColoredBox>(scrim).color.a;
    expectNoIndependentTabMotion();
    await tester.pump(const Duration(milliseconds: 45));
    expect(
      tester.widget<FractionalTranslation>(detail).translation.dx,
      greaterThan(offset),
    );
    expect(tester.widget<ColoredBox>(scrim).color.a, lessThan(darkness));
    expectNoIndependentTabMotion();
    await tester.pumpAndSettle();
    expect(tester.getRect(row), initial);
    expect(tester.getCenter(nav), navOrigin);
    expect(scrim, findsNothing);
  });

  testWidgets('日期大卡片和物品网格返回时底栏在收尾阶段平滑升起', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    for (final (tab, source) in [
      ('日期', find.text('置顶 · 重点日期')),
      ('物品', find.text('相机')),
    ]) {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
      await tester.tap(source);
      await tester.pumpAndSettle();
      final back = find.byType(BackButton);
      expect(
        ModalRoute.of(tester.element(back)),
        isA<RememberZoomRoute<bool>>(),
      );
      await tester.tap(back);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 85));
      final opacity = find.byKey(
        const ValueKey('remember-navigation-visibility'),
      );
      final position = find.byKey(
        const ValueKey('remember-navigation-position'),
      );
      double alpha() => tester.widget<Opacity>(opacity).opacity;
      double height() =>
          tester.widget<Transform>(position).transform.getTranslation().y;
      expect(alpha(), 0);
      final start = height();
      expect(start, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 100));
      final middle = alpha();
      expect(middle, inExclusiveRange(0, 1));
      expect(height(), inExclusiveRange(0, start));
      await tester.pumpAndSettle();
      expect(alpha(), 1);
      expect(height(), 0);
    }
  });

  testWidgets('Android 返回手势移动和取消时保持当前页，提交才返回', (tester) async {
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '日期甲'));
    await tester.pumpAndSettle();
    final form = find.text('日期详情');
    final initial = tester.getRect(form);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final channel = SystemChannels.backGesture;
    Future<void> send(String method, [double? progress]) async {
      final arguments = progress == null
          ? null
          : {
              'progress': progress,
              'touchOffset': [24.0, 280.0],
              'swipeEdge': 0,
            };
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, arguments)),
        null,
      );
    }

    await send('startBackGesture', .05);
    await send('updateBackGestureProgress', .75);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getRect(form), initial);
    expect(find.byType(NavigationBar), findsNothing);
    await send('cancelBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('日期详情'), findsOneWidget);

    await send('startBackGesture', .02);
    await send('commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('日期详情'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('Android 密码框使用普通键盘、保留中文并可切换可见性', (tester) async {
    final controller = RememberPasswordController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _host(
        (_) => RememberPasswordField(
          label: '密码',
          controller: controller,
          enabled: true,
          validator: (_) => null,
          useRegularKeyboard: true,
        ),
      ),
    );
    final editable = find.byType(EditableText);
    await tester.enterText(editable, '测试密码');
    await tester.pump();
    final field = tester.widget<EditableText>(editable);
    expect(field.keyboardType, TextInputType.text);
    expect(field.enableIMEPersonalizedLearning, isFalse);
    final context = tester.element(editable);
    String rendered() => controller
        .buildTextSpan(context: context, withComposing: false)
        .toPlainText();
    expect(rendered(), '••••');
    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    expect(rendered(), '测试密码');
    await tester.tap(find.byTooltip('隐藏密码'));
    await tester.pump();
    expect(rendered(), '••••');
    expect(controller.text, '测试密码');
  });
  testWidgets('M02 导航图标选中时插值线宽与颜色', (tester) async {
    var index = 0;
    await tester.pumpWidget(
      _host(
        (_) => StatefulBuilder(
          builder: (context, setState) => RememberNavigation(
            index: index,
            onSelected: (value) => setState(() => index = value),
          ),
        ),
      ),
    );
    final box = find.widgetWithText(NavigationDestination, '物品');
    final icon = find.descendant(
      of: box,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.size == const Size.square(23),
      ),
    );
    final colors = Theme.of(tester.element(box)).colorScheme;
    final inactive = paints
      ..rrect(
        strokeWidth: (Paint()..strokeWidth = 1.65).strokeWidth,
        color: colors.onSurfaceVariant,
      );
    final active = paints..rrect(strokeWidth: 2, color: colors.onSurface);
    expect(icon, inactive);
    await tester.tap(box);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(icon, isNot(inactive));
    expect(icon, isNot(active));
    await tester.pumpAndSettle();
    expect(icon, active);
  });

  testWidgets('M01 页面入场在 270ms 内到位并支持返回', (tester) async {
    await tester.pumpWidget(
      _host(
        (context) => TextButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (context) => Scaffold(
                appBar: AppBar(title: const Text('详情')),
                body: const SizedBox.expand(),
              ),
            ),
          ),
          child: const Text('打开'),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pump();
    await tester.pump();
    final motion = find.ancestor(
      of: find.text('详情', skipOffstage: false),
      matching: find.byKey(
        const ValueKey('remember-route-motion'),
        skipOffstage: false,
      ),
    );
    double offset() =>
        tester.widget<Transform>(motion).transform.getTranslation().y;
    expect(offset(), 7);
    await tester.pump(const Duration(milliseconds: 135));
    expect(offset(), allOf(greaterThan(0), lessThan(7)));
    await tester.pump(const Duration(milliseconds: 135));
    expect(offset(), 0);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(offset(), allOf(greaterThan(0), lessThan(7)));
    await tester.pumpAndSettle();
    expect(find.text('详情'), findsNothing);
  });

  testWidgets('M05 遮罩先于弹层完成并反向移除', (tester) async {
    await tester.pumpWidget(_sheetHost());
    await tester.tap(find.text('打开弹层'));
    await tester.pump();
    final sheet = find.byKey(const ValueKey('remember-sheet-motion'));
    double position() =>
        tester.widget<FractionalTranslation>(sheet).translation.dy;
    double scrim() => tester
        .widget<AnimatedModalBarrier>(find.byType(AnimatedModalBarrier))
        .color
        .value!
        .a;
    expect(position(), 1);
    expect(scrim(), 0);
    await tester.pump(const Duration(milliseconds: 125));
    expect(position(), allOf(greaterThan(0), lessThan(1)));
    expect(scrim(), closeTo(.2, .01));
    await tester.pump(const Duration(milliseconds: 125));
    expect(scrim(), closeTo(.4, .01));
    expect(position(), greaterThan(0));
    await tester.pump(const Duration(milliseconds: 110));
    expect(position(), 0);

    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    expect(position(), allOf(greaterThan(0), lessThan(1)));
    expect(scrim(), closeTo(.192, .02));
    await tester.pump(const Duration(milliseconds: 150));
    expect(sheet, findsNothing);
    expect(find.byType(AnimatedModalBarrier), findsNothing);
  });

  testWidgets('M06 慢拖回弹、手势取消与大距离关闭', (tester) async {
    await tester.pumpWidget(_sheetHost());
    await tester.tap(find.text('打开弹层'));
    await tester.pumpAndSettle();
    final handle = find.byKey(const ValueKey('remember-sheet-handle'));
    final sheet = find.byKey(const ValueKey('remember-sheet-motion'));
    double offset() =>
        tester.widget<FractionalTranslation>(sheet).translation.dy;

    final short = await tester.startGesture(tester.getCenter(handle));
    await short.moveBy(const Offset(0, 55));
    await tester.pump(const Duration(milliseconds: 200));
    expect(offset(), allOf(greaterThan(0), lessThan(1 / 3)));
    await short.up();
    await tester.pumpAndSettle();
    expect(offset(), 0);

    final cancelled = await tester.startGesture(tester.getCenter(handle));
    await cancelled.moveBy(const Offset(0, 150));
    await tester.pump(const Duration(milliseconds: 200));
    expect(offset(), greaterThan(1 / 3));
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(offset(), 0);

    await tester.drag(find.text('示例弹层'), const Offset(0, 185));
    await tester.pumpAndSettle();
    expect(handle, findsNothing);
  });

  testWidgets('M06 内部滚动优先，滚动到边界也不会误关弹层', (tester) async {
    await tester.pumpWidget(
      _sheetHost(
        body: SizedBox(
          height: 220,
          child: ListView.builder(
            itemCount: 20,
            itemExtent: 46,
            itemBuilder: (_, index) => Center(child: Text('滚动项目 $index')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开弹层'));
    await tester.pumpAndSettle();
    final list = find.byType(ListView);
    await tester.drag(list, const Offset(0, 165));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.drag(list, const Offset(0, -165));
    await tester.pumpAndSettle();
    expect(find.text('滚动项目 5').hitTestable(), findsOneWidget);
    final sheet = find.byKey(const ValueKey('remember-sheet-motion'));
    expect(tester.widget<FractionalTranslation>(sheet).translation.dy, 0);
  });

  testWidgets('M08 分段选择立即更新高亮位置', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      _host(
        (_) => StatefulBuilder(
          builder: (context, update) => RememberSegments<int>(
            values: const {0: '一', 1: '二', 2: '三'},
            selected: selected,
            onSelect: (index) => update(() => selected = index),
          ),
        ),
      ),
    );
    final indicator = find.byKey(const ValueKey('remember-segment-indicator'));
    final initial = tester.getCenter(indicator).dx;
    await tester.tap(find.text('三'));
    await tester.pump();
    final destination = tester.getCenter(indicator).dx;
    expect(destination, greaterThan(initial));
    await tester.tap(find.text('一'));
    await tester.pump();
    expect(tester.getCenter(indicator).dx, closeTo(initial, 1));
  });

  testWidgets('M10 提示入场、停留、替换和退场', (tester) async {
    await tester.pumpWidget(
      _host(
        (context) => Column(
          children: [
            TextButton(
              onPressed: () => showRememberToast(context, '保存成功'),
              child: const Text('保存'),
            ),
            TextButton(
              onPressed: () => showRememberToast(context, '复制成功'),
              child: const Text('复制'),
            ),
          ],
        ),
      ),
    );
    final toast = find.byKey(const ValueKey('remember-toast-opacity'));
    double opacity() => tester.widget<Opacity>(toast).opacity;
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 125));
    expect(opacity(), allOf(greaterThan(0), lessThan(1)));
    await tester.pump(const Duration(milliseconds: 125));
    expect(opacity(), 1);
    await tester.tap(find.text('复制'));
    await tester.pump();
    expect(find.text('保存成功'), findsNothing);
    expect(find.text('复制成功'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 2100));
    expect(opacity(), 1);
    for (var i = 0; i < 16 && opacity() == 1; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(opacity(), allOf(greaterThan(0), lessThan(1)));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(toast, findsNothing);
  });

  testWidgets('M04 紧凑栏滚动超过 75dp 淡入，回顶反向消失', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      _host(
        (context) => CompactPage(
          title: '紧凑标题',
          child: ListView.builder(
            controller: scroll,
            itemCount: 50,
            itemExtent: 50,
            itemBuilder: (_, index) => Text('第 $index 行'),
          ),
        ),
      ),
    );
    final fade = find.ancestor(
      of: find.text('紧凑标题'),
      matching: find.byType(AnimatedOpacity),
    );
    double opacity() {
      final transition = find.descendant(
        of: fade,
        matching: find.byType(FadeTransition),
      );
      return tester.widget<FadeTransition>(transition).opacity.value;
    }

    scroll.jumpTo(74);
    await tester.pumpAndSettle();
    expect(opacity(), 0);
    scroll.jumpTo(76);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(), allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(opacity(), 0);
  });

  testWidgets('M07 圆形按钮按下缩小，移出和取消会恢复', (tester) async {
    await tester.pumpWidget(
      _host(
        (_) => Center(
          child: CircleAction(label: '操作', icon: Icons.add, onPressed: () {}),
        ),
      ),
    );
    final button = find.byTooltip('操作');
    final transform = find.ancestor(
      of: button,
      matching: find.byType(Transform),
    );
    double scale() =>
        tester.widget<Transform>(transform.first).transform.storage[0];
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(scale(), allOf(greaterThan(.97), lessThan(1)));
    await tester.pumpAndSettle();
    expect(scale(), closeTo(.97, .001));
    await gesture.moveBy(const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(scale(), 1);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(scale(), 1);
  });

  testWidgets('M08/M09 筛选结果与空状态过渡，快速切回保留物品', (tester) async {
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '生日'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final empty = find.text('没有符合条件的日期');
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '生日')).selected,
      isTrue,
    );
    expect(empty, findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '全部'));
    await tester.pumpAndSettle();
    expect(empty, findsNothing);
    await tester.scrollUntilVisible(
      find.text('日期乙'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('日期乙'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, '物品'));
    await tester.pumpAndSettle();
    final reads = Map.of(data.photoReads);
    await tester.tap(find.widgetWithText(ChoiceChip, '已过期'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final results = find.byType(SliverOpacity);
    expect(
      tester.widget<SliverOpacity>(results).opacity,
      allOf(greaterThan(.65), lessThan(1)),
    );
    expect(find.text('没有符合条件的物品'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '全部'));
    await tester.pumpAndSettle();
    expect(find.text('相机'), findsOneWidget);
    expect(data.photoReads, reads);
  });

  testWidgets('M14 物品切换时组高度连续变化并复用封面查询', (tester) async {
    final entries = _LayoutEntries();
    var grid = true;
    await tester.pumpWidget(
      _host(
        (_) => StatefulBuilder(
          builder: (context, update) => ItemsPage(
            entries: entries,
            today: DateTime(2026, 12, 1),
            pickPhotos: (_) async => [],
            grid: grid,
            onGridChanged: (value) => update(() => grid = value),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final group = find.byKey(const ValueKey(('item-layout', 1)));
    double height() => tester.getSize(group).height;
    final initial = height();
    await tester.tap(find.byTooltip('切换到列表'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    final middle = height();
    await tester.pumpAndSettle();
    final finalHeight = height();
    expect(middle, allOf(lessThan(initial), greaterThan(finalHeight)));
    expect(entries.photoReads, {1: 1, 2: 1});
    await tester.tap(find.byTooltip('切换到网格'));
    await tester.pumpAndSettle();
    expect(height(), initial);
  });

  testWidgets('M11 月历新旧月横移交接，闰日可保存', (tester) async {
    DateTime? selected;
    await tester.pumpWidget(
      _host(
        (context) => TextButton(
          onPressed: () async {
            selected = await pickGregorianDate(
              context,
              initialDate: DateTime(2024, 1, 15),
              today: DateTime(2024, 1, 15),
            );
          },
          child: const Text('选日期'),
        ),
      ),
    );
    await tester.tap(find.text('选日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next month'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final month = find.byKey(ValueKey(DateTime(2024, 2)));
    final slide = find.ancestor(
      of: month,
      matching: find.byType(SlideTransition),
    );
    final position = tester.widget<SlideTransition>(slide).position.value.dx;
    expect(position, allOf(greaterThan(0), lessThan(.11)));
    await tester.pumpAndSettle();
    expect(find.text('February 2024'), findsOneWidget);
    final leapDay = find.text('29');
    final highlight = find.ancestor(
      of: leapDay,
      matching: find.byType(AnimatedContainer),
    );
    expect(tester.getSize(highlight).width, 34);
    await tester.tap(leapDay);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(
      tester.getSize(highlight).width,
      allOf(greaterThan(34), lessThan(37)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(selected, DateTime.utc(2024, 2, 29));
  });

  testWidgets('M03 子页在途时底栏淡出且禁用，返回恢复日期选中', (tester) async {
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    final visibility = find.byKey(
      const ValueKey('remember-navigation-visibility'),
      skipOffstage: false,
    );
    double opacity() => tester.widget<Opacity>(visibility).opacity;
    expect(opacity(), 1);

    await tester.tap(find.byTooltip('添加日期'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacity(), allOf(greaterThan(0), lessThan(1)));
    final guarded = tester.widgetList<IgnorePointer>(
      find.ancestor(of: visibility, matching: find.byType(IgnorePointer)),
    );
    expect(guarded.any((entry) => entry.ignoring), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(opacity(), 1);
  });

  testWidgets('M12 快甩滚轮停止时吸附，中心数值和回调一致', (tester) async {
    var current = 5;
    await tester.pumpWidget(
      _host(
        (_) => StatefulBuilder(
          builder: (context, update) => Center(
            child: SizedBox(
              width: 128,
              child: DateWheel(
                label: '测试年份',
                first: 1,
                last: 30,
                value: current,
                suffix: '年',
                onChanged: (value) => update(() => current = value),
              ),
            ),
          ),
        ),
      ),
    );
    final picker = find.byType(CupertinoPicker);
    final controller = tester.widget<CupertinoPicker>(picker).scrollController!;
    await tester.fling(picker, const Offset(0, -110), 900);
    await tester.pumpAndSettle();
    expect(current, greaterThan(5));
    expect(controller.selectedItem + 1, current);
    expect(
      controller.offset,
      closeTo(
        controller.selectedItem *
            tester.widget<CupertinoPicker>(picker).itemExtent,
        .5,
      ),
    );
  });

  testWidgets('M12 开关轨道为 48×28，滑块连续移动 20dp', (tester) async {
    var switchValue = false;
    await tester.pumpWidget(
      _host(
        (_) => StatefulBuilder(
          builder: (context, setState) => RememberSwitchTile(
            title: const Text('动效开关'),
            value: switchValue,
            onChanged: (value) => setState(() => switchValue = value),
          ),
        ),
      ),
    );
    final track = find.byKey(const ValueKey('remember-switch-track'));
    final knob = find.descendant(
      of: track,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            (widget.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
    );
    expect(tester.getSize(track), const Size(48, 28));
    final start = tester.getCenter(knob).dx;
    await tester.tap(find.text('动效开关'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(
      tester.getCenter(knob).dx - start,
      allOf(greaterThan(0), lessThan(20)),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getCenter(knob).dx - start, closeTo(20, .01));
  });

  testWidgets('M10 偏好写入失败显示统一提示并保留当前外观', (tester) async {
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        savePreferences: (_) async => throw StateError('测试写入失败'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用外观'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(find.text('保存应用偏好失败，请重试'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('跟随系统'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pumpAndSettle();
  });

  testWidgets('M13 置顶拖动保存手动顺序并请求触觉反馈', (tester) async {
    tester.view.physicalSize = const Size(430, 1060);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = _MotionData();
    final feedback = <Object?>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') feedback.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.widgetWithText(ListTile, '日期甲');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final longPress = await tester.startGesture(tester.getCenter(row));
    await tester.pump(const Duration(milliseconds: 419));
    expect(feedback, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(feedback, isNotEmpty);
    await longPress.moveBy(const Offset(0, 105));
    await tester.pump(const Duration(milliseconds: 240));
    await longPress.cancel();
    await tester.pumpAndSettle();
    expect(data.pins.ids, [1, 2]);
    feedback.clear();
    await tester.tap(find.text('排序置顶'));
    await tester.pumpAndSettle();
    final handles = find.byType(ReorderableDragStartListener);
    expect(handles, findsNWidgets(2));
    await tester.ensureVisible(handles.first);
    await tester.pumpAndSettle();
    expect(handles.first.hitTestable(), findsOneWidget);
    expect(tester.widget<ReorderableDragStartListener>(handles.first).index, 0);
    final distance =
        tester.getCenter(handles.last).dy - tester.getCenter(handles.first).dy;
    final drag = await tester.startGesture(tester.getCenter(handles.first));
    await tester.pump();
    for (var step = 0; step < 12; step++) {
      await drag.moveBy(Offset(0, (distance + 70) / 12));
      await tester.pump(const Duration(milliseconds: 35));
    }
    expect(feedback, isNotEmpty, reason: '手柄应开始拖动');
    await drag.up();
    await tester.pumpAndSettle();
    expect(data.pins.ids, [2, 1]);
    expect(data.pins.manual, isTrue);
    expect(feedback, hasLength(2));
  });

  testWidgets('M15/M16 相册按页推进，放大返回保留所在页', (tester) async {
    final entries = _CarouselEntries();
    await tester.pumpWidget(
      _host(
        (_) => ItemsPage(
          entries: entries,
          today: DateTime(2026, 12, 1),
          pickPhotos: (_) async => [],
          grid: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('相机'));
    await tester.pumpAndSettle();
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(
      ModalRoute.of(tester.element(find.text('物品详情'))),
      isA<RememberListDetailRoute<bool>>(),
    );
    expect(pages.page, 0);

    await tester.tap(find.byTooltip('下一张照片'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 145));
    expect(pages.page, allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    expect(find.byKey(const ValueKey('current-photo-2')), findsOneWidget);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.semanticLabel == '放大物品照片 2',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    expect(find.byKey(const ValueKey('current-photo-2')), findsOneWidget);
    await tester.tap(find.byTooltip('查看照片 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 145));
    expect(pages.page, allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(pages.page, 0);
    expect(find.byKey(const ValueKey('current-photo-1')), findsOneWidget);
    expect(find.byTooltip('上一张照片'), findsNothing);
  });

  testWidgets('M17/M18 仅切入后台时上锁，重新验证恢复详情', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(CredentialVault.channel, (call) async {
      calls.add(call.method);
      if (call.method == 'unlock') return 1;
      if (call.method == 'decrypt') {
        return Uint8List.fromList(utf8.encode('["测试凭据","演示账号","演示口令"]'));
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(CredentialVault.channel, null),
    );
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        vault: const CredentialVault(_MotionCiphertexts()),
        autoUnlockVault: true,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '保险箱'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    expect(calls, isNot(contains('unlock')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call == 'unlock'), hasLength(1));

    await tester.tap(find.text('测试凭据'));
    await tester.pumpAndSettle();
    final detail = find.text('凭据详情');
    final detailRoute = ModalRoute.of(tester.element(detail));
    expect(detailRoute, isA<RememberListDetailRoute<void>>());
    expect(find.text('演示口令'), findsNothing);
    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final password = find.text('演示口令');
    final reveal = find
        .ancestor(of: password, matching: find.byType(Opacity))
        .first;
    expect(tester.widget<Opacity>(reveal).opacity, closeTo(.5, .01));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('演示口令'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(find.text('演示口令'), findsNothing);
    expect(find.text('保险箱已锁定'), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.text('保险箱已锁定'))),
      same(detailRoute),
    );
    expect(calls, contains('lock'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls.where((call) => call == 'unlock'), hasLength(2));
    expect(find.byTooltip('显示密码'), findsOneWidget);
    expect(ModalRoute.of(tester.element(detail)), same(detailRoute));
    expect(find.text('演示口令'), findsNothing);
  });

  testWidgets('M19 详情主题在下一帧更新并保留页面位置', (tester) async {
    final platform = tester.platformDispatcher;
    platform.platformBrightnessTestValue = Brightness.light;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    addTearDown(platform.clearAccessibilityFeaturesTestValue);
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '日期甲'));
    await tester.pumpAndSettle();
    final anchor = find.text('日期详情');
    final position = tester.getRect(anchor);
    List<Color> colors(ThemeData theme) => [
      theme.scaffoldBackgroundColor,
      theme.colorScheme.surfaceContainerLowest,
      theme.colorScheme.onSurface,
      theme.colorScheme.onSurfaceVariant,
      theme.colorScheme.outlineVariant,
      theme.colorScheme.surfaceContainer,
    ];
    final light = colors(rememberTheme(Brightness.light));
    final dark = colors(rememberTheme(Brightness.dark));
    List<Color> actual() => colors(Theme.of(tester.element(anchor)));
    for (final (brightness, expected) in [
      (Brightness.dark, dark),
      (Brightness.light, light),
    ]) {
      platform.platformBrightnessTestValue = brightness;
      await tester.pump();
      expect(actual(), expected);
      expect(tester.getRect(anchor), position);
    }
    platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    platform.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    expect(actual(), dark);
    expect(tester.getRect(anchor), position);
  });

  testWidgets('M20 启动画面预览复用发行图标并可重复播放', (tester) async {
    tester.view.physicalSize = const Size(430, 1060);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '设置'));
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 2; attempt++) {
      final preview = find.text('启动画面预览');
      if (preview.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          preview,
          240,
          scrollable: find.byType(Scrollable).hitTestable().first,
        );
      }
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));
      final brand = find.byType(Image);
      expect(tester.widget<Image>(brand).image, isA<AssetImage>());
      final opacity = tester.widgetList<Opacity>(
        find.ancestor(of: brand, matching: find.byType(Opacity)),
      );
      expect(
        opacity.any((widget) => widget.opacity > 0 && widget.opacity < 1),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.text('Remember'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('M20 减少动态时启动预览首帧显示发行图标', (tester) async {
    tester.view.physicalSize = const Size(430, 1060);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final data = _MotionData();
    await tester.pumpWidget(
      MainApp(
        dateEntries: data,
        items: data,
        timeZones: data,
        now: () => DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '设置'));
    await tester.pumpAndSettle();
    final entry = find.text('启动画面预览');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pump();
    await tester.pump();
    final brand = find.byType(Image);
    expect(tester.widget<Image>(brand).image, isA<AssetImage>());
    final previewTween = find
        .ancestor(
          of: brand,
          matching: find.byType(TweenAnimationBuilder<double>),
        )
        .first;
    expect(
      tester.widget<TweenAnimationBuilder<double>>(previewTween).duration,
      Duration.zero,
    );
    final iconTransform = find
        .ancestor(of: brand, matching: find.byType(Transform))
        .first;
    expect(tester.widget<Transform>(iconTransform).transform.storage[0], 1);
    final alpha = find.ancestor(of: brand, matching: find.byType(Opacity));
    expect(
      tester.widgetList<Opacity>(alpha).every((widget) => widget.opacity == 1),
      isTrue,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(entry, findsOneWidget);
  });

  testWidgets('M21 分享比例平滑调整，标识开关和重置同步', (tester) async {
    tester.view.physicalSize = const Size(430, 1120);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _host(
        (_) => DateSharePage(
          entry: DateEntry(title: '示例日期', targetDate: DateTime(2026, 12, 15)),
          today: DateTime(2026, 12, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final editor = find.byType(RememberAnimatedSize);
    double height() => tester.getSize(editor).height;
    final square = height();
    final ratio = find.text('4:5');
    await tester.ensureVisible(ratio);
    await tester.tap(ratio);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    final interim = height();
    await tester.pumpAndSettle();
    expect(interim, allOf(greaterThan(square), lessThan(height())));
    final brand = find.text('显示莫忘标识');
    await tester.ensureVisible(brand);
    await tester.tap(brand);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final footer = find.text('记住每一个值得记住的日子');
    final brandOpacity = find
        .ancestor(of: footer, matching: find.byType(Opacity))
        .first;
    expect(
      tester.widget<Opacity>(brandOpacity).opacity,
      allOf(greaterThan(0), lessThan(1)),
    );
    await tester.pumpAndSettle();
    expect(footer, findsNothing);
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(height(), closeTo(square, .05));
    expect(find.text('记住每一个值得记住的日子'), findsOneWidget);
  });

  testWidgets('M23 减少动态效果时弹层首帧到位仍可取消', (tester) async {
    await tester.pumpWidget(_sheetHost(reduceMotion: true));
    await tester.tap(find.text('打开弹层'));
    await tester.pump();
    final sheet = find.byKey(const ValueKey('remember-sheet-motion'));
    expect(tester.widget<FractionalTranslation>(sheet).translation.dy, 0);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
  });
}

Widget _host(WidgetBuilder builder, {bool reduceMotion = false}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: child!,
  ),
  theme: rememberTheme(
    Brightness.light,
  ).copyWith(platform: TargetPlatform.android),
  home: Scaffold(body: Builder(builder: builder)),
);

Widget _sheetHost({
  bool reduceMotion = false,
  Widget body = const SizedBox(height: 220),
}) => _host(
  (context) => TextButton(
    onPressed: () => showRememberSheet<void>(
      context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetHeader(title: '示例弹层'),
          body,
        ],
      ),
    ),
    child: const Text('打开弹层'),
  ),
  reduceMotion: reduceMotion,
);

class _LayoutEntries implements ItemEntries {
  final photoReads = <int, int>{};

  @override
  Future<List<ItemEntry>> readItems() async => const [
    ItemEntry(id: 1, name: '相机'),
    ItemEntry(id: 2, name: '耳机'),
  ];

  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) async {
    photoReads.update(itemId, (value) => value + 1, ifAbsent: () => 1);
    return [];
  }

  @override
  Future<int> addItem(ItemDraft item) async => throw UnimplementedError();

  @override
  Future<void> updateItemExpiry(int itemId, _) async =>
      throw UnimplementedError();
}

class _MotionData extends _LayoutEntries
    implements ManagedDateEntries, AppTimeZoneStore {
  DatePins pins = (ids: [1, 2], manual: true);

  @override
  Future<List<DateEntry>> read() async => [
    DateEntry(id: 1, title: '日期甲', targetDate: DateTime(2026, 12, 10)),
    DateEntry(id: 2, title: '日期乙', targetDate: DateTime(2026, 12, 15)),
  ];

  @override
  Future<DatePins> readDatePins() async => pins;

  @override
  Future<void> writeDatePins(DatePins updated) async => pins = updated;

  @override
  Future<void> add(DateEntry entry) async => throw UnimplementedError();

  @override
  Future<int> createDate(DateEntry entry) async => throw UnimplementedError();

  @override
  Future<void> updateDate(int id, DateEntry entry) async =>
      throw UnimplementedError();

  @override
  Future<void> deleteDate(int id) async => throw UnimplementedError();

  @override
  Future<AppTimeZone> readTimeZone() async => AppTimeZone.beijing;

  @override
  Future<void> writeTimeZone(AppTimeZone zone) async =>
      throw UnimplementedError();
}

class _CarouselEntries extends _LayoutEntries {
  final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl2nWQAAAAASUVORK5CYII=',
  );

  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) async => [_png, _png];
}

class _LongDateList extends _MotionData {
  @override
  Future<List<DateEntry>> read() async => [
    ...await super.read(),
    for (var index = 3; index <= 25; index++)
      DateEntry(
        id: index,
        title: '日期 $index',
        targetDate: DateTime(2026, 12, index),
      ),
  ];
}

class _MotionCiphertexts implements ManagedCredentialCiphertexts {
  const _MotionCiphertexts();

  @override
  Future<List<Uint8List>> readCredentialCiphertexts() async => [
    Uint8List.fromList([1]),
  ];

  @override
  Future<void> addCredentialCiphertext(Uint8List ciphertext) async =>
      throw UnimplementedError();

  @override
  Future<List<CredentialCiphertext>> readVaultRecords() async => [
    (id: 7, ciphertext: Uint8List.fromList([1])),
  ];

  @override
  Future<int> insertVaultRecord(Uint8List ciphertext) async =>
      throw UnimplementedError();

  @override
  Future<void> updateVaultRecord(int id, Uint8List ciphertext) async =>
      throw UnimplementedError();

  @override
  Future<void> deleteVaultRecord(int id) async => throw UnimplementedError();
}
