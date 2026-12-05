import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show SynchronousFuture, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show MatrixUtils, RenderAbstractViewport;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../app/remember_motion.dart';
import '../app/remember_ui.dart';
import '../reminders/reminder_dialog.dart';
import '../reminders/reminders.dart';
import 'item_entries.dart';
import 'item_expiry.dart';
import 'item_expiry_dialog.dart';
import 'item_form.dart';
import 'item_photo_picker.dart';

enum _ItemFilter { all, soon, expired }

typedef _ItemMutation = ({
  List<ItemEntry> items,
  Set<int> startedRows,
  _ItemFilter filter,
  String query,
});
typedef _ItemResults = ({List<ItemEntry> items, _ItemMutation? mutation});

class ItemsPage extends StatefulWidget {
  const ItemsPage({
    required this.entries,
    required this.today,
    required this.pickPhotos,
    this.reminders,
    this.warningDays = 7,
    this.grid = true,
    this.active = true,
    this.onGridChanged,
    super.key,
  });

  final ItemEntries entries;
  final DateTime today;
  final PickItemPhotos pickPhotos;
  final Reminders? reminders;
  final int warningDays;
  final bool grid;
  final bool active;
  final ValueChanged<bool>? onGridChanged;

  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  late Future<_ItemResults> _entries = _readItems();

  final _search = TextEditingController();
  final _covers = <int, _ItemCover>{};
  final _selection = <int>{};
  bool _deleting = false;
  bool _confirmingDeletion = false;
  bool _openingItem = false;

  ManagedItemEntries? get _manager => switch (widget.entries) {
    final ManagedItemEntries manager => manager,
    _ => null,
  };
  _ItemFilter _filter = _ItemFilter.all;

  @override
  void didUpdateWidget(ItemsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active && !_deleting) _selection.clear();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  _ItemCover _coverFor(ItemEntry item) {
    final cover = _covers.remove(item.id) ?? _ItemCover(_readCover(item.id));
    _storeCover(item.id, cover);
    return cover;
  }

  Future<Uint8List?> _readCover(int id) async {
    final bytes = await _manager?.readItemCover(id);
    return bytes ?? (await widget.entries.readItemPhotos(id)).firstOrNull;
  }

  void _storeCover(int id, _ItemCover cover) {
    _covers.remove(id);
    if (_covers.length >= 24) _covers.remove(_covers.keys.first);
    _covers[id] = cover;
  }

