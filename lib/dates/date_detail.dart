import 'package:flutter/material.dart';
import 'package:lunar/lunar.dart';

import '../app/remember_theme.dart';
import '../reminders/reminder_dialog.dart';
import '../reminders/reminders.dart';
import 'date_entries.dart';
import 'date_form.dart';
import 'lunar_date.dart';
import 'share_card_page.dart';

String dateCountdownLabel(int days) => switch (days) {
  > 0 => '还有 $days 天',
  0 => '今天',
  _ => '已过 ${days.abs()} 天',
};

class DateCountdownCard extends StatelessWidget {
  const DateCountdownCard({
    required this.entry,
    required this.today,
    required this.label,
    this.pinned = false,
    this.onTap,
    super.key,
  });

  final DateEntry entry;
  final DateTime today;
  final String label;
  final bool pinned;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final occurrence = entry.occurrenceFor(today);
    final days = occurrence.difference(today).inDays;
    final numberStyle = theme.textTheme.headlineSmall!.copyWith(
      fontSize: onTap == null ? 88 : 76,
      height: 1.06,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      color: theme.colorScheme.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(label, style: theme.textTheme.bodySmall),
                  ),
                  Icon(
                    pinned ? Icons.push_pin_outlined : Icons.event_outlined,
                    size: 19,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(text: entry.title),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 3),
              Text(
                days < 0
                    ? '已过'
                    : days == 0
                    ? '日期已到'
                    : '还有',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              Semantics(
                label: dateCountdownLabel(days),
                excludeSemantics: true,
                child: Text.rich(
                  TextSpan(
                    text: days == 0 ? '今天' : days.abs().toString(),
                    children: [
                      if (days != 0)
                        TextSpan(text: ' 天', style: theme.textTheme.bodyMedium),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: numberStyle,
                ),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  text: MaterialLocalizations.of(
                    context,
                  ).formatFullDate(occurrence),
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DateDetail extends StatefulWidget {
  const DateDetail({
    required this.entry,
    required this.today,
    required this.pinned,
    this.reminders,
    this.togglePin,
    this.update,
    this.delete,
    super.key,
  });

  final DateEntry entry;
  final DateTime today;
  final bool pinned;
  final Reminders? reminders;
  final Future<void> Function(bool)? togglePin;
  final Future<void> Function(DateEntry)? update;
  final Future<void> Function()? delete;

  @override
  State<DateDetail> createState() => _DateDetailState();
}

class _DateDetailState extends State<DateDetail> {
  bool _busy = false;
  late bool _pinned = widget.pinned;

  Future<void> _togglePin(Future<void> Function(bool) save) async {
    setState(() => _busy = true);
    try {
      await save(!_pinned);
      if (mounted) setState(() => _pinned = !_pinned);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('保存置顶失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply(
    Future<void> Function() action, {
    bool reschedule = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    var written = false;
    try {
      final reminders = widget.reminders;
      if (reschedule && reminders != null) {
        await reminders.synchronize(
          update: () async {
            await action();
            written = true;
          },
        );
      } else {
        await action();
        written = true;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(written ? '记录已保存，提醒重排失败' : '操作失败，请重试')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (written) Navigator.pop(context, true);
      }
    }
  }

  Future<void> _edit(Future<void> Function(DateEntry) update) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DateForm(
          today: widget.today,
          initial: widget.entry,
          save: (entry) async {
            final reminders = widget.reminders;
            if (reminders == null) {
              await update(entry);
              return;
            }
            var written = false;
            try {
              await reminders.synchronize(
                update: () async {
                  await update(entry);
                  written = true;
                },
              );
            } catch (_) {
              if (!written) rethrow;
              if (mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('日期已保存，提醒重排失败')));
              }
            }
          },
        ),
      ),
    );
    if (mounted && saved == true) Navigator.pop(context, true);
  }

  Future<void> _confirmDelete(Future<void> Function() delete) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条日期？'),
        content: const Text('日期及其提醒将从本机移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _apply(delete, reschedule: true);
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final reminders = widget.reminders;
    final edit = widget.update;
    final pin = widget.togglePin;
    final delete = widget.delete;
    final dates = MaterialLocalizations.of(context);
    final birth = entry.targetDate;
    final solar = entry.type == DateEntryType.birthday
        ? Solar.fromYmd(birth.year, birth.month, birth.day)
        : null;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('日期详情')),
        body: SafeArea(
          child: ListView(
            padding: pagePadding,
            children: [
              DateCountdownCard(
                entry: entry,
                today: widget.today,
                label: entry.type.label,
                pinned: _pinned,
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('原始日期'),
                      subtitle: Text(
                        entry.lunarDate?.label ?? dates.formatFullDate(birth),
                      ),
                    ),
                    if (solar != null) ...[
                      if (!birth.isAfter(widget.today))
                        ListTile(
                          title: const Text('已满年龄'),
                          trailing: Text('${_age(entry)} 岁'),
                        ),
                      if (LunarDate.fromGregorian(birth) != null)
                        ListTile(
                          title: const Text('生肖'),
                          trailing: Text(solar.getLunar().getYearShengXiao()),
                        ),
                      ListTile(
                        title: const Text('星座'),
                        trailing: Text('${solar.getXingZuo()}座'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Column(
                  children: [
                    if (edit != null)
                      ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: const Text('编辑日期'),
                        onTap: _busy ? null : () => _edit(edit),
                      ),
                    if (reminders != null && reminders.supports(entry))
                      ListTile(
                        leading: const Icon(Icons.notifications_outlined),
                        title: const Text('设置提醒'),
                        onTap: _busy
                            ? null
                            : () => editReminder(context, reminders, (
                                scope: ReminderScope.date,
                                id: entry.id!,
                              )),
                      ),
                    if (pin != null)
                      ListTile(
                        leading: const Icon(Icons.push_pin_outlined),
                        title: Text(_pinned ? '取消置顶' : '置顶日期'),
                        onTap: _busy ? null : () => _togglePin(pin),
                      ),
                    ListTile(
                      leading: const Icon(Icons.ios_share),
                      title: const Text('分享或保存图片'),
                      onTap: _busy
                          ? null
                          : () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => ShareCardPage(
                                  entry: entry,
                                  today: widget.today,
                                ),
                              ),
                            ),
                    ),
                    if (delete != null)
                      ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        title: const Text('删除日期'),
                        onTap: _busy ? null : () => _confirmDelete(delete),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _age(DateEntry entry) {
    final today = widget.today;
    final year = entry.yearOfOccurrence(today);
    final birthYear = entry.lunarDate?.year ?? entry.targetDate.year;
    final next = entry.occurrenceFor(today);
    return year - birthYear - (entry.yearOfOccurrence(next) > year ? 1 : 0);
  }
}
