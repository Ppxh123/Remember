import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../app/remember_ui.dart';

Future<DateTime?> pickGregorianDate(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime today,
  DateTime? firstDate,
  DateTime? lastDate,
}) => showRememberSheet<DateTime>(
  context,
  builder: (_) => _GregorianPicker(
    initialDate: initialDate,
    today: today,
    firstDate: firstDate,
    lastDate: lastDate,
  ),
);

class PickerSheet extends StatelessWidget {
  const PickerSheet({
    super.key,
    required this.title,
    required this.body,
    required this.onDone,
  });

  final String title;
  final Widget body;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(title: title, onDone: onDone),
      const SizedBox(height: 12),
      body,
    ],
  );
}

class _GregorianPicker extends StatefulWidget {
  const _GregorianPicker({
    required this.initialDate,
    required this.today,
    this.firstDate,
    this.lastDate,
  });
  final DateTime initialDate;
  final DateTime today;
  final DateTime? firstDate;
  final DateTime? lastDate;

  @override
  State<_GregorianPicker> createState() => _GregorianPickerState();
}

class _GregorianPickerState extends State<_GregorianPicker> {
  late final _first = widget.firstDate == null
      ? DateTime(1)
      : _local(widget.firstDate!);
  late final _last = widget.lastDate == null
      ? DateTime(9999, 12, 31)
      : _local(widget.lastDate!);
  late DateTime _date = _bounded(_local(widget.initialDate));
  int _calendarRevision = 0;
  bool _wheel = false;

  DateTime _local(DateTime date) => DateTime(date.year, date.month, date.day);

  DateTime _bounded(DateTime date) {
    if (date.isBefore(_first)) return _first;
    return date.isAfter(_last) ? _last : date;
  }