  void _toggleSelection(int id) {
    if (_deleting || _confirmingDeletion) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (!_selection.add(id)) _selection.remove(id);
    });
  }

  Future<void> _deleteSelected() async {
    final manager = _manager;
    if (manager == null ||
        _deleting ||
        _confirmingDeletion ||
        _selection.isEmpty) {
      return;
    }
    final selected = Set<int>.of(_selection);
    _confirmingDeletion = true;
    final confirmed = await confirmRemoval(
      context,
      title: '删除选中的 ${selected.length} 件物品？',
      message: '选中的物品及其照片和提醒会从本机删除。',
    );
    _confirmingDeletion = false;
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final deleted = <int>{};
    Future<void> remove() async {
      if (manager is BatchItemDeletion) {
        await (manager as BatchItemDeletion).deleteItems(selected);
        deleted.addAll(selected);
      } else {
        for (final id in selected) {
          await manager.deleteItem(id);
          deleted.add(id);
        }
      }
    }

    try {
      final reminders = widget.reminders;
      if (reminders == null) {
        await remove();
      } else {
        await reminders.synchronize(update: remove);
      }
    } catch (_) {
      if (mounted) {
        showRememberToast(
          context,
          deleted.length == selected.length
              ? '物品已删除，提醒重排失败，请重新打开莫忘重试'
              : '部分或全部物品删除失败，请重试',
        );
      }
    } finally {
      if (mounted) {
        _selection.removeAll(deleted);
        for (final id in deleted) {
          _covers.remove(id);
        }
        _deleting = false;
        _reload();
      }
    }
  }

  Future<_ItemResults> _readItems({_ItemMutation? mutation}) async =>
      (items: await widget.entries.readItems(), mutation: mutation);

  void _reload({_ItemMutation? mutation}) {
    final entries = _readItems(mutation: mutation);
    setState(() {
      _entries = entries;
    });
  }

  Future<void> _add(BuildContext source) async {
    final previous = _entries;
    int? addedId;
    Widget form(BuildContext context) => ItemForm(
      today: widget.today,
      entries: widget.entries,
      pickPhotos: widget.pickPhotos,
      update: (draft) async => addedId = await widget.entries.addItem(draft),
    );
    final route = RememberZoomRoute<ItemDraft>(source, builder: form);
    final saved = await Navigator.of(context).push(route);
    if (saved == null) return;
    if (mounted && addedId != null) {
      _storeCover(addedId!, _ItemCover.ready(saved.photos.firstOrNull));
    }
    await route.completed;
    if (mounted) await _refreshAfterMutation(previous);
  }

  Future<void> _refreshAfterMutation(Future<_ItemResults> previous) async {
    _ItemResults? before;
    try {
      before = await previous;
    } catch (_) {
      // Saving still refreshes a list whose previous read failed.
    }
    if (!mounted) return;
    _reload(
      mutation: before == null
          ? null
          : (
              items: before.items,
              startedRows: <int>{},
              filter: _filter,
              query: _search.text.trim().toLowerCase(),
            ),
    );
  }

  Future<void> _open(ItemEntry item, {BuildContext? gridSource}) async {
    if (_openingItem) return;
    _openingItem = true;
    final loading = widget.entries.readItemPhotos(item.id);
    Future<List<Uint8List>> photos = loading;
    try {
      final values = List<Uint8List>.of(await loading);
      if (!mounted ||
          !widget.active ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final first = values.firstOrNull;
      if (first != null) {
        final cover = _covers[item.id]?.bytes;
        if (cover != null && listEquals(cover, first)) values[0] = cover;
        unawaited(
          precacheImage(MemoryImage(values.first), context, onError: (_, _) {}),
        );
        if (cover != values.first) {
          setState(() => _storeCover(item.id, _ItemCover.ready(values.first)));
        }
      }
      photos = SynchronousFuture(values);
    } catch (_) {
      // The detail page shows the existing photo read error.
    } finally {
      _openingItem = false;
    }
    if (!mounted ||
        !widget.active ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    Widget detail(BuildContext context) => _ItemDetails(
      item: item,
      photos: photos,
      entries: widget.entries,
      manager: _manager,
      pickPhotos: widget.pickPhotos,
      onChanged: (saved) {
        if (!mounted) return;
        _storeCover(item.id, _ItemCover.ready(saved.photos.firstOrNull));
        _reload();
      },
      today: widget.today,
      onUpdate: (expiry) async {
        await widget.entries.updateItemExpiry(item.id, expiry);
        if (mounted) _reload();
      },
      reminders: widget.reminders,
    );
    final route = gridSource == null
        ? RememberListDetailRoute<bool>(builder: detail)
        : RememberZoomRoute<bool>(
            gridSource.mounted ? gridSource : null,
            builder: detail,
            homeCard: true,
          );
    final deleted = await Navigator.of(context).push(route);
    if (deleted != true || !mounted) return;
    _covers.remove(item.id);
    final previous = _entries;
    await route.completed;
    if (!mounted) return;
    await _refreshAfterMutation(previous);
  }

  int? _remaining(ItemEntry item) =>
      item.expiry?.date.difference(widget.today).inDays;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.active || _selection.isEmpty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_deleting && _selection.isNotEmpty) {
        setState(_selection.clear);
      }
    },
    child: PageWidth(
      child: CompactPage(
        title: '物品',
        addLabel: '新建物品',
        onOpenAdd: _selection.isEmpty ? _add : null,
        child: FutureBuilder(
          future: _entries,
          builder: (context, snapshot) {
            final entries = snapshot.data?.items;
            final query = _search.text.trim().toLowerCase();
            List<ItemEntry> visible(List<ItemEntry> source) =>
                source.where((item) {
                  final days = _remaining(item);
                  if (!item.name.toLowerCase().contains(query)) return false;
                  return switch (_filter) {
                    _ItemFilter.all => true,
                    _ItemFilter.soon =>
                      days != null && days >= 0 && days <= widget.warningDays,
                    _ItemFilter.expired => days != null && days < 0,
                  };
                }).toList();
            final shown = entries == null
                ? const <ItemEntry>[]
                : visible(entries);
            final storedMutation = snapshot.data?.mutation;
            final mutation =
                storedMutation?.filter == _filter &&
                    storedMutation?.query == query
                ? storedMutation
                : null;
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList.list(
                    children: [
                      PageHeader(
                        title: '物品',
                        caption: entries == null
                            ? '私人档案'
                            : '${entries.length} 件物品 · 私人档案',
                        actions: [
                          if (_selection.isEmpty)
                            CircleAction(
                              label: '添加物品',
                              icon: Icons.add,
                              onOpen: _add,
                              primary: true,
                            )
                          else ...[
                            CircleAction(
                              label: '退出多选',
                              icon: Icons.close,
                              onPressed: _deleting
                                  ? null
                                  : () => setState(_selection.clear),
                            ),
                            CircleAction(
                              label: '删除所选物品',
                              icon: Icons.delete_outline,
                              onPressed: _deleting ? null : _deleteSelected,
                              primary: true,
                            ),
                          ],
                        ],
                      ),
                      if (_selection.isEmpty)
                        SearchField(
                          hint: '搜索物品',
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                        ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (_selection.isNotEmpty)
                            Expanded(child: Text('已选 ${_selection.length} 项'))
                          else
                            Expanded(
                              child: FilterStrip(
                                values: const {
                                  _ItemFilter.all: '全部',
                                  _ItemFilter.soon: '即将到期',
                                  _ItemFilter.expired: '已过期',
                                },
                                selected: _filter,
                                onSelect: (value) =>
                                    setState(() => _filter = value),
                              ),
                            ),
                          CircleAction(
                            label: widget.grid ? '切换到列表' : '切换到网格',
                            icon: widget.grid
                                ? Icons.view_list_outlined
                                : Icons.grid_view_outlined,
                            onPressed: widget.onGridChanged == null
                                ? null
                                : () => widget.onGridChanged!(!widget.grid),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                if (snapshot.hasError)
                  SliverToBoxAdapter(
                    child: TextButton(
                      onPressed: _reload,
                      child: const Text('读取失败，重试'),
                    ),
                  )
                else if (entries == null)
                  const SliverToBoxAdapter(
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  _resultsSliver(
                    query: query,
                    shown: shown,
                    emptyCollection: entries.isEmpty,
                    previous: mutation == null ? null : visible(mutation.items),
                    mutationSource: mutation,
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _resultsSliver({
    required String query,
    required List<ItemEntry> shown,
    required bool emptyCollection,
    required List<ItemEntry>? previous,
    required _ItemMutation? mutationSource,
  }) {
    final previousEmptyCollection = mutationSource?.items.isEmpty ?? false;
    Widget empty(bool collection) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: collection
          ? RememberEmptyState(
              icon: Icons.inventory_2_outlined,
              title: '还没有物品记录',
              description: '添加物品，记录购入日期或到期时间。',
              actionLabel: '添加物品',
              onAction: _add,
            )
          : const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('没有符合条件的物品')),
            ),
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final mutation =
        !reduceMotion &&
        previous != null &&
        (previous.length != shown.length ||
            (shown.isEmpty && previousEmptyCollection != emptyCollection));
    final sliver = mutation
        ? _animatedResults(
            mutationSource!,
            previous,
            shown,
            empty(previousEmptyCollection),
            empty(emptyCollection),
          )
        : shown.isEmpty
        ? SliverToBoxAdapter(child: empty(emptyCollection))
        : SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            sliver: SliverList.builder(
              itemCount: (shown.length + 1) ~/ 2,
              itemBuilder: (context, row) => _itemRow(
                shown[row * 2],
                row * 2 + 1 < shown.length ? shown[row * 2 + 1] : null,
              ),
            ),
          );
    if (reduceMotion || mutation) return sliver;
    return TweenAnimationBuilder<double>(
      key: ValueKey((_filter, query, shown.length)),
      tween: Tween(begin: .65, end: 1),
      duration: const Duration(milliseconds: 220),
      builder: (context, opacity, child) =>
          SliverOpacity(opacity: opacity, sliver: child),
      child: sliver,
    );
  }

  Widget _animatedResults(
    _ItemMutation mutationSource,
    List<ItemEntry> before,
    List<ItemEntry> after,
    Widget beforeEmpty,
    Widget afterEmpty,
  ) {
    final difference =
        before.indexed
            .where(
              (entry) =>
                  entry.$1 >= after.length || entry.$2.id != after[entry.$1].id,
            )
            .firstOrNull
            ?.$1 ??
        before.length;
    final affectedRow = difference ~/ 2;
    final beforeRows = before.isEmpty ? 1 : (before.length + 1) ~/ 2;
    final afterRows = after.isEmpty ? 1 : (after.length + 1) ~/ 2;
    Widget row(List<ItemEntry> items, Widget empty, int index) {
      if (items.isEmpty) return index == 0 ? empty : const SizedBox.shrink();
      final start = index * 2;
      if (start >= items.length) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: _itemRow(
          items[start],
          start + 1 < items.length ? items[start + 1] : null,
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.only(bottom: 24),
      sliver: SliverList.builder(
        itemCount: beforeRows > afterRows ? beforeRows : afterRows,
        itemBuilder: (context, index) {
          final current = row(after, afterEmpty, index);
          if (index != affectedRow && index < afterRows) return current;
          return _ItemResultChange(
            key: ValueKey((mutationSource.items, index)),
            begin: () => mutationSource.startedRows.add(index),
            before: row(before, beforeEmpty, index),
            after: current,
          );
        },
      ),
    );
  }

  Widget _itemRow(ItemEntry first, ItemEntry? second) {
    final grid = widget.grid;
    final row = grid
        ? Padding(
            key: const ValueKey(true),
            padding: const EdgeInsets.only(bottom: 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _itemTile(first, grid: true)),
                const SizedBox(width: 11),
                Expanded(
                  child: second == null
                      ? const SizedBox.shrink()
                      : _itemTile(second, grid: true),
                ),
              ],
            ),
          )
        : Column(
            key: const ValueKey(false),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _itemTile(first, grid: false),
              ),
              if (second != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: _itemTile(second, grid: false),
                ),
            ],
          );

    if (MediaQuery.disableAnimationsOf(context)) return row;
    return RememberAnimatedSize(
      key: ValueKey(('item-layout', first.id)),
      duration: const Duration(milliseconds: 155),
      alignment: Alignment.topCenter,
      child: RepaintBoundary(child: row),
    );
  }

  Widget _itemTile(ItemEntry item, {required bool grid}) {
    final theme = Theme.of(context);
    void retryCover() {
      setState(() {
        _covers.remove(item.id);
      });
    }

    Widget cover(Uint8List? bytes, {bool failed = false}) => bytes == null
        ? _photoPlaceholder(context, onRetry: failed ? retryCover : null)
        : Image.memory(
            bytes,
            key: ObjectKey(bytes),
            fit: BoxFit.cover,
            cacheWidth: 420,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stack) => Image.memory(
              bytes,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  _photoPlaceholder(context, onRetry: retryCover),
            ),
          );
    final itemCover = _coverFor(item);
    final photo = itemCover.loaded
        ? cover(itemCover.bytes)
        : FutureBuilder(
            future: itemCover.future,
            builder: (context, snapshot) =>
                cover(snapshot.data, failed: snapshot.hasError),
          );
    final selected = _selection.contains(item.id);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.name, style: theme.textTheme.titleMedium),
        if (!grid)
          Text(
            item.purchasedOn == null
                ? '未设置购入日期'
                : _purchaseLabel(context, item.purchasedOn!),
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 5),
        _ExpiryTag(days: _remaining(item), warningDays: widget.warningDays),
      ],
    );
    return Semantics(
      key: ValueKey(item.id),
      selected: selected,
      child: Builder(
        builder: (source) => RememberPress(
          enabled: !_deleting,
          child: Material(
            color: selected
                ? theme.colorScheme.primaryContainer
                : theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _deleting
                  ? null
                  : () => _selection.isEmpty
                        ? _open(item, gridSource: grid ? source : null)
                        : _toggleSelection(item.id),
              onLongPress: _deleting || _manager == null
                  ? null
                  : () => _toggleSelection(item.id),
              child: grid
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 1,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              photo,
                              if (selected)
                                const Align(
                                  alignment: Alignment.topRight,
                                  child: Padding(
                                    padding: EdgeInsets.all(8),
                                    child: Icon(Icons.check_circle),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 13),
                          child: info,
                        ),
                      ],
                    )
                  : Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox.square(dimension: 56, child: photo),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: info),
                          Icon(
                            selected ? Icons.check_circle : Icons.chevron_right,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemCover {
  _ItemCover(this.future) {
    future.then<void>((value) {
      bytes = value;
      loaded = true;
    }, onError: (Object _, StackTrace _) {});
  }

  _ItemCover.ready(this.bytes)
    : future = SynchronousFuture(bytes),
      loaded = true;

  final Future<Uint8List?> future;
  Uint8List? bytes;
  bool loaded = false;
}

class _ItemResultChange extends StatefulWidget {
  const _ItemResultChange({
    super.key,
    required this.begin,
    required this.before,
    required this.after,
  });

  final bool Function() begin;
  final Widget before;
  final Widget after;

  @override
  State<_ItemResultChange> createState() => _ItemResultChangeState();
}

class _ItemResultChangeState extends State<_ItemResultChange> {
  bool _showAfter = false;

  @override
  void initState() {
    super.initState();
    if (!widget.begin()) {
      _showAfter = true;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _showAfter = true);
    });
  }

  @override
  Widget build(BuildContext context) => RememberAnimatedSize(
    child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      layoutBuilder: (current, previous) => Stack(
        children: [
          for (final outgoing in previous)
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: outgoing,
                  ),
                ),
              ),
            ),
          ?current,
        ],
      ),
      child: KeyedSubtree(
        key: ValueKey(_showAfter),
        child: _showAfter
            ? widget.after
            : IgnorePointer(child: ExcludeSemantics(child: widget.before)),
      ),
    ),
  );
}

