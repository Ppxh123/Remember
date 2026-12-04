import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/items/item_entries.dart';
import 'package:flutter/services.dart';

void main() {
  test('共享浅深色令牌、排版字重和正文对比度', () {
    const samples = [
      (
        brightness: Brightness.light,
        background: Color(0xFFF5F5F7),
        card: Color(0xFFFFFFFF),
        ink: Color(0xFF1D1D1F),
        muted: Color(0xFF66666D),
        line: Color(0xFFE5E5EA),
        fill: Color(0xFFEDEDF0),
        primary: Color(0xFF171717),
        onPrimary: Color(0xFFFFFFFF),
        danger: Color(0xFFB62332),
      ),
      (
        brightness: Brightness.dark,
        background: Color(0xFF000000),
        card: Color(0xFF1C1C1E),
        ink: Color(0xFFF5F5F7),
        muted: Color(0xFFA7A7AD),
        line: Color(0xFF38383A),
        fill: Color(0xFF2C2C2E),
        primary: Color(0xFFF5F5F7),
        onPrimary: Color(0xFF171717),
        danger: Color(0xFFFF909A),
      ),
    ];
    for (final sample in samples) {
      final theme = rememberTheme(sample.brightness);
      final colors = theme.colorScheme;
      expect(colors.surface, sample.background);
      expect(colors.surfaceContainerLowest, sample.card);
      expect(colors.onSurface, sample.ink);
      expect(colors.onSurfaceVariant, sample.muted);
      expect(colors.outlineVariant, sample.line);
      expect(colors.surfaceContainer, sample.fill);
      expect(colors.primary, sample.primary);
      expect(colors.onPrimary, sample.onPrimary);
      expect(colors.error, sample.danger);
      expect(theme.textTheme.headlineLarge?.fontSize, 30);
      expect(theme.textTheme.headlineLarge?.fontWeight, FontWeight.w500);
      expect(theme.textTheme.titleMedium?.fontWeight, FontWeight.w500);
      expect(theme.appBarTheme.titleTextStyle?.fontSize, 16);
      expect(theme.appBarTheme.titleTextStyle?.fontWeight, FontWeight.w600);
      expect(theme.textTheme.bodySmall?.color, colors.onSurfaceVariant);
      double contrast(Color first, Color second) {
        final luminances = [first.computeLuminance(), second.computeLuminance()]
          ..sort();
        return (luminances.last + .05) / (luminances.first + .05);
      }

      expect(
        contrast(colors.onSurface, colors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(colors.onSurfaceVariant, colors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(colors.onSurfaceVariant, colors.surfaceContainerLowest),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(colors.onPrimary, colors.primary),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('首页和表单的触区、状态语义和键盘焦点', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(411, 914);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fixture = _Fixture();
    await tester.pumpWidget(
      MainApp(
        dateEntries: fixture,
        items: fixture,
        timeZones: fixture,
        now: () => DateTime.utc(2026, 11, 30),
      ),
    );
    await tester.pumpAndSettle();
    Finder tab(String label) =>
        find.widgetWithText(NavigationDestination, label);
    void expect48(Finder control) {
      final size = tester.getSize(control);
      expect(size.shortestSide, greaterThanOrEqualTo(48));
    }

    void expectTab(Finder finder, String name, {required bool selected}) {
      final node = tester.getSemantics(finder);
      expect(node.getSemanticsData().label, contains(name));
      expect(node, isSemantics(isSelected: selected, hasTapAction: true));
    }

    final date = tab('日期');
    expect48(date);
    expectTab(date, '日期', selected: true);
    final item = tab('物品');
    expect48(item);
    expectTab(item, '物品', selected: false);
    final filter = find.widgetWithText(ChoiceChip, '全部');
    expect48(filter);
    expect(
      tester.getSemantics(filter),
      isSemantics(isSelected: true, hasTapAction: true, label: '全部'),
    );

    final add = find.byTooltip('添加日期');
    expect48(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    final input = find.byType(EditableText);
    final field = tester.widget<EditableText>(input).focusNode;
    final inputData = tester.getSemantics(input).getSemanticsData();
    expect('${inputData.label}\n${inputData.hint}', contains('名称'));
    for (var i = 0; i < 5 && !field.hasFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(field.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(field.hasFocus, isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(field.hasFocus, isTrue);
    expect48(find.widgetWithText(TextButton, '保存'));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
    expectTab(item, '物品', selected: true);
    expect(find.text('未设置到期日'), findsOneWidget);
  });

  for (final (width, scale) in [(320.0, 2.0), (360.0, 1.3)]) {
    testWidgets('窄屏 ${width.toInt()} dp、文字 $scale 倍与减少动态效果', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 690);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      final fixture = _Fixture();
      await tester.pumpWidget(
        MainApp(
          dateEntries: fixture,
          items: fixture,
          timeZones: fixture,
          initialPreferences: const UiPreferences(appearance: ThemeMode.dark),
          now: () => DateTime.utc(2026, 11, 30),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap(find.byTooltip('添加日期'));
      void expectNameLabelAboveInput() {
        final label = tester.getRect(find.text('名称'));
        final input = tester.getRect(find.byType(TextFormField));
        expect(label.bottom, lessThanOrEqualTo(input.top));
        expect(label.left, greaterThan(input.left));
      }

      expectNameLabelAboveInput();
      await tap(find.text('生日'));
      await tap(find.text('历法'));
      await tap(find.text('农历'));
      await tap(find.text('农历日期'));
      await tap(find.text('取消').last);
      await tap(find.text('取消'));

      for (final label in ['物品', '保险箱', '设置']) {
        await tap(find.widgetWithText(NavigationDestination, label));
        if (label == '物品') {
          await tap(find.byTooltip('添加物品'));
          expectNameLabelAboveInput();
          await tap(find.text('取消'));
        }
      }
      await tap(find.text('应用外观'));
      await tap(find.text('浅色'));
      expect(tester.takeException(), isNull);
    });
  }
}

class _Fixture implements DateEntries, ItemEntries, AppTimeZoneStore {
  @override
  Future<List<DateEntry>> read() async => [
    DateEntry(
      title: '长名称的跨年记录，需要在窄屏和大字体下正常折行',
      targetDate: DateTime.utc(2072, 12, 31),
    ),
  ];

  @override
  Future<void> add(DateEntry entry) async {}

  @override
  Future<List<ItemEntry>> readItems() async => [
    const ItemEntry(id: 1, name: '没有照片并且名称较长的物品'),
  ];

  @override
  Future<int> addItem(ItemDraft item) async => 1;

  @override
  Future<void> updateItemExpiry(int itemId, _) async {}

  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) async => [];

  @override
  Future<AppTimeZone> readTimeZone() async => AppTimeZone.beijing;

  @override
  Future<void> writeTimeZone(AppTimeZone timeZone) async {}
}
