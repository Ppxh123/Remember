import 'package:flutter/material.dart';

import '../app/remember_theme.dart';
import '../calendar/app_time_zone.dart';
import '../reminders/reminders.dart';
import 'date_detail.dart';
import 'date_entries.dart';
import 'date_form.dart';

enum _DateSort {
  nearest('最近优先'),
  farthest('最远优先'),
  name('按名称');

  const _DateSort(this.label);
  final String label;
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
  late Future<List<DateEntry>> _entries = widget.entries.read();
  late Future<DatePins> _savedPins = _readPins();
  final _search = TextEditingController();
  bool _showSearch = false;
  bool _showPast = true;
  bool _savingPins = false;
  DateEntryType? _filter;
  _DateSort _sort = _DateSort.nearest;

  DateEntryEditor? get _editor => switch (widget.entries) {
    final DateEntryEditor editor => editor,
    _ => null,
  };

  Future<DatePins> _readPins() async =>
      await _editor?.readDatePins() ?? (ids: const <int>[], manual: false);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _entries = widget.entries.read();
    _savedPins = _readPins();
  });

  Future<void> _addDate() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DateForm(today: widget.today, save: widget.entries.add),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  int _days(DateEntry entry) =>
      entry.occurrenceFor(widget.today).difference(widget.today).inDays;

  int _nearest(DateEntry a, DateEntry b) => _days(a).compareTo(_days(b));

  Future<void> _writePins(DatePins pins) async {
    final editor = _editor;
    if (editor == null || _savingPins) {
      throw StateError('Date pins are not writable at this time');
    }
    setState(() => _savingPins = true);
    try {
      await editor.writeDatePins(pins);
      if (mounted) {
        setState(() {
          _savedPins = Future.value(pins);
        });
      }
    } finally {
      if (mounted) setState(() => _savingPins = false);
    }
  }

  Future<void> _reorderPins(
    List<DateEntry> pinned,
    int oldIndex,
    int newIndex,
  ) async {
    final ids = pinned.map((entry) => entry.id!).toList();
    ids.insert(newIndex, ids.removeAt(oldIndex));
    try {
      await _writePins((ids: ids, manual: true));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('保存置顶失败，请重试')));
      }
    }
  }

  Future<void> _open(DateEntry entry, DatePins pins) async {
    final id = entry.id;
    final editor = _editor;
    final editable = id != null && editor != null;
    final pinned = pins.ids.contains(id);
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DateDetail(
          entry: entry,
          today: widget.today,
          pinned: pinned,
          reminders: widget.reminders,
          togglePin: editable
              ? (selected) async {
                  final stored = await editor.readDatePins();
                  final ids = stored.ids.where((value) => value != id).toList();
                  if (selected) ids.add(id);
                  await _writePins((
                    ids: ids,
                    manual: stored.manual && ids.isNotEmpty,
                  ));
                }
              : null,
          update: editable ? (draft) => editor.updateDate(id, draft) : null,
          delete: editable ? () => editor.deleteDate(id) : null,
        ),
      ),
    );
    if (changed == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: FutureBuilder(
        future: _entries,
        builder: (context, snapshot) => FutureBuilder(
          future: _savedPins,
          builder: (context, pinSnapshot) {
            final entries = snapshot.data;
            final pins = pinSnapshot.data;
            return ListView(
              padding: pagePadding,
              children: [
                PageHeading(
                  '日期',
                  caption: Wrap(
                    spacing: 8,
                    children: [
                      Text(
                        MaterialLocalizations.of(
                          context,
                        ).formatMediumDate(widget.today),
                      ),
                      Text(widget.timeZone.label),
                    ],
                  ),
                  actions: [
                    PageAction(
                      '搜索日期',
                      Icons.search,
                      () => setState(() {
                        _showSearch = !_showSearch;
                        if (!_showSearch) _search.clear();
                      }),
                    ),
                    PageAction('添加日期', Icons.add, _addDate, primary: true),
                  ],
                ),
                if (_showSearch)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: TextField(
                      controller: _search,
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: '搜索日期',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                const SizedBox(height: 16),
                if (snapshot.hasError || pinSnapshot.hasError)
                  TextButton(onPressed: _reload, child: const Text('读取失败，重试'))
                else if (entries == null || pins == null)
                  const Center(child: CircularProgressIndicator())
                else
                  ..._sections(context, entries, pins),
              ],
            );
          },
        ),
      ),
    ),
  );

  List<Widget> _sections(
    BuildContext context,
    List<DateEntry> entries,
    DatePins pins,
  ) {
    final byId = {
      for (final entry in entries)
        if (entry.id != null) entry.id: entry,
    };
    final orderedPins = pins.ids.map((id) => byId[id]).nonNulls.toList();
    if (!pins.manual) orderedPins.sort(_nearest);
    final upcoming = entries.where((entry) => _days(entry) >= 0).toList()
      ..sort(_nearest);
    final hero = orderedPins.firstOrNull ?? upcoming.firstOrNull;
    final query = _search.text.trim().toLowerCase();
    bool matches(DateEntry entry) =>
        (_filter == null || _filter == entry.type) &&
        entry.title.toLowerCase().contains(query);
    final matchingPins = orderedPins.where(matches).toList();
    final others = entries.where(
      (entry) => !pins.ids.contains(entry.id) && matches(entry),
    );
    final future = others.where((entry) => _days(entry) >= 0).toList()
      ..sort(switch (_sort) {
        _DateSort.nearest => _nearest,
        _DateSort.farthest => (a, b) => _nearest(b, a),
        _DateSort.name => (a, b) => a.title.compareTo(b.title),
      });
    final past = others.where((entry) => _days(entry) < 0).toList()
      ..sort((a, b) => _nearest(b, a));
    final canDrag = query.isEmpty && _filter == null && !_savingPins;
    Widget row(DateEntry entry, {Widget? trailing}) => _DateRow(
      entry: entry,
      today: widget.today,
      trailing: trailing,
      onOpen: () => _open(entry, pins),
    );

    return [
      if (hero != null)
        DateCountdownCard(
          entry: hero,
          today: widget.today,
          label: orderedPins.isEmpty ? '最近的日期' : '置顶 · 重点日期',
          pinned: orderedPins.isNotEmpty,
          onTap: () => _open(hero, pins),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(
          spacing: 7,
          children: [
            ChoiceChip(
              label: const Text('全部'),
              selected: _filter == null,
              onSelected: (_) => setState(() => _filter = null),
            ),
            for (final type in [
              DateEntryType.birthday,
              DateEntryType.anniversary,
              DateEntryType.oneTime,
            ])
              ChoiceChip(
                label: Text(type == DateEntryType.oneTime ? '一次性' : type.label),
                selected: _filter == type,
                onSelected: (value) =>
                    setState(() => _filter = value ? type : null),
              ),
          ],
        ),
      ),
      if (matchingPins.isNotEmpty) ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('置顶'),
          trailing: canDrag && matchingPins.length > 1
              ? const Text('长按拖动排序')
              : null,
        ),
        Card(
          child: ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (oldIndex, newIndex) {
              if (canDrag) _reorderPins(matchingPins, oldIndex, newIndex);
            },
            children: [
              for (final (index, entry) in matchingPins.indexed)
                ReorderableDelayedDragStartListener(
                  key: ValueKey(entry.id),
                  index: index,
                  enabled: canDrag && matchingPins.length > 1,
                  child: Column(
                    children: [
                      if (index > 0) const Divider(height: 1, indent: 62),
                      row(
                        entry,
                        trailing: canDrag && matchingPins.length > 1
                            ? const Icon(
                                Icons.drag_handle,
                                semanticLabel: '长按拖动排序',
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('即将到来'),
        trailing: PopupMenuButton<_DateSort>(
          tooltip: '排序',
          initialValue: _sort,
          onSelected: (value) => setState(() => _sort = value),
          itemBuilder: (_) => [
            for (final sort in _DateSort.values)
              PopupMenuItem(value: sort, child: Text(sort.label)),
          ],
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Text(_sort.label),
          ),
        ),
      ),
      if (future.isNotEmpty)
        _group(future.map(row))
      else if (matchingPins.isEmpty && past.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
            child: Column(
              children: [
                const Icon(Icons.event_outlined, size: 32),
                const SizedBox(height: 12),
                Text(entries.isEmpty ? '还没有日期条目' : '没有匹配日期'),
                if (entries.isEmpty)
                  TextButton(onPressed: _addDate, child: const Text('新建日期')),
              ],
            ),
          ),
        ),
      if (past.isNotEmpty) ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('已过去 ${past.length}'),
          trailing: Icon(_showPast ? Icons.expand_less : Icons.expand_more),
          onTap: () => setState(() => _showPast = !_showPast),
        ),
        if (_showPast) _group(past.map(row)),
      ],
    ];
  }

  Widget _group(Iterable<Widget> rows) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const Divider(height: 1, indent: 62),
          row,
        ],
      ],
    ),
  );
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.entry,
    required this.today,
    required this.onOpen,
    this.trailing,
  });
  final DateEntry entry;
  final DateTime today;
  final VoidCallback onOpen;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    final occurrence = entry.occurrenceFor(today);
    final days = occurrence.difference(today).inDays;
    final theme = Theme.of(context);
    final countdown = Text(
      dateCountdownLabel(days),
      textAlign: TextAlign.end,
      style: theme.textTheme.bodySmall?.copyWith(
        color: days < 0
            ? theme.colorScheme.onSurfaceVariant
            : theme.colorScheme.onSurface,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(15) > 20;
    return ListTile(
      onTap: onOpen,
      leading: IconTile(switch (entry.type) {
        DateEntryType.birthday => Icons.cake_outlined,
        DateEntryType.anniversary => Icons.favorite_border,
        DateEntryType.oneTime => Icons.event_outlined,
      }),
      title: Text(entry.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (entry.type.repeats)
            Text('${entry.type.label} · ${entry.calendar.label}'),
          Text(dates.formatFullDate(occurrence)),
          if (entry.type.repeats)
            Text(
              '原始日期 ${entry.lunarDate?.label ?? dates.formatFullDate(entry.targetDate)}',
            ),
          if (compact) countdown,
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 104),
              child: countdown,
            ),
          trailing ?? const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
