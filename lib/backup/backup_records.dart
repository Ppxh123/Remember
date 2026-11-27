import '../calendar/app_time_zone.dart';
import '../dates/date_entries.dart';
import '../dates/lunar_date.dart';
import '../items/item_expiry.dart';
import '../reminders/reminders.dart';
import '../vault/credential_vault.dart';

typedef BackupRow = Map<String, Object?>;
typedef BackupPhoto = ({int itemId, int index, int length});

final class BackupRecords {
  BackupRecords.parse(BackupRow json)
    : dates = _rows(json, 'dates', _date),
      items = _rows(json, 'items', _item),
      photos = _rows(json, 'photos', _photo),
      reminders = _rows(json, 'reminders', _reminder),
      credentials = _rows(json, 'credentials', _credential),
      timeZone = _timeZone(json['settings']) {
    final dateIds = _ids(dates);
    final itemIds = _ids(items);
    final expiryIds = {
      for (final item in items)
        if (item['expires_on'] != null) item['id'],
    };
    final reminderKeys = <(Object?, Object?)>{};
    for (final reminder in reminders) {
      final scope = reminder['scope'];
      final id = reminder['entry_id'];
      if (!(scope == 'date' ? dateIds : expiryIds).contains(id) ||
          !reminderKeys.add((scope, id))) {
        _invalid();
      }
    }
    BackupPhoto? previous;
    for (final photo in photos) {
      if (!itemIds.contains(photo.itemId) ||
          (previous != null &&
              (photo.itemId < previous.itemId ||
                  (photo.itemId == previous.itemId &&
                      photo.index <= previous.index)))) {
        _invalid();
      }
      previous = photo;
    }
  }

  final List<BackupRow> dates;
  final List<BackupRow> items;
  final List<BackupPhoto> photos;
  final List<BackupRow> reminders;
  final List<Credential> credentials;
  final String? timeZone;
}

Never _invalid() => throw const FormatException('Invalid backup record');

List<T> _rows<T>(BackupRow json, String field, T Function(BackupRow) parse) {
  final rows = json[field];
  if (rows is! List<Object?>) _invalid();
  return [
    for (final row in rows)
      if (row is BackupRow) parse(row) else _invalid(),
  ];
}

Set<Object?> _ids(List<BackupRow> rows) {
  final ids = rows.map((row) => row['id']).toSet();
  if (ids.length != rows.length) _invalid();
  return ids;
}

int _integer(Object? value, {required int min, int? max}) {
  if (value is! int || value < min || (max != null && value > max)) {
    _invalid();
  }
  return value;
}

String _string(Object? value, {bool trim = true}) {
  if (value is! String || (trim ? value.trim() : value).isEmpty) _invalid();
  return value;
}

int? _day(Object? value) {
  if (value == null) return null;
  final day = _integer(
    value,
    min: DateTime.utc(1).millisecondsSinceEpoch,
    max: DateTime.utc(9999, 12, 31).millisecondsSinceEpoch,
  );
  if (day % Duration.millisecondsPerDay != 0) _invalid();
  return day;
}

BackupRow _date(BackupRow row) {
  final day = _day(row['target_date']) ?? _invalid();
  final type = row['type'];
  if (!DateEntryType.values.any((kind) => kind.name == type)) _invalid();
  final year = row['lunar_year'];
  final month = row['lunar_month'];
  final lunarDay = row['lunar_day'];
  if (year != null || month != null || lunarDay != null) {
    if (type == DateEntryType.oneTime.name ||
        month is! int ||
        month.abs() < 1 ||
        month.abs() > 12 ||
        year is! int ||
        lunarDay is! int) {
      _invalid();
    }
    try {
      final lunar = LunarDate(
        year: year,
        month: month.abs(),
        day: lunarDay,
        isLeapMonth: month < 0,
      );
      if (lunar.gregorianDate.millisecondsSinceEpoch != day) _invalid();
    } on ArgumentError {
      _invalid();
    }
  }
  return {
    'id': _integer(row['id'], min: 1),
    'title': _string(row['title']),
    'type': type,
    'target_date': day,
    'lunar_year': year,
    'lunar_month': month,
    'lunar_day': lunarDay,
  };
}

BackupRow _item(BackupRow row) {
  final expiry = _day(row['expires_on']);
  final produced = _day(row['produced_on']);
  final amount = row['shelf_life_amount'];
  final unit = row['shelf_life_unit'];
  if (produced != null || amount != null || unit != null) {
    if (produced == null ||
        !ShelfLifeUnit.values.any((kind) => kind.name == unit)) {
      _invalid();
    }
    try {
      final shelfLife = ShelfLife(
        producedOn: DateTime.fromMillisecondsSinceEpoch(produced, isUtc: true),
        amount: _integer(amount, min: 1),
        unit: ShelfLifeUnit.values.byName(unit as String),
      );
      if (shelfLife.expiryDate.millisecondsSinceEpoch != expiry) _invalid();
    } on ArgumentError {
      _invalid();
    }
  }
  return {
    'id': _integer(row['id'], min: 1),
    'name': _string(row['name']),
    'purchased_on': _day(row['purchased_on']),
    'expires_on': expiry,
    'produced_on': produced,
    'shelf_life_amount': amount,
    'shelf_life_unit': unit,
  };
}

BackupPhoto _photo(BackupRow row) => (
  itemId: _integer(row['item_id'], min: 1),
  index: _integer(row['photo_index'], min: 0),
  length: _integer(row['length'], min: 1),
);

BackupRow _reminder(BackupRow row) {
  final scope = row['scope'];
  if (!ReminderScope.values.any((kind) => kind.name == scope)) _invalid();
  return {
    'scope': scope,
    'entry_id': _integer(row['entry_id'], min: 1, max: Reminders.maxEntryId),
    'lead_days': _integer(row['lead_days'], min: 0, max: 3652058),
    'hour': _integer(row['hour'], min: 0, max: 23),
    'minute': _integer(row['minute'], min: 0, max: 59),
  };
}

Credential _credential(BackupRow row) => (
  service: _string(row['service']),
  account: _string(row['account']),
  password: _string(row['password'], trim: false),
);

String? _timeZone(Object? settings) {
  if (settings is! BackupRow) _invalid();
  final zone = settings['time_zone'];
  if (zone == null) return null;
  if (!AppTimeZone.values.any((kind) => kind.name == zone)) _invalid();
  return zone as String;
}
