import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/items/items_page.dart';

void main() {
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
  Future<void> addItem(ItemDraft item) async {}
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
