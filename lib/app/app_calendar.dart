import 'dart:async';

import 'package:flutter/foundation.dart';

import '../calendar/app_time_zone.dart';

class AppCalendar extends ChangeNotifier {
  AppCalendar({
    required this.store,
    required this.now,
    required this.deviceDayAt,
  });

  final AppTimeZoneStore store;
  final DateTime Function() now;
  final DeviceDayAt deviceDayAt;

  AppTimeZone? _timeZone;
  ({AppTimeZone timeZone, DateTime today})? _current;
  bool _failed = false;
  bool _disposed = false;
  Timer? _midnight;
  int _refreshId = 0;

  AppTimeZone? get timeZone => _timeZone;
  ({AppTimeZone timeZone, DateTime today})? get current => _current;
  bool get failed => _failed;

  Future<void> load() async {
    try {
      final saved = await store.readTimeZone();
      if (_disposed) return;
      _timeZone = saved;
      await refresh();
    } catch (_) {
      if (_disposed) return;
      _failed = true;
      notifyListeners();
    }
  }

  Future<void> choose(AppTimeZone timeZone) async {
    await store.writeTimeZone(timeZone);
    if (_disposed) return;
    _timeZone = timeZone;
    await refresh();
  }

  Future<void> refresh() async {
    final timeZone = _timeZone;
    if (timeZone == null || _disposed) return;
    final refreshId = ++_refreshId;
    _midnight?.cancel();

    try {
      final instant = now().toUtc();
      final day = timeZone == AppTimeZone.beijing
          ? beijingDayAt(instant)
          : await deviceDayAt(instant);
      if (_disposed || refreshId != _refreshId) return;

      _current = (timeZone: timeZone, today: day.date);
      _failed = false;
      _midnight = Timer(day.nextStart.difference(now()), refresh);
    } catch (_) {
      if (_disposed || refreshId != _refreshId) return;
      _current = null;
      _failed = true;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _midnight?.cancel();
    super.dispose();
  }
}