Widget _photoPlaceholder(BuildContext context, {VoidCallback? onRetry}) =>
    ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Center(
        child: onRetry == null
            ? Icon(
                Icons.inventory_2_outlined,
                size: 32,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              )
            : IconButton(
                tooltip: '照片加载失败，重试',
                onPressed: onRetry,
                icon: const Icon(Icons.broken_image_outlined),
                iconSize: 32,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
      ),
    );

class _ExpiryTag extends StatelessWidget {
  const _ExpiryTag({required this.days, required this.warningDays});
  final int? days;
  final int warningDays;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final remaining = days;
    final (label, foreground, background) = switch (remaining) {
      null => (
        '未设置到期日',
        theme.colorScheme.onSurfaceVariant,
        theme.colorScheme.surfaceContainer,
      ),
      < 0 => (
        '已过期 ${remaining.abs()} 天',
        theme.colorScheme.error,
        Color(dark ? 0xFF46242A : 0xFFFCE9EB),
      ),
      <= 365 when remaining <= warningDays => (
        remaining == 0 ? '今天到期' : '$remaining 天后到期',
        Color(dark ? 0xFFF2C078 : 0xFF925500),
        Color(dark ? 0xFF43321F : 0xFFFFF0D8),
      ),
      _ => (
        '有效期 $remaining 天',
        theme.colorScheme.onSurfaceVariant,
        theme.colorScheme.surfaceContainer,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: foreground,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

String _purchaseLabel(BuildContext context, DateTime date) =>
    '购入日期 ${MaterialLocalizations.of(context).formatFullDate(date)}';

class _ItemDetails extends StatefulWidget {
  const _ItemDetails({
    required this.item,
    required this.photos,
    required this.entries,
    required this.manager,
    required this.pickPhotos,
    required this.onChanged,
    required this.today,
    required this.onUpdate,
    this.reminders,
  });

  final ItemEntry item;
  final Future<List<Uint8List>> photos;
  final ItemEntries entries;
  final ManagedItemEntries? manager;
  final PickItemPhotos pickPhotos;
  final ValueChanged<ItemDraft> onChanged;
  final DateTime today;
  final Future<void> Function(ItemExpiry?) onUpdate;
  final Reminders? reminders;

  @override
  State<_ItemDetails> createState() => _ItemDetailsState();
}

class _ItemDetailsState extends State<_ItemDetails> {
  late ItemExpiry? _expiry = widget.item.expiry;
  late ItemEntry _item = widget.item;
  late Future<List<Uint8List>> _photos = widget.photos;
  int _photoRevision = 0;
  bool _saving = false;

  void _message(String message) {
    if (mounted) {
      showRememberToast(context, message);
    }
  }

  Future<void> _saveAndReschedule(Future<void> Function() action) async {
    final reminders = widget.reminders;
    if (reminders == null) {
      await action();
      return;
    }
    var written = false;
    try {
      await reminders.synchronize(
        update: () async {
          await action();
          written = true;
        },
      );
    } catch (_) {
      if (!written) rethrow;
      _message('物品已更新，提醒重排失败，请重新打开莫忘重试。');
    }
  }

  Future<void> _editItem(BuildContext source, List<Uint8List> photos) async {
    final saved = await Navigator.of(context).push<ItemDraft>(
      RememberZoomRoute(
        source,
        builder: (_) => ItemForm(
          entries: widget.entries,
          today: widget.today,
          initial: ItemDraft(
            name: _item.name,
            purchasedOn: _item.purchasedOn,
            expiry: _expiry,
            photos: photos,
          ),
          pickPhotos: widget.pickPhotos,
          update: (draft) => _saveAndReschedule(
            () => widget.manager!.updateItem(_item.id, draft),
          ),
        ),
      ),
    );
    if (saved == null || !mounted) return;
    setState(() {
      _item = ItemEntry(
        id: _item.id,
        name: saved.name,
        purchasedOn: saved.purchasedOn,
        expiry: saved.expiry,
      );
      _expiry = saved.expiry;
      _photos = SynchronousFuture(saved.photos);
      _photoRevision++;
    });
    widget.onChanged(saved);
  }

  Future<void> _deleteItem() async {
    final confirmed = await confirmRemoval(
      context,
      title: '删除这件物品？',
      message: '这件物品、它的照片及提醒会从本机删除。',
    );
    if (!confirmed || !mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await _saveAndReschedule(() => widget.manager!.deleteItem(_item.id));
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      _message('删除物品失败，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editExpiry() async {
    final purchased = _item.purchasedOn;
    if (purchased == null || purchased.isAfter(widget.today)) return;
    final reminders = widget.reminders;
    final selected = await pickItemExpiry(
      context,
      today: widget.today,
      purchasedOn: purchased,
      initial: _expiry,
    );
    if (selected == null || !mounted) return;
    setState(() => _saving = true);
    final onUpdate = widget.onUpdate;
    var written = false;
    Future<void> update() async {
      await onUpdate(selected.expiry);
      written = true;
      if (mounted) setState(() => _expiry = selected.expiry);
    }

    try {
      if (reminders == null) {
        await update();
      } else {
        await reminders.synchronize(update: update);
      }
    } catch (_) {
      if (mounted) {
        showRememberToast(
          context,
          written ? '到期日已保存，提醒重排失败，请重试' : '保存到期日失败，请重试',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('物品详情'),
          actions: [
            if (widget.manager != null)
              FutureBuilder(
                future: _photos,
                builder: (context, snapshot) => TextButton(
                  onPressed: _saving || !snapshot.hasData
                      ? null
                      : () => _editItem(context, snapshot.data!),
                  child: const Text('编辑'),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: FutureBuilder(
            future: _photos,
            builder: (context, snapshot) {
              final values = snapshot.data ?? [];
              final purchased = _item.purchasedOn;
              final validPurchase =
                  purchased != null && !purchased.isAfter(widget.today);
              final expiry = _expiry;
              final shelfLife = expiry?.shelfLife;
              final theme = Theme.of(context);
              final dates = MaterialLocalizations.of(context);
              final days = expiry?.date.difference(widget.today).inDays;
              return PageWidth(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (snapshot.hasError) const Text('照片读取失败，请重新打开物品'),
                    if (!snapshot.hasError && !snapshot.hasData)
                      const Center(child: CircularProgressIndicator()),
                    if (values.isNotEmpty)
                      _PhotoCarousel(
                        key: ValueKey(_photoRevision),
                        photos: values,
                      ),
                    Text(_item.name, style: theme.textTheme.headlineLarge),
                    if (purchased != null)
                      Text(
                        _purchaseLabel(context, purchased),
                        style: theme.textTheme.bodySmall,
                      ),
                    if (purchased != null && !validPurchase)
                      Text('购入日期晚于今天，请编辑校正', style: theme.textTheme.bodySmall),
                    if (days != null || validPurchase) ...[
                      const SizedBox(height: 16),
                      SurfaceGroup(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              children: [
                                Text(
                                  expiry?.statusOn(widget.today) ?? '已持有',
                                  style: theme.textTheme.bodySmall,
                                ),
                                Text(
                                  '${days?.abs() ?? widget.today.difference(purchased!).inDays} 天',
                                  style: theme.textTheme.displayMedium
                                      ?.copyWith(
                                        color: theme.colorScheme.onSurface,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    SurfaceGroup(
                      children: [
                        ListTile(
                          title: const Text('设置到期日'),
                          subtitle: Text(
                            !validPurchase
                                ? expiry == null
                                      ? '请先填写购入日期'
                                      : '${expiryLabel(context, expiry)} · 请先校正购入日期'
                                : expiry == null
                                ? '未设置到期日'
                                : expiryLabel(context, expiry),
                          ),
                          onTap: _saving || !validPurchase ? null : _editExpiry,
                          trailing: const Icon(Icons.chevron_right),
                        ),
                        if (shelfLife != null) ...[
                          const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            title: Text(
                              '保质期 ${shelfLife.amount} ${shelfLife.unit.label}',
                            ),
                            subtitle: Text(
                              '生产日期 ${dates.formatFullDate(shelfLife.producedOn)}',
                            ),
                          ),
                        ],
                        if (expiry != null && widget.reminders != null) ...[
                          const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            title: const Text('设置到期提醒'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _saving
                                ? null
                                : () => editReminder(
                                    context,
                                    widget.reminders!,
                                    (scope: ReminderScope.item, id: _item.id),
                                  ),
                          ),
                        ],
                      ],
                    ),
                    if (widget.manager != null) ...[
                      const SizedBox(height: 16),
                      SurfaceGroup(
                        children: [
                          ListTile(
                            leading: Icon(
                              Icons.delete_outline,
                              color: theme.colorScheme.error,
                            ),
                            title: Text(
                              '删除物品',
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                            onTap: _saving ? null : _deleteItem,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PhotoRoute extends MaterialPageRoute<void> {
  _PhotoRoute({
    required super.builder,
    required this.reduceMotion,
    required this.sourceVisible,
  }) : _heroEnabled = ValueNotifier(!reduceMotion && sourceVisible());

  final bool reduceMotion;
  final bool Function() sourceVisible;
  final ValueNotifier<bool> _heroEnabled;

  Duration get _duration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 320);

  @override
  Duration get transitionDuration => _duration;

  @override
  Duration get reverseTransitionDuration => _duration;

  @override
  bool didPop(void result) {
    _heroEnabled.value = !reduceMotion && sourceVisible();
    return super.didPop(result);
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => ValueListenableBuilder<bool>(
    valueListenable: _heroEnabled,
    child: super.buildPage(context, animation, secondaryAnimation),
    builder: (context, enabled, child) =>
        HeroMode(enabled: enabled, child: child!),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Theme.of(context).platform != TargetPlatform.android) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: _heroEnabled,
      child: child,
      builder: (context, enabled, child) => RememberAndroidTransitions(
        fadeOnly: !enabled,
      ).buildTransitions(this, context, animation, secondaryAnimation, child!),
    );
  }

  @override
  void dispose() {
    _heroEnabled.dispose();
    super.dispose();
  }
}

class _PhotoCarousel extends StatefulWidget {
  const _PhotoCarousel({super.key, required this.photos});
  final List<Uint8List> photos;

  @override
  State<_PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<_PhotoCarousel> {
  final _controller = PageController();
  final _hero = Object();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _move(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 290),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _expand(int index, BuildContext photoContext) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final photo = photoContext.findRenderObject();
    final carousel = context.findRenderObject();
    final viewport = carousel == null
        ? null
        : RenderAbstractViewport.maybeOf(carousel);
    bool sourceVisible() {
      if (!mounted ||
          _page != index ||
          photo is! RenderBox ||
          !photo.attached ||
          !photo.hasSize ||
          viewport == null ||
          !viewport.attached) {
        return false;
      }
      final photoRect = MatrixUtils.transformRect(
        photo.getTransformTo(viewport),
        photo.paintBounds,
      );
      return viewport.paintBounds.overlaps(photoRect);
    }

    Navigator.of(context).push<void>(
      _PhotoRoute(
        reduceMotion: reduceMotion,
        sourceVisible: sourceVisible,
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            systemOverlayStyle: SystemUiOverlayStyle.light,
            title: Text(
              '物品照片 ${index + 1}',
              style: const TextStyle(color: Colors.white),
            ),
          ),
          body: Hero(
            tag: (_hero, index),
            child: InteractiveViewer(
              maxScale: 5,
              child: SizedBox.expand(
                child: Image.memory(
                  widget.photos[index],
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Text(
                    '照片无法显示',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              children: [
                PageView.builder(
                  controller: _controller,
                  itemCount: widget.photos.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) => Builder(
                    builder: (photoContext) => GestureDetector(
                      onTap: () => _expand(index, photoContext),
                      child: Hero(
                        tag: (_hero, index),
                        child: Image.memory(
                          widget.photos[index],
                          fit: BoxFit.cover,
                          semanticLabel: '放大物品照片 ${index + 1}',
                          errorBuilder: (_, _, _) =>
                              const Center(child: Text('照片无法显示')),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_page > 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: CircleAction(
                      label: '上一张照片',
                      icon: Icons.chevron_left,
                      onPressed: () => _move(_page - 1),
                    ),
                  ),
                if (_page < widget.photos.length - 1)
                  Align(
                    alignment: Alignment.centerRight,
                    child: CircleAction(
                      label: '下一张照片',
                      icon: Icons.chevron_right,
                      onPressed: () => _move(_page + 1),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (widget.photos.length > 1)
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (var index = 0; index < widget.photos.length; index++)
                  Semantics(
                    selected: _page == index,
                    child: IconButton(
                      tooltip: '查看照片 ${index + 1}',
                      onPressed: () => _move(index),
                      icon: Container(
                        key: _page == index
                            ? ValueKey('current-photo-${index + 1}')
                            : null,
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _page == index
                              ? colors.primary
                              : colors.outlineVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 18),
      ],
    );
  }
}