  void _changeDate({int? year, int? month, int? day}) {
    final y = year ?? _date.year;
    final m = month ?? _date.month;
    setState(
      () => _date = _bounded(
        DateTime(y, m, (day ?? _date.day).clamp(1, DateTime(y, m + 1, 0).day)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PickerSheet(
    title: '选择日期',
    onDone: () => Navigator.pop(
      context,
      DateTime.utc(_date.year, _date.month, _date.day),
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RememberSegments<bool>(
          values: const {false: '日历', true: '滚轮'},
          selected: _wheel,
          onSelect: (value) => setState(() => _wheel = value),
        ),
        const SizedBox(height: 12),
        RememberAnimatedSize(
          alignment: Alignment.topCenter,
          child: _wheel
              ? Row(
                  children: [
                    Expanded(
                      child: DateWheel(
                        label: '年份',
                        first: _first.year,
                        last: _last.year,
                        value: _date.year,
                        suffix: '年',
                        onChanged: (year) => _changeDate(year: year),
                      ),
                    ),
                    Expanded(
                      child: DateWheel(
                        label: '月份',
                        first: _date.year == _first.year ? _first.month : 1,
                        last: _date.year == _last.year ? _last.month : 12,
                        value: _date.month,
                        suffix: '月',
                        onChanged: (month) => _changeDate(month: month),
                      ),
                    ),
                    Expanded(
                      child: DateWheel(
                        label: '日期',
                        first:
                            _date.year == _first.year &&
                                _date.month == _first.month
                            ? _first.day
                            : 1,
                        last:
                            _date.year == _last.year &&
                                _date.month == _last.month
                            ? _last.day
                            : DateTime(_date.year, _date.month + 1, 0).day,
                        value: _date.day,
                        suffix: '日',
                        onChanged: (day) => _changeDate(day: day),
                      ),
                    ),
                  ],
                )
              : _RememberMonthCalendar(
                  key: ValueKey(_calendarRevision),
                  selected: _date,
                  currentDate: _local(widget.today),
                  firstDate: _first,
                  lastDate: _last,
                  onDateChanged: (date) => setState(() => _date = date),
                ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _local(widget.today).isBefore(_first)
                ? null
                : () => setState(() {
                    _date = _bounded(_local(widget.today));
                    _calendarRevision++;
                  }),
            child: const Text('回到今天'),
          ),
        ),
      ],
    ),
  );
}

class _RememberMonthCalendar extends StatefulWidget {
  const _RememberMonthCalendar({
    super.key,
    required this.selected,
    required this.currentDate,
    required this.firstDate,
    required this.lastDate,
    required this.onDateChanged,
  });

  final DateTime selected;
  final DateTime currentDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onDateChanged;

  @override
  State<_RememberMonthCalendar> createState() => _RememberMonthCalendarState();
}

class _RememberMonthCalendarState extends State<_RememberMonthCalendar> {
  late var _month = DateTime(widget.selected.year, widget.selected.month);
  var _swipe = 0.0;
  var _direction = 1.0;

  DateTime _offsetMonth(int offset) =>
      DateTime(_month.year, _month.month + offset);

  bool _canShow(DateTime month) {
    final first = DateTime(widget.firstDate.year, widget.firstDate.month);
    final last = DateTime(widget.lastDate.year, widget.lastDate.month);
    return !month.isBefore(first) && !month.isAfter(last);
  }

  void _move(int offset) {
    final target = _offsetMonth(offset);
    if (!_canShow(target)) return;
    setState(() {
      _direction = offset.toDouble();
      _month = target;
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final firstDay = localizations.firstDayOfWeekIndex;
    final leading = (_month.weekday % 7 - firstDay + 7) % 7;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final monthGrid = Column(
      key: ValueKey(_month),
      children: [
        for (var week = 0; week < 6; week++)
          Row(
            children: [
              for (var weekday = 0; weekday < 7; weekday++)
                Expanded(
                  child: _day(context, week * 7 + weekday - leading + 1, days),
                ),
            ],
          ),
      ],
    );

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: localizations.previousMonthTooltip,
              icon: const Icon(Icons.chevron_left),
              onPressed: _canShow(_offsetMonth(-1)) ? () => _move(-1) : null,
            ),
            Expanded(
              child: Text(
                localizations.formatMonthYear(_month),
                key: const ValueKey('remember-calendar-month'),
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: localizations.nextMonthTooltip,
              icon: const Icon(Icons.chevron_right),
              onPressed: _canShow(_offsetMonth(1)) ? () => _move(1) : null,
            ),
          ],
        ),
        Row(
          children: [
            for (var weekday = 0; weekday < 7; weekday++)
              Expanded(
                child: Text(
                  localizations.narrowWeekdays[(firstDay + weekday) % 7],
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        GestureDetector(
          onHorizontalDragStart: (_) => _swipe = 0,
          onHorizontalDragUpdate: (details) => _swipe += details.delta.dx,
          onHorizontalDragCancel: () => _swipe = 0,
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (_swipe.abs() >= 48) {
              _move(_swipe < 0 ? 1 : -1);
            } else if (velocity.abs() >= 450) {
              _move(velocity < 0 ? 1 : -1);
            }
            _swipe = 0;
          },
          child: reduced
              ? monthGrid
              : ClipRect(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final incoming = child.key == ValueKey(_month);
                      return SlideTransition(
                        position: animation.drive(
                          Tween(
                            begin: Offset(
                              .11 * _direction * (incoming ? 1 : -1),
                              0,
                            ),
                            end: Offset.zero,
                          ),
                        ),
                        child: FadeTransition(
                          opacity: animation,
                          child: IgnorePointer(
                            ignoring: !incoming,
                            child: ExcludeSemantics(
                              excluding: !incoming,
                              child: child,
                            ),
                          ),
                        ),
                      );
                    },
                    child: monthGrid,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _day(BuildContext context, int day, int lastDay) {
    if (day < 1 || day > lastDay) return const SizedBox(height: 46);
    final date = DateTime(_month.year, _month.month, day);
    final localizations = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = DateUtils.isSameDay(date, widget.selected);
    final today = DateUtils.isSameDay(date, widget.currentDate);
    final enabled =
        !date.isBefore(widget.firstDate) && !date.isAfter(widget.lastDate);
    return Semantics(
      label: localizations.formatFullDate(date),
      selected: selected,
      button: true,
      enabled: enabled,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? () => widget.onDateChanged(date) : null,
        child: SizedBox(
          height: 46,
          child: Center(
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              width: selected ? 37 : 34,
              height: selected ? 37 : 34,
              alignment: Alignment.center,
              child: SizedBox.expand(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected ? colors.primary : Colors.transparent,
                    border: today && !selected
                        ? Border.all(color: colors.outlineVariant)
                        : null,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: ExcludeSemantics(
                      child: Text(
                        localizations.formatDecimal(day),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: selected
                              ? colors.onPrimary
                              : enabled
                              ? colors.onSurface
                              : colors.onSurface.withValues(alpha: .38),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DateWheel extends StatefulWidget {
  const DateWheel({
    super.key,
    required this.label,
    required this.first,
    required this.last,
    required this.value,
    this.suffix = '',
    this.formatValue,
    required this.onChanged,
  });
  final String label;
  final int first;
  final int last;
  final int value;
  final String suffix;
  final String Function(int)? formatValue;
  final ValueChanged<int> onChanged;

  @override
  State<DateWheel> createState() => _DateWheelState();
}

class _DateWheelState extends State<DateWheel> {
  late final controller = FixedExtentScrollController(
    initialItem: widget.value - widget.first,
  );

  @override
  void didUpdateWidget(DateWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value && oldWidget.first == widget.first) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients) return;
      final index = widget.value - widget.first;
      if (controller.selectedItem != index) controller.jumpToItem(index);
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final size = MediaQuery.textScalerOf(context).scale(16);
    final extent = (size + 20).clamp(44.0, 72.0);
    return Semantics(
      label: widget.label,
      child: SizedBox(
        height: extent * 4,
        child: CupertinoTheme(
          data: CupertinoThemeData(brightness: theme.brightness),
          child: CupertinoPicker.builder(
            key: ValueKey(widget.label),
            scrollController: controller,
            itemExtent: extent,
            childCount: widget.last - widget.first + 1,
            selectionOverlay: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest.withValues(alpha: .18),
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            onSelectedItemChanged: (index) {
              final value = widget.first + index;
              if (value >= widget.first &&
                  value <= widget.last &&
                  value != widget.value) {
                widget.onChanged(value);
              }
            },
            itemBuilder: (context, index) => Center(
              child: Text(
                widget.formatValue?.call(widget.first + index) ??
                    '${widget.first + index}${widget.suffix}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: widget.first + index == widget.value
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
