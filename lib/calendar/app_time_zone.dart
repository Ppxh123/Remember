enum AppTimeZone {
  beijing('北京时间'),
  device('跟随手机时区');

  const AppTimeZone(this.label);

  final String label;
}

abstract interface class AppTimeZoneStore {
  Future<AppTimeZone> readTimeZone();
  Future<void> writeTimeZone(AppTimeZone timeZone);
}

typedef CalendarDay = ({DateTime date, DateTime nextStart});
typedef DeviceDayAt = Future<CalendarDay> Function(DateTime instant);
typedef DeviceInstantAt =
    Future<DateTime> Function(DateTime date, int hour, int minute);

const _beijingOffset = Duration(hours: 8);

DateTime beijingInstantAt(DateTime date, int hour, int minute) => DateTime.utc(
  date.year,
  date.month,
  date.day,
  hour,
  minute,
).subtract(_beijingOffset);

CalendarDay beijingDayAt(DateTime instant) {
  final local = instant.toUtc().add(_beijingOffset);
  final date = DateTime.utc(local.year, local.month, local.day);
  return (
    date: date,
    nextStart: date.add(const Duration(days: 1)).subtract(_beijingOffset),
  );
}
