import 'dart:io';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/services.dart';

import '../app/remember_ui.dart';
import '../calendar/app_time_zone.dart';
import '../reminders/reminder_dialog.dart';
import '../reminders/reminders.dart';
import 'date_entries.dart';
import 'date_form.dart';
import 'date_share_page.dart';
import 'lunar_date.dart';

enum _DateOrder { nearest, farthest, name }

class _PinnedDateLongPress extends ReorderableDragStartListener {
  const _PinnedDateLongPress({
    required super.index,
    required super.enabled,
    required super.child,
  });

  @override
  MultiDragGestureRecognizer createRecognizer() =>
      DelayedMultiDragGestureRecognizer(
        delay: const Duration(milliseconds: 420),
        debugOwner: this,
      );
}

class DatePage extends StatefulWidget {
  const DatePage({
    required this.entries,
    required this.today,
    required this.timeZone,
    this.reminders,
    super.key,
  });

  final DateEntries entries;
  final DateTime today;
  final AppTimeZone timeZone;
  final Reminders? reminders;

  @override
  State<DatePage> createState() => _DatePageState();
}

class _DatePageState extends State<DatePage> {
  late Future<({List<DateEntry> dates, DatePins pins, Set<int> reminders})>
  _entries = _read();
  bool _savingPins = false;
  bool _reordering = false;

  ManagedDateEntries? get _managed => switch (widget.entries) {
    final ManagedDateEntries repository => repository,
    _ => null,
  };

  Future<({List<DateEntry> dates, DatePins pins, Set<int> reminders})>
  _read() async {
    final dates = await widget.entries.read();
    final pins =
        await _managed?.readDatePins() ?? (ids: const <int>[], manual: false);
    Set<int> reminders = const {};
    try {
      reminders =
          await widget.reminders?.enabledForScope(ReminderScope.date) ??
          const {};
    } catch (_) {
      // A problem reading reminder status should not block the date list.
    }
    return (dates: dates, pins: pins, reminders: reminders);
  }

  final _search = TextEditingController();
  final _scroll = ScrollController();
  bool _searching = false;
  bool _showPast = false;
  DateEntryType? _type;
  _DateOrder _order = _DateOrder.nearest;

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reload() {
    final entries = _read();
    setState(() {
      _entries = entries;
    });
  }

