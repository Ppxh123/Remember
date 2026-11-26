import 'package:flutter/services.dart';

import 'app_time_zone.dart';

const _calendar = MethodChannel('io.github.ppxh123.remember/device_calendar');
const _clockEvents = EventChannel('io.github.ppxh123.remember/clock_changes');

Future<DateTime> deviceInstantAt(DateTime date, int hour, int minute) async {
  final milliseconds = await _calendar.invokeMethod<int>('instantAt', [
    date.year,
    date.month,
    date.day,
    hour,
    minute,
  ]);
  if (milliseconds == null) throw StateError('Device calendar unavailable');
  return DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
}

final deviceTimeChanges = _clockEvents.receiveBroadcastStream().map<void>(
  (_) {},
);

Future<CalendarDay> deviceDayAt(DateTime instant) async {
  // Native order: Gregorian year, month, day, then next day start in epoch milliseconds.
  final parts = await _calendar.invokeListMethod<int>(
    'dayAt',
    instant.millisecondsSinceEpoch,
  );
  if (parts == null || parts.length != 4) {
    throw StateError('Device calendar unavailable');
  }
  return (
    date: DateTime.utc(parts[0], parts[1], parts[2]),
    nextStart: DateTime.fromMillisecondsSinceEpoch(parts[3], isUtc: true),
  );
}
