import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/remember_ui.dart';
import '../reminders/reminder_dialog.dart';
import '../reminders/reminders.dart';
import 'date_entries.dart';
import 'date_picker_sheet.dart';
import 'lunar_date.dart';
import 'lunar_date_dialog.dart';

class DateForm extends StatefulWidget {
  const DateForm({
    required this.today,
    required this.save,
    this.initial,
    this.initialReminder,
    this.onReminderSaved,
    super.key,
  });

  final DateTime today;
  final DateEntry? initial;
  final ReminderOptions? initialReminder;
  final Future<String?> Function(ReminderEdit)? onReminderSaved;
  final Future<void> Function(DateEntry entry) save;

  @override
  State<DateForm> createState() => _DateFormState();
}

class _DateFormState extends State<DateForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initial?.title);
  late DateTime _targetDate = widget.initial?.targetDate ?? widget.today;
  late DateEntryType _type = widget.initial?.type ?? DateEntryType.oneTime;
  late DateEntryCalendar _calendar =
      widget.initial?.calendar ?? DateEntryCalendar.gregorian;
  late LunarDate? _lunarDate = widget.initial?.lunarDate;
  bool _saving = false;
  bool _saveFailed = false;
  ReminderEdit? _reminder;

  ReminderOptions? get _currentReminder =>
      _reminder == null ? widget.initialReminder : _reminder!.options;

  bool get _needsLunarDate =>
      _calendar == DateEntryCalendar.lunar && _lunarDate == null;

  void _changeCalendar(DateEntryCalendar selected) {
    if (selected == _calendar) return;
    switch (selected) {
      case DateEntryCalendar.gregorian:
        _targetDate = _lunarDate?.gregorianDate ?? _targetDate;
      case DateEntryCalendar.lunar:
        _lunarDate = LunarDate.fromGregorian(_targetDate);
    }
    _calendar = selected;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    if (_calendar == DateEntryCalendar.lunar) {
      final picked = await pickLunarDate(context, _lunarDate);
      if (picked != null && mounted) setState(() => _lunarDate = picked);
      return;
    }

    final picked = await pickGregorianDate(
      context,
      initialDate: _targetDate,
      today: widget.today,
    );

    if (picked != null && mounted) setState(() => _targetDate = picked);
  }

  Future<void> _chooseReminder() async {
    FocusScope.of(context).unfocus();
    final result = await chooseReminder(context, _currentReminder);
    if (mounted && result != null) setState(() => _reminder = result);
  }

  Future<void> _save() async {
    if (_saving || _needsLunarDate || !_form.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _saveFailed = false;
    });

    late final DateEntry entry;
    try {
      final title = _title.text.trim();
      entry = _calendar == DateEntryCalendar.lunar
          ? DateEntry.lunar(
              title: title,
              type: _type,
              originalDate: _lunarDate!,
            )
          : DateEntry(title: title, targetDate: _targetDate, type: _type);
      await widget.save(entry);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
      return;
    }

    String? reminderError;
    if (_reminder case final edit?) {
      try {
        reminderError = await widget.onReminderSaved?.call(edit);
      } catch (_) {
        reminderError = '日期已保存，无法安排提醒，请重试';
      }
    }
    if (mounted) {
      if (reminderError != null) {
        showRememberToast(context, reminderError);
      }
      HapticFeedback.lightImpact();
      Navigator.of(context).pop(entry);
    }
  }

  Future<void> _chooseCalendar() async {
    final calendar = await showChoices(
      context,
      title: '历法',
      options: {
        for (final option in DateEntryCalendar.values) option: option.label,
      },
      selected: _calendar,
    );
    if (calendar != null && mounted) setState(() => _changeCalendar(calendar));
  }

  void _chooseType(DateEntryType type) => setState(() {
    _type = type;
    if (!type.repeats) _changeCalendar(DateEntryCalendar.gregorian);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: 70,
          leading: RememberPress.button(
            TextButton(
              onPressed: _saving ? null : () => Navigator.maybePop(context),
              child: const Text('取消'),
            ),
          ),
          title: Text(widget.initial == null ? '新建日期' : '编辑日期'),
          actions: [
            RememberPress.button(
              TextButton(
                onPressed: _saving || _needsLunarDate ? null : _save,
                child: Text(_saving ? '正在保存' : '保存'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: PageWidth(
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  SurfaceGroup(
                    children: [
                      RememberNameField(
                        controller: _title,
                        enabled: !_saving,
                        hint: _type == DateEntryType.birthday
                            ? '输入寿星名字'
                            : '输入日期名称',
                        validator: (value) =>
                            (value?.trim().isEmpty ?? true) ? '请输入日期名称' : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  RememberSegments<DateEntryType>(
                    values: const {
                      DateEntryType.oneTime: '一次性',
                      DateEntryType.birthday: '生日',
                      DateEntryType.anniversary: '纪念日',
                    },
                    selected: _type,
                    onSelect: _saving ? null : _chooseType,
                  ),
                  const SizedBox(height: 18),
                  Text('日期', style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  RememberAnimatedSize(
                    alignment: Alignment.topCenter,
                    child: SurfaceGroup(
                      children: [
                        if (_type.repeats) ...[
                          ListTile(
                            title: const Text('历法'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _calendar.label,
                                  style: theme.textTheme.bodySmall,
                                ),
                                const Icon(Icons.chevron_right, size: 18),
                              ],
                            ),
                            onTap: _saving ? null : _chooseCalendar,
                          ),
                          const Divider(indent: 16, endIndent: 16),
                        ],
                        ListTile(
                          title: Text(
                            _calendar == DateEntryCalendar.lunar
                                ? '农历日期'
                                : '目标日期',
                          ),
                          subtitle: Text(
                            _calendar == DateEntryCalendar.lunar
                                ? _lunarDate?.label ?? '请选择 1901–2100 年的农历日期'
                                : MaterialLocalizations.of(
                                    context,
                                  ).formatFullDate(_targetDate),
                          ),
                          trailing: const Icon(Icons.chevron_right, size: 18),
                          onTap: _saving ? null : _pickDate,
                        ),
                      ],
                    ),
                  ),
                  if (widget.onReminderSaved != null) ...[
                    const SizedBox(height: 16),
                    Text('提醒', style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    SurfaceGroup(
                      children: [
                        ListTile(
                          title: const Text('提醒'),
                          subtitle: Text(
                            reminderSummary(context, _currentReminder),
                          ),
                          trailing: const Icon(Icons.chevron_right, size: 18),
                          onTap: _saving ? null : _chooseReminder,
                        ),
                      ],
                    ),
                  ],
                  if (_type.repeats)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        '生日和纪念日按录入时选择的历法逐年重复。',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (_saveFailed)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          '保存失败，请重试',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