  Future<void> _addDate(BuildContext source) async {
    final manager = _managed;
    final reminders = widget.reminders;
    int? createdId;
    Widget form(BuildContext context) => DateForm(
      today: widget.today,
      save: manager == null
          ? widget.entries.add
          : (entry) async {
              createdId = await manager.createDate(entry);
            },
      onReminderSaved: manager == null || reminders == null
          ? null
          : (edit) async {
              if (edit.options == null) return null;
              return reminderFeedback(
                await reminders.save((
                  scope: ReminderScope.date,
                  id: createdId!,
                ), edit.options),
              );
            },
    );
    final route = RememberZoomRoute<DateEntry>(source, builder: form);
    final saved = await Navigator.of(context).push(route);
    if (saved == null) return;
    await route.completed;
    if (mounted) _reload();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) _search.clear();
    });
    if (_searching && _scroll.hasClients && _scroll.offset > 0) {
      _scroll.jumpTo(0);
    }
  }

  Future<void> _chooseOrder() async {
    final selected = await showChoices(
      context,
      title: '日期排序',
      options: const {
        _DateOrder.nearest: '最近优先',
        _DateOrder.farthest: '最远优先',
        _DateOrder.name: '按名称排序',
      },
      selected: _order,
    );
    if (selected != null && mounted) setState(() => _order = selected);
  }

  int _days(DateEntry entry) =>
      entry.occurrenceFor(widget.today).difference(widget.today).inDays;

  Future<void> _open(
    BuildContext source,
    DateEntry entry,
    DatePins pins,
  ) async {
    final route = RememberZoomRoute<bool>(
      source,
      builder: (_) => _DateDetails(
        initial: entry,
        today: widget.today,
        manager: _managed,
        reminders: widget.reminders,
        pins: pins,
        onChanged: () {
          if (mounted) {
            HapticFeedback.selectionClick();
            _reload();
          }
        },
      ),
    );
    final deleted = await Navigator.of(context).push(route);
    if (deleted != true) return;
    await route.completed;
    if (mounted) {
      HapticFeedback.selectionClick();
      _reload();
    }
  }

  Future<void> _reorder(
    List<DateEntry> pins,
    int oldIndex,
    int newIndex,
  ) async {
    final manager = _managed;
    if (manager == null || _savingPins || oldIndex == newIndex) return;
    final order = [for (final pin in pins) pin.id!];
    order.insert(newIndex, order.removeAt(oldIndex));
    final previous = _entries;
    setState(() => _savingPins = true);
    try {
      final data = await previous;
      if (!mounted || _entries != previous) return;
      final optimistic = SynchronousFuture((
        dates: data.dates,
        pins: (ids: order, manual: true),
        reminders: data.reminders,
      ));
      setState(() {
        _entries = optimistic;
      });
      try {
        await manager.writeDatePins((ids: order, manual: true));
        if (mounted) HapticFeedback.selectionClick();
      } catch (_) {
        if (mounted && _entries == optimistic) {
          setState(() {
            _entries = previous;
          });
        }
        rethrow;
      }
    } catch (_) {
      if (mounted) showRememberToast(context, '保存置顶顺序失败，请重试');
    } finally {
      if (mounted) setState(() => _savingPins = false);
    }
  }

  ({Widget? hero, List<Widget> rows}) _content(
    AsyncSnapshot<({List<DateEntry> dates, DatePins pins, Set<int> reminders})>
    snapshot,
  ) {
    if (snapshot.hasError) {
      return (
        hero: null,
        rows: [TextButton(onPressed: _reload, child: const Text('读取失败，重试'))],
      );
    }
    final data = snapshot.data;
    if (data == null) {
      return (
        hero: null,
        rows: [const Center(child: CircularProgressIndicator())],
      );
    }
    final entries = data.dates;
    final pins = data.pins;
    final remaining = {for (final entry in entries) entry: _days(entry)};
    final chronological = entries.indexed.toList()
      ..sort((a, b) {
        final days = remaining[a.$2]!.compareTo(remaining[b.$2]!);
        return days == 0 ? a.$1.compareTo(b.$1) : days;
      });
    final byId = {for (final entry in entries) entry.id: entry};
    final pinnedIds = pins.ids.toSet();
    final pinned = pins.manual
        ? pins.ids.map((id) => byId[id]).nonNulls.toList()
        : [
            for (final (_, entry) in chronological)
              if (pinnedIds.contains(entry.id)) entry,
          ];
    final next =
        pinned.firstOrNull ??
        chronological
            .where((value) => remaining[value.$2]! >= 0)
            .firstOrNull
            ?.$2;
    final query = _search.text.trim().toLowerCase();
    bool matches(DateEntry entry) {
      return (_type == null || entry.type == _type) &&
          entry.title.toLowerCase().contains(query);
    }

    final matching = chronological.where(
      (value) => !pinnedIds.contains(value.$2.id) && matches(value.$2),
    );
    final shownPins = pinned.where(matches).toList();
    final canReorder = _type == null && query.isEmpty;
    final future = matching
        .where((value) => remaining[value.$2]! >= 0)
        .toList();
    final past = matching.where((value) => remaining[value.$2]! < 0).toList();
    if (_order != _DateOrder.nearest) {
      future.sort((a, b) {
        final primary = _order == _DateOrder.farthest
            ? remaining[b.$2]!.compareTo(remaining[a.$2]!)
            : a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase());
        return primary == 0 ? a.$1.compareTo(b.$1) : primary;
      });
    }
    past.sort((a, b) {
      final days = remaining[b.$2]!.compareTo(remaining[a.$2]!);
      return days == 0 ? a.$1.compareTo(b.$1) : days;
    });
    final sortingPins = _reordering && canReorder && shownPins.isNotEmpty;
    final results = [
      if (entries.isEmpty)
        RememberEmptyState(
          icon: Icons.event_available_outlined,
          title: '还没有日期条目',
          description: '记录一个值得记住的日子。',
          actionLabel: '添加日期',
          onAction: _addDate,
        ),
      if (shownPins.isNotEmpty) ...[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('置顶', style: Theme.of(context).textTheme.titleMedium),
            if (pinned.length > 1)
              TextButton.icon(
                onPressed: !canReorder || _savingPins
                    ? null
                    : () => setState(() => _reordering = !_reordering),
                icon: const Icon(Icons.sort, size: 18),
                label: Text(_reordering && canReorder ? '完成' : '排序置顶'),
              ),
          ],
        ),
        if (!canReorder && pinned.length > 1)
          Text('清除筛选后可调整置顶顺序。', style: Theme.of(context).textTheme.bodySmall),
        if (canReorder && shownPins.length > 1)
          SliverReorderableList(
            onReorderStart: (_) => HapticFeedback.selectionClick(),
            proxyDecorator: (child, _, animation) {
              if (MediaQuery.disableAnimationsOf(context)) return child;
              return AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, child) {
                  final lift = Curves.easeOutCubic.transform(animation.value);
                  return Transform.scale(
                    scale: 1 + .025 * lift,
                    child: Material(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerLowest,
                      elevation: 3 * lift,
                      borderRadius: BorderRadius.circular(14),
                      child: child,
                    ),
                  );
                },
              );
            },
            itemCount: shownPins.length,
            onReorderItem: (oldIndex, newIndex) =>
                _reorder(shownPins, oldIndex, newIndex),
            itemBuilder: (context, index) {
              final entry = shownPins[index];
              return Material(
                key: ValueKey(entry.id),
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.vertical(
                  top: index == 0 ? const Radius.circular(16) : Radius.zero,
                  bottom: index == shownPins.length - 1
                      ? const Radius.circular(16)
                      : Radius.zero,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  alignment: AlignmentDirectional.centerEnd,
                  children: [
                    _PinnedDateLongPress(
                      index: index,
                      enabled: !_savingPins,
                      child: ColoredBox(
                        color: Colors.transparent,
                        child: _dateRow(
                          entry,
                          pins,
                          reminded: data.reminders.contains(entry.id),
                          reordering: sortingPins,
                        ),
                      ),
                    ),
                    if (sortingPins)
                      PositionedDirectional(
                        end: 14,
                        child: ReorderableDragStartListener(
                          index: index,
                          enabled: !_savingPins,
                          child: Semantics(
                            label: '拖动调整 ${entry.title} 的置顶顺序',
                            child: const SizedBox.square(
                              dimension: 48,
                              child: ColoredBox(
                                color: Colors.transparent,
                                child: Center(child: Icon(Icons.drag_handle)),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          )
        else
          _group(shownPins, pins, data.reminders),
        const SizedBox(height: 6),
      ],
      if (entries.isNotEmpty &&
          future.isEmpty &&
          past.isEmpty &&
          shownPins.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 36),
          child: Center(child: Text('没有符合条件的日期')),
        ),
      if (future.isNotEmpty) ...[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('即将到来', style: Theme.of(context).textTheme.titleMedium),
            TextButton.icon(
              onPressed: _chooseOrder,
              icon: const Icon(Icons.sort, size: 18),
              label: const Text('排序'),
            ),
          ],
        ),
        _group(future.map((value) => value.$2), pins, data.reminders),
      ],
      if (past.isNotEmpty) ...[
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('已过去 · ${past.length}'),
          trailing: Icon(_showPast ? Icons.expand_less : Icons.expand_more),
          onTap: () => setState(() => _showPast = !_showPast),
        ),
        RememberAnimatedSize(
          alignment: Alignment.topCenter,
          child: _showPast
              ? _group(past.map((value) => value.$2), pins, data.reminders)
              : const SizedBox.shrink(),
        ),
      ],
    ];
    return (
      hero: next == null
          ? null
          : _DateHero(
              entry: next,
              today: widget.today,
              pinned: pinnedIds.contains(next.id),
              onOpen: (source) => _open(source, next, pins),
            ),
      rows: [
        _dateFilters(),
        if (results.any((result) => result is SliverReorderableList))
          ...results
        else
          _DateResultTransition(
            result: (
              _type,
              query,
              entries.isEmpty,
              shownPins.length,
              future.length,
              past.length,
            ),
            children: results,
          ),
      ],
    );
  }

  Widget _dateFilters() => FilterStrip<DateEntryType?>(
    values: const {
      null: '全部',
      DateEntryType.birthday: '生日',
      DateEntryType.anniversary: '纪念日',
      DateEntryType.oneTime: '一次性',
    },
    selected: _type,
    onSelect: (type) => setState(() => _type = type),
  );

  Widget _group(
    Iterable<DateEntry> entries,
    DatePins pins,
    Set<int> reminderIds,
  ) => SurfaceGroup(
    children: [
      for (final (index, entry) in entries.indexed) ...[
        if (index > 0) const Divider(indent: 64, endIndent: 14),
        _dateRow(entry, pins, reminded: reminderIds.contains(entry.id)),
      ],
    ],
  );

  Widget _dateRow(
    DateEntry entry,
    DatePins pins, {
    required bool reminded,
    bool reordering = false,
  }) {
    final theme = Theme.of(context);
    final occurrence = entry.occurrenceFor(widget.today);
    final date =
        entry.lunarDate?.monthDayLabel ??
        '${occurrence.month}月${occurrence.day}日';
    final days = _days(entry);
    final count = theme.textTheme.titleMedium?.copyWith(
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Builder(
      builder: (source) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(switch (entry.type) {
            DateEntryType.birthday => Icons.card_giftcard,
            DateEntryType.anniversary => Icons.favorite_border,
            DateEntryType.oneTime => Icons.event_outlined,
          }, size: 21),
        ),
        title: Text(entry.title),
        subtitle: Text(
          '$date · ${entry.type.label} · ${reminded ? '提醒' : '未提醒'}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (days == 0)
              Text('今天', style: count)
            else
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${days.abs()}', style: count),
                    TextSpan(text: days > 0 ? ' 天' : ' 天前'),
                  ],
                ),
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(width: 4),
            if (reordering)
              const SizedBox.square(dimension: 48)
            else
              const Icon(Icons.chevron_right, size: 17),
          ],
        ),
        onTap: reordering ? null : () => _open(source, entry, pins),
      ),
    );
  }

  Iterable<Widget> _dateSlivers(List<Widget> content) sync* {
    const padding = EdgeInsets.symmetric(horizontal: 20);
    var rows = <Widget>[];
    for (final section in content) {
      if (section is SliverReorderableList) {
        if (rows.isNotEmpty) {
          yield SliverPadding(
            padding: padding,
            sliver: SliverList.list(children: rows),
          );
        }
        yield SliverPadding(padding: padding, sliver: section);
        rows = [];
      } else {
        rows.add(section);
      }
    }
    if (rows.isNotEmpty) {
      yield SliverPadding(
        padding: padding,
        sliver: SliverList.list(children: rows),
      );
    }
  }

  Widget _header(BuildContext context) {
    const compactHeight = 52.0;
    final theme = Theme.of(context);
    final searchLabel = _searching ? '关闭搜索' : '搜索日期';
    final searchIcon = _searching ? Icons.close : Icons.search;
    final expanded = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: PageHeader(
        title: '日期',
        caption:
            '${MaterialLocalizations.of(context).formatMediumDate(widget.today)} · ${widget.timeZone.label}',
        actions: [
          CircleAction(
            label: searchLabel,
            icon: searchIcon,
            onPressed: _toggleSearch,
          ),
          CircleAction(
            label: '添加日期',
            icon: Icons.add,
            onOpen: _addDate,
            primary: true,
          ),
        ],
      ),
    );
    return SliverResizingHeader(
      minExtentPrototype: const SizedBox(height: compactHeight),
      maxExtentPrototype: _HeaderExtent(child: expanded),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final expandedOpacity =
              ((constraints.maxHeight - compactHeight) / 38.0).clamp(0.0, 1.0);
          final compactOpacity = 1 - expandedOpacity;
          final compactActive = compactOpacity >= .5;
          final scale = MediaQuery.disableAnimationsOf(context)
              ? 1.0
              : .93 + .07 * expandedOpacity;
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (expandedOpacity > 0)
                  IgnorePointer(
                    ignoring: compactActive,
                    child: ExcludeSemantics(
                      excluding: compactActive,
                      child: ExcludeFocus(
                        excluding: compactActive,
                        child: Opacity(
                          opacity: expandedOpacity,
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: Transform.scale(
                              scale: scale,
                              alignment: Alignment.topCenter,
                              child: expanded,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (compactOpacity > 0)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: compactHeight,
                    child: IgnorePointer(
                      ignoring: !compactActive,
                      child: ExcludeSemantics(
                        excluding: !compactActive,
                        child: ExcludeFocus(
                          excluding: !compactActive,
                          child: Opacity(
                            opacity: compactOpacity,
                            child: Material(
                              color: theme.colorScheme.surface,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Text(
                                    '日期',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 12,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: searchLabel,
                                            onPressed: _toggleSearch,
                                            icon: Icon(searchIcon),
                                          ),
                                          const SizedBox(width: 6),
                                          Builder(
                                            builder: (source) => IconButton(
                                              tooltip: '新建日期',
                                              onPressed: () => _addDate(source),
                                              icon: const Icon(Icons.add),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PageWidth(
    child: FutureBuilder(
      future: _entries,
      builder: (context, snapshot) {
        final content = _content(snapshot);
        return CustomScrollView(
          controller: _scroll,
          slivers: [
            _header(context),
            if (content.hero case final hero?)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                sliver: SliverToBoxAdapter(child: hero),
              ),
            if (_searching)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                sliver: SliverToBoxAdapter(
                  child: SearchField(
                    hint: '搜索日期',
                    controller: _search,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
            ..._dateSlivers(content.rows),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        );
      },
    ),
  );
}

// The sliver measures this copy and paints the live header separately.
class _HeaderExtent extends SingleChildRenderObjectWidget {
  const _HeaderExtent({required super.child});

  @override
  RenderProxyBox createRenderObject(BuildContext context) => RenderProxyBox();

  @override
  SingleChildRenderObjectElement createElement() => _HeaderExtentElement(this);
}

class _HeaderExtentElement extends SingleChildRenderObjectElement {
  _HeaderExtentElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {}
}

class _DateResultTransition extends StatelessWidget {
  const _DateResultTransition({required this.result, required this.children});

  final Object result;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      key: ValueKey(result),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    if (MediaQuery.disableAnimationsOf(context)) return content;
    return RememberAnimatedSize(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: const Cubic(.2, .78, .25, 1),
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
        child: content,
      ),
    );
  }
}

class _DateDetails extends StatefulWidget {
  const _DateDetails({
    required this.initial,
    required this.today,
    required this.manager,
    required this.reminders,
    required this.pins,
    required this.onChanged,
  });

  final DateEntry initial;
  final DateTime today;
  final ManagedDateEntries? manager;
  final Reminders? reminders;
  final DatePins pins;
  final VoidCallback onChanged;

  @override
  State<_DateDetails> createState() => _DateDetailsState();
}

class _DateDetailsState extends State<_DateDetails> {
  late DateEntry _entry = widget.initial;
  late DatePins _pins = widget.pins;
  bool _working = false;
  late Future<ReminderOptions?>? _reminder = _readReminder();

  Future<ReminderOptions?>? _readReminder() {
    final id = _entry.id;
    return id == null
        ? null
        : widget.reminders?.read((scope: ReminderScope.date, id: id));
  }

  Future<void> _changeReminder(Reminders reminders) async {
    final saved = await editReminder(context, reminders, (
      scope: ReminderScope.date,
      id: _entry.id!,
    ));
    if (saved && mounted) {
      final current = _readReminder();
      setState(() {
        _reminder = current;
      });
      widget.onChanged();
    }
  }

  bool get _isPinned => _pins.ids.contains(_entry.id);
  bool get _canManage => widget.manager != null && _entry.id != null;

  void _message(String text) {
    if (!mounted) return;
    showRememberToast(context, text);
  }

  Future<void> _edit(BuildContext source) async {
    if (_working) return;
    setState(() => _working = true);
    final id = _entry.id!;
    final reminders = widget.reminders;
    final key = (scope: ReminderScope.date, id: id);
    ReminderOptions? initialReminder;
    try {
      initialReminder = await reminders?.read(key);
    } catch (_) {
      _message('读取提醒失败，请重试');
      return;
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (!mounted) return;
    final saved = await Navigator.of(context).push<DateEntry>(
      RememberZoomRoute(
        source.mounted ? source : null,
        builder: (context) => DateForm(
          initial: _entry,
          initialReminder: initialReminder,
          onReminderSaved: reminders == null
              ? null
              : (edit) async =>
                    reminderFeedback(await reminders.save(key, edit.options)),
          today: widget.today,
          save: (draft) =>
              _writeAndReschedule(() => widget.manager!.updateDate(id, draft)),
        ),
      ),
    );
    if (saved != null && mounted) {
      setState(
        () => _entry = switch (saved.lunarDate) {
          final original? => DateEntry.lunar(
            id: id,
            title: saved.title,
            type: saved.type,
            originalDate: original,
          ),
          _ => DateEntry(
            id: id,
            title: saved.title,
            targetDate: saved.targetDate,
            type: saved.type,
          ),
        },
      );
      final current = _readReminder();
      setState(() {
        _reminder = current;
      });
      widget.onChanged();
    }
  }

  Future<void> _writeAndReschedule(Future<void> Function() action) async {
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
      _message('记录已更新，提醒重排失败，请重新打开莫忘重试。');
    }
  }

  Future<void> _togglePin() async {
    final id = _entry.id!;
    final pins = (
      ids: _isPinned
          ? _pins.ids.where((value) => value != id).toList()
          : [..._pins.ids, id],
      manual: _pins.manual,
    );
    setState(() => _working = true);
    try {
      await widget.manager!.writeDatePins(pins);
      if (mounted) {
        setState(() => _pins = pins);
        widget.onChanged();
      }
    } catch (_) {
      _message('保存置顶失败，请重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirmRemoval(
      context,
      title: '删除这条日期？',
      message: '这条日期及其提醒会从本机删除。',
    );
    if (!confirmed || !mounted || _working) return;
    setState(() => _working = true);
    try {
      await _writeAndReschedule(() => widget.manager!.deleteDate(_entry.id!));
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      _message('删除日期失败，请重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    final reminders = widget.reminders;
    final canRemind = reminders != null && reminders.supports(entry);
    final theme = Theme.of(context);
    final formatDate = MaterialLocalizations.of(context).formatFullDate;
    return PopScope(
      canPop: !_working,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('日期详情'),
          actions: [
            if (_canManage)
              Builder(
                builder: (source) => TextButton(
                  onPressed: _working ? null : () => _edit(source),
                  child: const Text('编辑'),
                ),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: PageWidth(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _DateHero(
                  entry: entry,
                  today: widget.today,
                  detail: true,
                  pinned: _isPinned,
                ),
                const SizedBox(height: 16),
                if (entry.type == DateEntryType.birthday) ...[
                  _BirthdayMetrics(
                    entry: entry,
                    occurrence: entry.occurrenceFor(widget.today),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_canManage || canRemind || Platform.isAndroid) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_canManage)
                        Expanded(
                          child: _DateActionButton(
                            label: _isPinned ? '取消置顶' : '置顶',
                            icon: _isPinned
                                ? Icons.push_pin
                                : Icons.push_pin_outlined,
                            onTap: _working ? null : _togglePin,
                          ),
                        ),
                      if (canRemind)
                        Expanded(
                          child: _DateActionButton(
                            label: '提醒',
                            icon: Icons.notifications_none,
                            onTap: _working
                                ? null
                                : () => _changeReminder(reminders),
                          ),
                        ),
                      if (Platform.isAndroid)
                        Expanded(
                          child: _DateActionButton(
                            label: '分享 / 存图',
                            icon: Icons.ios_share,
                            onOpen: _working
                                ? null
                                : (source) => Navigator.of(context).push<void>(
                                    RememberZoomRoute(
                                      source,
                                      builder: (_) => DateSharePage(
                                        entry: entry,
                                        today: widget.today,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text('日期信息', style: theme.textTheme.bodySmall),
                ),
                SurfaceGroup(
                  children: [
                    ListTile(
                      leading: Icon(switch (entry.type) {
                        DateEntryType.birthday => Icons.card_giftcard,
                        DateEntryType.anniversary => Icons.favorite_border,
                        DateEntryType.oneTime => Icons.event_outlined,
                      }),
                      title: const Text('条目类型'),
                      subtitle: Text(
                        '${entry.type.label} · ${entry.calendar.label}',
                      ),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.calendar_month_outlined),
                      title: const Text('原始日期'),
                      subtitle: Text(
                        entry.lunarDate?.label ?? formatDate(entry.targetDate),
                      ),
                    ),
                    if (canRemind) ...[
                      const Divider(indent: 16, endIndent: 16),
                      FutureBuilder<ReminderOptions?>(
                        future: _reminder,
                        builder: (context, snapshot) => ListTile(
                          leading: const Icon(Icons.notifications_none),
                          title: const Text('设置提醒'),
                          subtitle: Text(
                            snapshot.hasError
                                ? '读取提醒失败'
                                : reminderSummary(context, snapshot.data),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _working
                              ? null
                              : () => _changeReminder(reminders),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_canManage) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text('管理', style: theme.textTheme.bodySmall),
                  ),
                  SurfaceGroup(
                    children: [
                      ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: theme.colorScheme.error,
                        ),
                        title: Text(
                          '删除日期',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                        onTap: _working ? null : _delete,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateActionButton extends StatelessWidget {
  const _DateActionButton({
    required this.label,
    required this.icon,
    this.onTap,
    this.onOpen,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final ValueChanged<BuildContext>? onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: Material(
      borderRadius: BorderRadius.circular(17),
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen == null ? onTap : () => onOpen!(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 22),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _BirthdayMetrics extends StatelessWidget {
  const _BirthdayMetrics({required this.entry, required this.occurrence});

  final DateEntry entry;
  final DateTime occurrence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final birth = entry.targetDate;
    final age =
        entry.yearOfOccurrence(occurrence) -
        (entry.lunarDate?.year ?? birth.year);
    final zodiacYear =
        entry.lunarDate?.year ?? LunarDate.fromGregorian(birth)?.year;
    const animals = '鼠牛虎兔龙蛇马羊猴鸡狗猪';
    const boundaries = [20, 19, 21, 20, 21, 22, 23, 23, 23, 24, 23, 22];
    const signs = [
      '摩羯',
      '水瓶',
      '双鱼',
      '白羊',
      '金牛',
      '双子',
      '巨蟹',
      '狮子',
      '处女',
      '天秤',
      '天蝎',
      '射手',
      '摩羯',
    ];
    final sign =
        signs[birth.month - (birth.day < boundaries[birth.month - 1] ? 1 : 0)];
    return Row(
      children: [
        for (final (index, (value, label)) in [
          ('$age 岁', '目标日年龄'),
          (zodiacYear == null ? '—' : animals[(zodiacYear - 2020) % 12], '生肖'),
          ('$sign座', '星座'),
        ].indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: SurfaceGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      Text(
                        value,
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        label,
                        style: theme.textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DateHero extends StatelessWidget {
  const _DateHero({
    required this.entry,
    required this.today,
    this.detail = false,
    this.pinned = false,
    this.onOpen,
  });

  final DateEntry entry;
  final DateTime today;
  final bool detail;
  final bool pinned;
  final ValueChanged<BuildContext>? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final occurrence = entry.occurrenceFor(today);
    final days = occurrence.difference(today).inDays;
    final number = days == 0 ? '今天' : '${days.abs()}';
    final narrow = MediaQuery.sizeOf(context).width <= 380;
    final numberSize = detail ? (narrow ? 88.0 : 96.0) : (narrow ? 72.0 : 80.0);
    return RememberPress(
      enabled: onOpen != null,
      child: Material(
        animationDuration: Duration.zero,
        color: theme.colorScheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(25),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen == null ? null : () => onOpen!(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!detail)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        pinned ? '置顶 · 重点日期' : '最近的日期',
                        style: theme.textTheme.bodySmall,
                      ),
                      Icon(
                        pinned ? Icons.push_pin_outlined : Icons.event_outlined,
                        size: 17,
                      ),
                    ],
                  )
                else
                  Text(
                    '${entry.type.label} · ${entry.calendar.label}${pinned ? ' · 已置顶' : ''}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                const SizedBox(height: 18),
                if (detail) ...[
                  Text(
                    entry.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 22),
                  ),
                  if (days != 0) ...[
                    const SizedBox(height: 5),
                    Text(
                      days > 0 ? '还有' : '已过',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ] else
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: entry.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 19,
                          ),
                        ),
                        if (days != 0)
                          TextSpan(
                            text: days > 0 ? '  还有' : '  已过',
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: number,
                              style: TextStyle(
                                color: theme.colorScheme.onSurface,
                                fontSize: days == 0
                                    ? numberSize * .65
                                    : numberSize,
                                height: 1.06,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                letterSpacing: days == 0 ? 0 : -2,
                              ),
                            ),
                            if (days != 0)
                              TextSpan(
                                text: '  天',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontSize: detail ? 20 : null,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        semanticsLabel: switch (days) {
                          > 0 => '还有 $days 天',
                          0 => '今天',
                          _ => '已过 ${days.abs()} 天',
                        },
                      ),
                    ),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              MaterialLocalizations.of(
                                context,
                              ).formatFullDate(occurrence),
                              textAlign: TextAlign.center,
                              style: detail
                                  ? theme.textTheme.bodyMedium
                                  : theme.textTheme.bodySmall,
                            ),
                            if (detail && entry.lunarDate != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                '农历原始日期 · ${entry.lunarDate!.label}',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (onOpen != null)
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Icon(Icons.chevron_right, size: 17),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
