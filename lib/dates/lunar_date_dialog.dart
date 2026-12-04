import 'package:flutter/material.dart';

import '../app/remember_ui.dart';
import 'date_picker_sheet.dart';
import 'lunar_date.dart';

Future<LunarDate?> pickLunarDate(BuildContext context, LunarDate? initial) =>
    showRememberSheet<LunarDate>(
      context,
      builder: (_) => LunarDateDialog(initialDate: initial),
    );

class LunarDateDialog extends StatefulWidget {
  const LunarDateDialog({this.initialDate, super.key});
  final LunarDate? initialDate;

  @override
  State<LunarDateDialog> createState() => _LunarDateDialogState();
}

class _LunarDateDialogState extends State<LunarDateDialog> {
  late int _year = widget.initialDate?.year ?? LunarDate.firstYear;
  late int _month = widget.initialDate?.month ?? 1;
  late int _day = widget.initialDate?.day ?? 1;
  late bool _leap = widget.initialDate?.isLeapMonth ?? false;

  int? get _leapDays => LunarDate.daysInMonth(_year, _month, isLeapMonth: true);
  int get _days => LunarDate.daysInMonth(_year, _month, isLeapMonth: _leap)!;

  void _change({int? year, int? month, int? day, bool? leap}) => setState(() {
    _year = year ?? _year;
    _month = month ?? _month;
    _leap = _leapDays != null && (leap ?? _leap);
    _day = (day ?? _day).clamp(1, _days);
  });

  @override
  Widget build(BuildContext context) => PickerSheet(
    title: '选择农历日期',
    onDone: () => Navigator.pop(
      context,
      LunarDate(year: _year, month: _month, day: _day, isLeapMonth: _leap),
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DateWheel(
                label: '农历年份',
                first: LunarDate.firstYear,
                last: LunarDate.lastYear,
                value: _year,
                suffix: '年',
                onChanged: (year) => _change(year: year),
              ),
            ),
            Expanded(
              child: DateWheel(
                label: '农历月份',
                first: 1,
                last: 12,
                value: _month,
                formatValue: (month) => LunarDate.monthLabel(
                  month,
                  isLeapMonth: _leap && month == _month,
                ),
                onChanged: (month) => _change(month: month),
              ),
            ),
            Expanded(
              child: DateWheel(
                label: '农历日',
                first: 1,
                last: _days,
                value: _day,
                formatValue: LunarDate.dayLabel,
                onChanged: (day) => _change(day: day),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SurfaceGroup(
          children: [
            RememberSwitchTile(
              title: const Text('闰月'),
              subtitle: _leapDays == null ? const Text('该年没有这个闰月') : null,
              value: _leap,
              onChanged: _leapDays == null
                  ? null
                  : (value) => _change(leap: value),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '支持 1901–2100 年的农历日期。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}
