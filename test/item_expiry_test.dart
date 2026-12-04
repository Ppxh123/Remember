import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember/dates/date_picker_sheet.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/items/item_form.dart';
import 'package:remember/items/items_page.dart';

void main() {
  testWidgets('删除后新建的首图立即用于封面和详情首屏', (tester) async {
    final photos = [
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl2nWQAAAAASUVORK5CYII=',
      ),
    ];
    final entries = _ReusedItemId();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ItemsPage(
            entries: entries,
            today: DateTime.utc(2026, 12, 1),
            pickPhotos: (_) async => photos,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('旧物品'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除所选物品'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('旧物品'), findsNothing);
    await tester.tap(find.byTooltip('添加物品'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '新物品');
    await tester.tap(find.text('添加照片'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从相册选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存物品'));
    await tester.pumpAndSettle();
    final cover = tester.widget<Image>(find.byType(Image));
    final provider = cover.image as ResizeImage;
    expect((provider.imageProvider as MemoryImage).bytes, same(photos.first));
    await tester.tap(find.text('新物品'));
    await tester.pump();
    await tester.pump();
    final image = tester.widget<Image>(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.semanticLabel == '放大物品照片 1',
      ),
    );
    expect((image.image as MemoryImage).bytes, same(photos.first));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('已有到期日早于购入日期时阻止保存，允许清除后保存', (tester) async {
    ItemDraft? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: ItemForm(
          entries: _EmptyItems(),
          today: DateTime.utc(2026, 11, 30),
          initial: ItemDraft(
            name: '物品',
            purchasedOn: DateTime.utc(2026, 11, 25),
            expiry: ItemExpiry.direct(DateTime.utc(2026, 9, 1)),
          ),
          pickPhotos: (_) async => [],
          update: (draft) async => saved = draft,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存物品'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.textContaining('到期日不能早于购入日期'), findsWidgets);
    await tester.tap(find.text('设置到期日'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除到期日'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存物品'));
    await tester.pumpAndSettle();
    expect(saved?.purchasedOn, DateTime.utc(2026, 11, 25));
    expect(saved?.expiry, isNull);
  });
  test('保质期跨月、闰年和跨年按自然日推算', () {
    for (final (start, units, unit, expected) in [
      (
        DateTime.utc(2026, 1, 31),
        1,
        ShelfLifeUnit.months,
        DateTime.utc(2026, 2, 28),
      ),
      (
        DateTime.utc(2028, 1, 31),
        1,
        ShelfLifeUnit.months,
        DateTime.utc(2028, 2, 29),
      ),
      (
        DateTime.utc(2024, 2, 29),
        1,
        ShelfLifeUnit.years,
        DateTime.utc(2025, 2, 28),
      ),
      (
        DateTime.utc(2026, 12, 31),
        2,
        ShelfLifeUnit.days,
        DateTime.utc(2027, 1, 2),
      ),
      (
        DateTime.utc(2026, 12, 31),
        2,
        ShelfLifeUnit.months,
        DateTime.utc(2027, 2, 28),
      ),
    ]) {
      final shelfLife = ShelfLife(producedOn: start, amount: units, unit: unit);
      expect(shelfLife.expiryDate, expected);
      expect(shelfLife.producedOn, start);
    }
  });

  test('到期日当天和次日的状态依据应用当前日期', () {
    final expiry = ItemExpiry.direct(DateTime.utc(2026, 2, 28));
    expect(expiry.statusOn(DateTime.utc(2026, 2, 27)), '还有 1 天到期');
    expect(expiry.statusOn(DateTime.utc(2026, 2, 28)), '今日到期');
    expect(expiry.statusOn(DateTime.utc(2026, 3, 1)), '已过期 1 天');
    expect(expiry.date, DateTime.utc(2026, 2, 28));
  });

  testWidgets('购入日禁止未来日期，购入后才能设置到期日', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ItemsPage(
            entries: _EmptyItems(),
            today: DateTime.utc(2026, 1, 31),
            pickPhotos: (_) async => [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加物品'));
    await tester.pumpAndSettle();
    final expiry = find.widgetWithText(ListTile, '设置到期日');
    expect(tester.widget<ListTile>(expiry).onTap, isNull);
    expect(find.text('请先填写购入日期'), findsOneWidget);
    await tester.tap(find.text('购入日期'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Next month'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(expiry).onTap, isNotNull);
    await tester.tap(expiry);
    await tester.pumpAndSettle();
    expect(find.text('确认到期日'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, '到期日'));
    await tester.pumpAndSettle();
    InkWell day(String day) => tester.widget(
      find.ancestor(of: find.text(day), matching: find.byType(InkWell)).first,
    );
    expect(day('30').onTap, isNull);
    expect(day('31').onTap, isNotNull);
    await tester.tap(find.text('滚轮'));
    await tester.pumpAndSettle();
    final wheels = tester.widgetList<DateWheel>(find.byType(DateWheel));
    expect(wheels.map((wheel) => wheel.first), [2026, 1, 31]);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认到期日'));
    await tester.pumpAndSettle();
    expect(find.text('确认到期日'), findsNothing);
  });

  testWidgets('物品长按多选，切换布局保留选择，确认后才批量删除', (tester) async {
    final items = _BatchItems();
    var grid = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => ItemsPage(
              entries: items,
              today: DateTime.utc(2026, 1, 31),
              pickPhotos: (_) async => [],
              grid: grid,
              onGridChanged: (value) => update(() => grid = value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('手机'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 项'), findsOneWidget);
    await tester.tap(find.byTooltip('切换到列表'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('相机'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 项'), findsOneWidget);
    await tester.tap(find.byTooltip('删除所选物品'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(items.ids, {1, 2});
    await tester.tap(find.byTooltip('删除所选物品'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(items.ids, isEmpty);
    expect(items.batches, 1);
  });
}

class _EmptyItems implements ItemEntries {
  @override
  Future<List<ItemEntry>> readItems() async => [];
  @override
  Future<int> addItem(ItemDraft item) async => 1;
  @override
  Future<void> updateItemExpiry(int itemId, ItemExpiry? expiry) async {}

  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) async => [];
}

class _BatchItems extends _EmptyItems
    implements ManagedItemEntries, BatchItemDeletion {
  final ids = {1, 2};
  int batches = 0;

  @override
  Future<List<ItemEntry>> readItems() async => [
    for (final id in ids) ItemEntry(id: id, name: id == 1 ? '手机' : '相机'),
  ];

  @override
  Future<void> deleteItems(Set<int> selected) async {
    batches++;
    ids.removeAll(selected);
  }

  @override
  Future<void> deleteItem(int id) async => throw UnimplementedError();

  @override
  Future<Uint8List?> readItemCover(int id) async => null;

  @override
  Future<void> updateItem(int id, ItemDraft item) async =>
      throw UnimplementedError();
}

class _ReusedItemId extends _EmptyItems implements ManagedItemEntries {
  ItemDraft? draft = const ItemDraft(name: '旧物品');

  @override
  Future<List<ItemEntry>> readItems() async => [
    if (draft case final item?) ItemEntry(id: 1, name: item.name),
  ];

  @override
  Future<int> addItem(ItemDraft item) async {
    draft = item;
    return 1;
  }

  @override
  Future<void> deleteItem(int id) async => draft = null;

  @override
  Future<Uint8List?> readItemCover(int id) async => null;

  @override
  Future<List<Uint8List>> readItemPhotos(int id) async => [
    for (final bytes in draft?.photos ?? const <Uint8List>[])
      Uint8List.fromList(bytes),
  ];

  @override
  Future<void> updateItem(int id, ItemDraft item) async => draft = item;
}
