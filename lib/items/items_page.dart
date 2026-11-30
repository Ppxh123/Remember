import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app/local_preferences.dart';
import '../app/remember_theme.dart';
import '../reminders/reminders.dart';
import 'item_entries.dart';
import 'item_expiry.dart';
import 'item_detail.dart';
import 'item_photo.dart';
import 'item_form.dart';
import 'item_photo_picker.dart';

class ItemsPage extends StatefulWidget {
  const ItemsPage({
    required this.entries,
    required this.today,
    required this.pickPhotos,
    this.reminders,
    this.warningDays = defaultExpiryWarning,
    super.key,
  });

  final ItemEntries entries;
  final DateTime today;
  final PickItemPhotos pickPhotos;
  final Reminders? reminders;
  final int warningDays;

  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  late Future<List<ItemEntry>> _entries = widget.entries.readItems();
  final _covers = <int, Future<Uint8List?>>{};
  bool _grid = true;
  String _query = '';
  _ItemFilter _filter = _ItemFilter.all;

  ItemEditor? get _editor => switch (widget.entries) {
    final ItemEditor editor => editor,
    _ => null,
  };

  void _reload() => setState(() {
    _covers.clear();
    _entries = widget.entries.readItems();
  });

  Future<void> _add() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ItemForm(
          today: widget.today,
          entries: widget.entries,
          pickPhotos: widget.pickPhotos,
        ),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  void _open(ItemEntry item) {
    final photos = widget.entries.readItemPhotos(item.id);
    final editor = _editor;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ItemDetails(
          item: item,
          photos: photos,
          today: widget.today,
          entries: widget.entries,
          pickPhotos: widget.pickPhotos,
          editor: editor,
          onChanged: () {
            if (mounted) _reload();
          },
          onUpdate: (expiry) async {
            await widget.entries.updateItemExpiry(item.id, expiry);
            if (mounted) _reload();
          },
          reminders: widget.reminders,
        ),
      ),
    );
  }

  bool _matches(ItemEntry item) {
    if (!item.name.toLowerCase().contains(_query)) return false;
    final days = item.expiry?.date.difference(widget.today).inDays;
    return switch (_filter) {
      _ItemFilter.all => true,
      _ItemFilter.soon =>
        days != null && days >= 0 && days <= widget.warningDays,
      _ItemFilter.expired => days != null && days < 0,
    };
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: FutureBuilder(
        future: _entries,
        builder: (context, snapshot) {
          final entries = snapshot.data;
          final results = entries?.where(_matches).toList();
          return CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: pagePadding,
                sliver: SliverToBoxAdapter(
                  child: Column(
                    children: [
                      PageHeading(
                        '物品',
                        caption: Text('${entries?.length ?? 0} 件物品'),
                        actions: [
                          PageAction('添加物品', Icons.add, _add, primary: true),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        decoration: const InputDecoration(
                          hintText: '搜索物品',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              children: [
                                for (final filter in _ItemFilter.values)
                                  ChoiceChip(
                                    label: Text(filter.label),
                                    selected: filter == _filter,
                                    onSelected: (_) =>
                                        setState(() => _filter = filter),
                                  ),
                              ],
                            ),
                          ),
                          PageAction(
                            '切换列表或网格',
                            _grid ? Icons.view_list_outlined : Icons.grid_view,
                            () => setState(() => _grid = !_grid),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (snapshot.hasError)
                SliverToBoxAdapter(
                  child: Center(
                    child: TextButton(
                      onPressed: _reload,
                      child: const Text('读取失败，重试'),
                    ),
                  ),
                )
              else if (results == null)
                const SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (results.isEmpty)
                SliverToBoxAdapter(
                  child: Center(
                    child: Text(entries!.isEmpty ? '还没有物品记录' : '没有匹配物品'),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      if (!_grid) {
                        return SliverList.separated(
                          itemCount: results.length,
                          itemBuilder: (context, index) =>
                              _tile(results[index], grid: false),
                          separatorBuilder: (_, _) => const SizedBox(height: 3),
                        );
                      }
                      final width = constraints.crossAxisExtent;
                      final scale =
                          MediaQuery.textScalerOf(context).scale(15) / 15;
                      final columns = width < 315 || scale > 1.55 ? 1 : 2;
                      final imageWidth = (width - (columns - 1) * 12) / columns;
                      return SliverGrid.builder(
                        itemCount: results.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          mainAxisExtent: imageWidth + (76 * scale) + 12,
                        ),
                        itemBuilder: (context, index) =>
                            _tile(results[index], grid: true),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

  Widget _tile(ItemEntry item, {required bool grid}) {
    final cover =
        _covers.remove(item.id) ??
        Future<Uint8List?>.sync(() async {
          final editor = _editor;
          if (editor != null) return editor.readItemCover(item.id);
          return (await widget.entries.readItemPhotos(item.id)).firstOrNull;
        });
    _covers[item.id] = cover;
    if (_covers.length > 32) _covers.remove(_covers.keys.first);
    final theme = Theme.of(context);
    final status = _ExpiryTag(
      item.expiry,
      today: widget.today,
      warningDays: widget.warningDays,
    );
    final image = FutureBuilder(
      future: cover,
      builder: (context, snapshot) => ItemPhoto(snapshot.data, cover: true),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(item),
        child: grid
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(aspectRatio: 1, child: image),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        status,
                      ],
                    ),
                  ),
                ],
              )
            : ListTile(
                leading: SizedBox.square(
                  dimension: 48,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: image,
                  ),
                ),
                title: Text(item.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.purchasedOn case final date?)
                      Text(itemPurchaseLabel(context, date)),
                    status,
                  ],
                ),
                trailing: const Icon(Icons.chevron_right),
              ),
      ),
    );
  }
}

enum _ItemFilter {
  all('全部'),
  soon('即将到期'),
  expired('已过期');

  const _ItemFilter(this.label);
  final String label;
}

class _ExpiryTag extends StatelessWidget {
  const _ExpiryTag(
    this.expiry, {
    required this.today,
    required this.warningDays,
  });

  final ItemExpiry? expiry;
  final DateTime today;
  final int warningDays;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final days = expiry?.date.difference(today).inDays;
    final (fill, ink) = switch (days) {
      final int value when value < 0 => (colors.errorContainer, colors.error),
      final int value when value <= warningDays => (
        dark ? const Color(0xFF43321F) : const Color(0xFFFFF0D8),
        dark ? const Color(0xFFF2C078) : const Color(0xFF925500),
      ),
      _ => (colors.surfaceContainer, colors.onSurfaceVariant),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Text(
          expiry?.statusOn(today) ?? '未设置到期日',
          style: theme.textTheme.bodySmall?.copyWith(color: ink),
        ),
      ),
    );
  }
}
