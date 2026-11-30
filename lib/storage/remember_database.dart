import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../app/local_preferences.dart';
import '../calendar/app_time_zone.dart';
import '../dates/date_entries.dart';
import '../dates/lunar_date.dart';
import '../items/item_entries.dart';
import '../items/item_expiry.dart';
import '../reminders/reminders.dart';
import '../vault/credential_vault.dart';
import 'open_remember_database.dart';

final class RememberDatabase
    implements
        DateEntries,
        DateEntryEditor,
        ItemEntries,
        ItemEditor,
        AppTimeZoneStore,
        LocalPreferences,
        ReminderStore,
        ReminderHistory,
        CredentialCiphertextEditor,
        CredentialCiphertextStore {
  const RememberDatabase({this.databaseName = 'remember.db'});

  final String databaseName;

  Future<Database> _open() => openRememberDatabase(databaseName);

  @override
  Future<List<DateEntry>> read() async {
    final database = await _open();
    final rows = await database.query('date_entries', orderBy: 'id DESC');

    return rows.map(_dateEntryFromRow).toList();
  }

  DateEntry _dateEntryFromRow(Map<String, Object?> row) {
    final title = row['title'] as String;
    final id = row['id'] as int;
    final type = DateEntryType.values.byName(row['type'] as String);
    if (row['lunar_year'] case final int year) {
      final signedMonth = row['lunar_month'] as int;
      return DateEntry.lunar(
        id: id,
        title: title,
        type: type,
        originalDate: LunarDate(
          year: year,
          month: signedMonth.abs(),
          day: row['lunar_day'] as int,
          isLeapMonth: signedMonth < 0,
        ),
      );
    }

    return DateEntry(
      id: id,
      title: title,
      type: type,
      targetDate: DateTime.fromMillisecondsSinceEpoch(
        row['target_date'] as int,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> add(DateEntry entry) async {
    final database = await _open();
    await database.insert('date_entries', _dateValues(entry));
  }

  Map<String, Object?> _dateValues(DateEntry entry) => {
    'title': entry.title,
    'type': entry.type.name,
    'target_date': entry.targetDate.millisecondsSinceEpoch,
    'lunar_year': entry.lunarDate?.year,
    'lunar_month': entry.lunarDate?.signedMonth,
    'lunar_day': entry.lunarDate?.day,
  };

  @override
  Future<DatePins> readDatePins() async =>
      _decodePins(await readPreference(datePinsPreference));

  DatePins _decodePins(String? saved) {
    if (saved != null) {
      try {
        final value = jsonDecode(saved);
        if (value case {'ids': List<Object?> ids, 'manual': bool manual}) {
          return (ids: ids.whereType<int>().toSet().toList(), manual: manual);
        }
      } on FormatException {
        // Fall back to no local pins.
      }
    }
    return (ids: const [], manual: false);
  }

  String _encodePins(DatePins pins) =>
      jsonEncode({'ids': pins.ids, 'manual': pins.manual});

  @override
  Future<void> writeDatePins(DatePins pins) =>
      writePreference(datePinsPreference, _encodePins(pins));

  @override
  Future<void> updateDate(int id, DateEntry entry) async {
    final database = await _open();
    await database.update(
      'date_entries',
      _dateValues(entry),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> deleteDate(int id) async {
    final database = await _open();
    await database.transaction((transaction) async {
      await transaction.delete(
        'date_entries',
        where: 'id = ?',
        whereArgs: [id],
      );
      await transaction.delete(
        'reminders',
        where: 'scope = ? AND entry_id = ?',
        whereArgs: [ReminderScope.date.name, id],
      );
      final rows = await transaction.query(
        'app_settings',
        where: 'key = ?',
        whereArgs: [datePinsPreference],
      );
      final pins = _decodePins(rows.firstOrNull?['value'] as String?);
      if (pins.ids.contains(id)) {
        await transaction.update(
          'app_settings',
          {
            'value': _encodePins((
              ids: pins.ids.where((value) => value != id).toList(),
              manual: pins.manual,
            )),
          },
          where: 'key = ?',
          whereArgs: [datePinsPreference],
        );
      }
    });
  }

  @override
  Future<List<ItemEntry>> readItems() async {
    final database = await _open();
    final rows = await database.query('items', orderBy: 'id DESC');
    return [
      for (final row in rows)
        ItemEntry(
          id: row['id'] as int,
          name: row['name'] as String,
          expiry: _readExpiry(row),
          purchasedOn: switch (row['purchased_on']) {
            final int day => DateTime.fromMillisecondsSinceEpoch(
              day,
              isUtc: true,
            ),
            _ => null,
          },
        ),
    ];
  }

  @override
  Future<void> addItem(ItemDraft item) async {
    final database = await _open();
    await database.transaction((transaction) async {
      final itemId = await transaction.insert('items', _itemValues(item));
      await _writeItemPhotos(transaction, itemId, item.photos);
    });
  }

  Map<String, Object?> _itemValues(ItemDraft item) => {
    'name': item.name,
    'purchased_on': item.purchasedOn?.millisecondsSinceEpoch,
    ..._expiryValues(item.expiry),
  };

  Future<void> _writeItemPhotos(
    DatabaseExecutor database,
    int itemId,
    List<Uint8List> photos,
  ) async {
    final batch = database.batch();
    // Each row fits comfortably inside Android's CursorWindow.
    const chunkSize = 256 * 1024;
    for (var index = 0; index < photos.length; index++) {
      final photo = photos[index];
      if (photo.isEmpty) throw ArgumentError('Empty item photo');
      for (var offset = 0; offset < photo.length; offset += chunkSize) {
        final end = (offset + chunkSize).clamp(0, photo.length);
        batch.insert('item_photo_chunks', {
          'item_id': itemId,
          'photo_index': index,
          'chunk_index': offset ~/ chunkSize,
          'bytes': Uint8List.sublistView(photo, offset, end),
        });
      }
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> updateItem(int id, ItemDraft draft) async {
    final database = await _open();
    await database.transaction((transaction) async {
      await transaction.update(
        'items',
        _itemValues(draft),
        where: 'id = ?',
        whereArgs: [id],
      );
      await transaction.delete(
        'item_photo_chunks',
        where: 'item_id = ?',
        whereArgs: [id],
      );
      await _writeItemPhotos(transaction, id, draft.photos);
      if (draft.expiry == null) await _deleteItemReminder(transaction, id);
    });
  }

  @override
  Future<void> deleteItem(int id) async {
    final database = await _open();
    await database.transaction((transaction) async {
      await transaction.delete(
        'item_photo_chunks',
        where: 'item_id = ?',
        whereArgs: [id],
      );
      await transaction.delete('items', where: 'id = ?', whereArgs: [id]);
      await _deleteItemReminder(transaction, id);
    });
  }

  Future<void> _deleteItemReminder(DatabaseExecutor database, int id) async {
    await database.delete(
      'reminders',
      where: 'scope = ? AND entry_id = ?',
      whereArgs: [ReminderScope.item.name, id],
    );
  }

  @override
  Future<void> updateItemExpiry(int itemId, ItemExpiry? expiry) async {
    final database = await _open();
    await database.transaction((transaction) async {
      await transaction.update(
        'items',
        _expiryValues(expiry),
        where: 'id = ?',
        whereArgs: [itemId],
      );
      if (expiry == null) {
        await _deleteItemReminder(transaction, itemId);
      }
    });
  }

  Map<String, Object?> _expiryValues(ItemExpiry? expiry) => {
    'expires_on': expiry?.date.millisecondsSinceEpoch,
    'produced_on': expiry?.shelfLife?.producedOn.millisecondsSinceEpoch,
    'shelf_life_amount': expiry?.shelfLife?.amount,
    'shelf_life_unit': expiry?.shelfLife?.unit.name,
  };

  ItemExpiry? _readExpiry(Map<String, Object?> row) {
    final expiresOn = row['expires_on'] as int?;
    if (expiresOn == null) return null;
    if (row['shelf_life_unit'] case final String unit) {
      return ItemExpiry.calculated(
        ShelfLife(
          producedOn: DateTime.fromMillisecondsSinceEpoch(
            row['produced_on'] as int,
            isUtc: true,
          ),
          amount: row['shelf_life_amount'] as int,
          unit: ShelfLifeUnit.values.byName(unit),
        ),
      );
    }
    return ItemExpiry.direct(
      DateTime.fromMillisecondsSinceEpoch(expiresOn, isUtc: true),
    );
  }

  @override
  Future<Uint8List?> readItemCover(int id) async {
    final database = await _open();
    final rows = await database.query(
      'item_photo_chunks',
      columns: ['bytes'],
      where: 'item_id = ? AND photo_index = 0',
      whereArgs: [id],
      orderBy: 'chunk_index',
    );
    if (rows.isEmpty) return null;
    final bytes = BytesBuilder(copy: false);
    for (final row in rows) {
      bytes.add(row['bytes'] as Uint8List);
    }
    return bytes.takeBytes();
  }

  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) async {
    final database = await _open();
    final rows = await database.query(
      'item_photo_chunks',
      columns: ['photo_index', 'bytes'],
      where: 'item_id = ?',
      whereArgs: [itemId],
      orderBy: 'photo_index, chunk_index',
    );
    final photos = <int, BytesBuilder>{};
    for (final row in rows) {
      photos
          .putIfAbsent(
            row['photo_index'] as int,
            () => BytesBuilder(copy: false),
          )
          .add(row['bytes'] as Uint8List);
    }
    return [for (final photo in photos.values) photo.takeBytes()];
  }

  @override
  Future<String?> readPreference(String key) async {
    final database = await _open();
    final rows = await database.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.firstOrNull?['value'] as String?;
  }

  @override
  Future<void> writePreference(String key, String value) async {
    final database = await _open();
    await database.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<AppTimeZone> readTimeZone() async =>
      await readPreference('time_zone') == AppTimeZone.device.name
      ? AppTimeZone.device
      : AppTimeZone.beijing;

  @override
  Future<void> writeTimeZone(AppTimeZone timeZone) =>
      writePreference('time_zone', timeZone.name);

  @override
  Future<List<Uint8List>> readCredentialCiphertexts() async {
    final database = await _open();
    final rows = await database.query(
      'credential_vault',
      columns: ['ciphertext'],
      orderBy: 'id DESC',
    );
    return [for (final row in rows) row['ciphertext'] as Uint8List];
  }

  @override
  Future<void> addCredentialCiphertext(Uint8List ciphertext) async {
    final database = await _open();
    await database.insert('credential_vault', {'ciphertext': ciphertext});
  }

  @override
  Future<void> changeCredentialCiphertext(
    Uint8List current,
    Uint8List? replacement,
  ) async {
    final database = await _open();
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'credential_vault',
        columns: ['id'],
        where: 'ciphertext = ?',
        whereArgs: [current],
        limit: 2,
      );
      if (rows.length != 1) throw StateError('Credential changed');
      final id = rows.single['id'];
      if (replacement == null) {
        await transaction.delete(
          'credential_vault',
          where: 'id = ?',
          whereArgs: [id],
        );
      } else {
        await transaction.update(
          'credential_vault',
          {'ciphertext': replacement},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> close() async {
    final database = await _open();
    await database.close();
  }

  @override
  Future<List<ReminderRecord>> readReminders() async {
    final database = await _open();
    final rows = await database.query('reminders');
    return [
      for (final row in rows)
        (
          key: (
            scope: ReminderScope.values.byName(row['scope'] as String),
            id: row['entry_id'] as int,
          ),
          options: ReminderOptions(
            leadDays: row['lead_days'] as int,
            hour: row['hour'] as int,
            minute: row['minute'] as int,
          ),
        ),
    ];
  }

  @override
  Future<void> writeReminder(ReminderKey key, ReminderOptions? options) async {
    final database = await _open();
    if (options == null) {
      await database.delete(
        'reminders',
        where: 'scope = ? AND entry_id = ?',
        whereArgs: [key.scope.name, key.id],
      );
      return;
    }
    await database.insert('reminders', {
      'scope': key.scope.name,
      'entry_id': key.id,
      'lead_days': options.leadDays,
      'hour': options.hour,
      'minute': options.minute,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<Map<int, ScheduledOccurrence>> readScheduledOccurrences() async {
    final database = await _open();
    return {
      for (final row in await database.query('reminder_history'))
        row['notification_id'] as int: (
          key: row['occurrence'] as String,
          milliseconds: row['scheduled_at'] as int,
        ),
    };
  }

  @override
  Future<void> recordScheduledOccurrence(
    int id,
    ScheduledOccurrence? occurrence,
  ) async {
    final database = await _open();
    if (occurrence == null) {
      await database.delete(
        'reminder_history',
        where: 'notification_id = ?',
        whereArgs: [id],
      );
      return;
    }
    await database.insert('reminder_history', {
      'notification_id': id,
      'occurrence': occurrence.key,
      'scheduled_at': occurrence.milliseconds,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
