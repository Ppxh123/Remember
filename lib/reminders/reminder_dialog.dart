import 'package:flutter/cupertino.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTextThemeData,
        CupertinoTheme,
        CupertinoThemeData;
import 'package:flutter/material.dart';

import '../app/remember_ui.dart';
import 'reminders.dart';

typedef ReminderEdit = ({ReminderOptions? options});

Future<ReminderEdit?> chooseReminder(
  BuildContext context,
  ReminderOptions? current,
) => showRememberSheet<ReminderEdit>(
  context,
  builder: (_) => _ReminderDialog(current: current),
);

Future<bool> editReminder(
  BuildContext context,
  Reminders reminders,
  ReminderKey key,
) async {
  try {
    final current = await reminders.read(key);
    if (!context.mounted) return false;
    final selected = await chooseReminder(context, current);
    if (selected == null || !context.mounted) return false;
    final result = await reminders.save(key, selected.options);
    final message = reminderFeedback(result);
    if (context.mounted && message != null) {
      showRememberToast(context, message);
    }
    return result == ReminderSaveResult.saved;
  } catch (_) {
    if (context.mounted) {
      showRememberToast(context, '无法安排提醒，请重试');
    }
    return false;
  }
}

String? reminderFeedback(ReminderSaveResult result) => switch (result) {
  ReminderSaveResult.saved => null,
  ReminderSaveResult.denied => '通知权限未开启，提醒未启用',
  ReminderSaveResult.passed => '该提醒时间已过，请选择未来时间',
};

String reminderSummary(BuildContext context, ReminderOptions? options) {
  if (options == null) return '未设置';
  final time = TimeOfDay(
    hour: options.hour,
    minute: options.minute,
  ).format(context);
  return options.leadDays == 0
      ? '当天 · $time'
      : '提前 ${options.leadDays} 天 · $time';
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({this.current});
  final ReminderOptions? current;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  late bool _enabled = widget.current != null;
  late TimeOfDay _at = TimeOfDay(
    hour: widget.current?.hour ?? 9,
    minute: widget.current?.minute ?? 0,
  );
  late final _lead = TextEditingController(
    text: '${widget.current?.leadDays ?? 0}',
  );
  String? _error;

  @override
  void dispose() {
    _lead.dispose();
    super.dispose();
  }

  void _save() {
    if (!_enabled) {
      Navigator.pop(context, (options: null as ReminderOptions?));
      return;
    }
    final leadDays = int.tryParse(_lead.text.trim());
    if (leadDays == null || leadDays < 0 || leadDays > 3652058) {
      setState(() => _error = '请输入有效的提前天数');
      return;
    }
    Navigator.pop(context, (
      options: ReminderOptions(
        leadDays: leadDays,
        hour: _at.hour,
        minute: _at.minute,
      ),
    ));
  }

  Future<void> _chooseTime() async {
    FocusScope.of(context).unfocus();
    final time = await showRememberSheet<TimeOfDay>(
      context,
      builder: (_) => _ReminderTimeSheet(initial: _at),
    );
    if (mounted && time != null) setState(() => _at = time);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SheetHeader(title: '设置提醒', onDone: _save),
      const SizedBox(height: 12),
      SurfaceGroup(
        children: [
          RememberSwitchTile(
            title: const Text('启用提醒'),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
          RememberAnimatedSize(
            alignment: Alignment.topCenter,
            child: !_enabled
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      const Divider(indent: 16, endIndent: 16),
                      ListTile(
                        title: const Text('提醒时间'),
                        trailing: Text(_at.format(context)),
                        onTap: _chooseTime,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: FilterStrip<int?>(
                          values: const {0: '当天', 1: '1 天', 3: '3 天', 7: '7 天'},
                          selected: int.tryParse(_lead.text),
                          onSelect: (value) => setState(() {
                            _lead.text = value.toString();
                            _error = null;
                          }),
                        ),
                      ),
                      TextField(
                        controller: _lead,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: '提前天数',
                          errorText: _error,
                        ),
                        onChanged: (_) => setState(() => _error = null),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    ],
  );
}

class _ReminderTimeSheet extends StatefulWidget {
  const _ReminderTimeSheet({required this.initial});

  final TimeOfDay initial;

  @override
  State<_ReminderTimeSheet> createState() => _ReminderTimeSheetState();
}

class _ReminderTimeSheetState extends State<_ReminderTimeSheet> {
  late TimeOfDay _selected = widget.initial;

  Future<void> _enterTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: _selected,
      initialEntryMode: TimePickerEntryMode.input,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (mounted && time != null) Navigator.pop(context, time);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rowHeight = (MediaQuery.textScalerOf(context).scale(16) + 20).clamp(
      44.0,
      72.0,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: '选择时间',
          onDone: () => Navigator.pop(context, _selected),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: rowHeight * 4,
          child: CupertinoTheme(
            data: CupertinoThemeData(
              brightness: theme.brightness,
              textTheme: CupertinoTextThemeData(
                dateTimePickerTextStyle: theme.textTheme.bodyLarge,
              ),
            ),
            child: CupertinoDatePicker(
              mode: CupertinoDatePickerMode.time,
              use24hFormat: true,
              itemExtent: rowHeight,
              initialDateTime: DateTime(
                2000,
                1,
                1,
                widget.initial.hour,
                widget.initial.minute,
              ),
              onDateTimeChanged: (date) =>
                  _selected = TimeOfDay.fromDateTime(date),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _enterTime,
            icon: const Icon(Icons.keyboard_outlined),
            label: const Text('键盘输入'),
          ),
        ),
      ],
    );
  }
}
