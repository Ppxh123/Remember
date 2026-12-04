import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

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
        ManagedDateEntries,
        ManagedItemEntries,
        BatchItemDeletion,
        AppTimeZoneStore,
        ReminderStore,
        ReminderHistory,
        ManagedCredentialCiphertexts {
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

  Map<String, Object?> _dateValues(DateEntry entry) => {
    'title': entry.title,
    'type': entry.type.name,
    'target_date': entry.targetDate.millisecondsSinceEpoch,
    'lunar_year': entry.lunarDate?.year,
    'lunar_month': entry.lunarDate?.signedMonth,
    'lunar_day': entry.lunarDate?.day,
  };

  @override
  Future<void> add(DateEntry entry) async {
    await createDate(entry);
  }

  @override
  Future<int> createDate(DateEntry entry) async =>
      (await _open()).insert('date_entries', _dateValues(entry));

  @override
  Future<void> updateDate(int id, DateEntry entry) async {
    final count = await (await _open()).update(
      'date_entries',
      _dateValues(entry),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Date entry no longer exists');
  }

  @override
  Future<void> deleteDate(int id) async {
    await (await _open()).transaction((transaction) async {
      await transaction.delete(
        'reminders',
        where: 'scope = ? AND entry_id = ?',
        whereArgs: [ReminderScope.date.name, id],
      );
      final pins = await _readPins(transaction);
      if (pins.ids.contains(id)) {
        await _writePins(transaction, (
          ids: pins.ids.where((pinned) => pinned != id).toList(),
          manual: pins.manual,
        ));
      }
      await transaction.delete(
        'date_entries',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  @override
  Future<DatePins> readDatePins() async => _readPins(await _open());

  Future<DatePins> _readPins(DatabaseExecutor database) async {
    const empty = (ids: <int>[], manual: false);
    final rows = await database.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [datePinsKey],
    );
    final value = rows.firstOrNull?['value'];
    if (value is! String) return empty;
    try {
      final data = jsonDecode(value);
      if (data is! Map || data['ids'] is! List) return empty;
      return (
        ids: (data['ids'] as List).whereType<int>().toSet().toList(),
        manual: data['manual'] == true,
      );
    } on FormatException {
      return empty;
    }
  }

  @override
  Future<void> writeDatePins(DatePins pins) async =>
      _writePins(await _open(), pins);

  Future<void> _writePins(DatabaseExecutor database, DatePins pins) async {
    if (pins.ids.isEmpty) {
      await database.delete(
        'app_settings',
        where: 'key = ?',
        whereArgs: [datePinsKey],
      );
      return;
    }
    await database.insert('app_settings', {
      'key': datePinsKey,
      'value': jsonEncode({'ids': pins.ids, 'manual': pins.manual}),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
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

  Map<String, Object?> _itemValues(ItemDraft item) {
    _validateExpiry(item.expiry, item.purchasedOn);
    return {
      'name': item.name,
      'purchased_on': item.purchasedOn?.millisecondsSinceEpoch,
      ..._expiryValues(item.expiry),
    };
  }

  void _validateExpiry(ItemExpiry? expiry, DateTime? purchasedOn) {
    if (expiry == null) return;
    if (purchasedOn == null) throw ArgumentError('请先填写购入日期');
    if (expiry.precedesPurchase(purchasedOn)) {
      throw ArgumentError(expiryBeforePurchase);
    }
  }

  @override
  Future<int> addItem(ItemDraft item) async {
    return (await _open()).transaction((transaction) async {
      final id = await transaction.insert('items', _itemValues(item));
      await _writePhotos(transaction, id, item.photos);
      return id;
    });
  }

  Future<void> _writePhotos(
    DatabaseExecutor database,
    int id,
    List<Uint8List> photos,
  ) async {
    final batch = database.batch();
    // Each row fits comfortably inside Android's CursorWindow.
    const chunkSize = 256 * 1024;
    for (final (index, photo) in photos.indexed) {
      if (photo.isEmpty) throw ArgumentError('Empty item photo');
      for (var offset = 0; offset < photo.length; offset += chunkSize) {
        final end = (offset + chunkSize).clamp(0, photo.length);
        batch.insert('item_photo_chunks', {
          'item_id': id,
          'photo_index': index,
          'chunk_index': offset ~/ chunkSize,
          'bytes': Uint8List.sublistView(photo, offset, end),
        });
      }
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> updateItem(int id, ItemDraft item) async {
    await (await _open()).transaction((transaction) async {
      final count = await transaction.update(
        'items',
        _itemValues(item),
        where: 'id = ?',
        whereArgs: [id],
      );
      if (count == 0) throw StateError('Item no longer exists');
      await transaction.delete(
        'item_photo_chunks',
        where: 'item_id = ?',
        whereArgs: [id],
      );
      await _writePhotos(transaction, id, item.photos);
      if (item.expiry == null) await _clearItemReminder(transaction, id);
    });
  }

  @override
  Future<void> deleteItem(int id) => deleteItems({id});

  @override
  Future<void> deleteItems(Set<int> ids) async {
    await (await _open()).transaction((transaction) async {
      for (final id in ids) {
        await _clearItemReminder(transaction, id);
        await transaction.delete(
          'item_photo_chunks',
          where: 'item_id = ?',
          whereArgs: [id],
        );
        await transaction.delete('items', where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<void> _clearItemReminder(DatabaseExecutor database, int id) async {
    await database.delete(
      'reminders',
      where: 'scope = ? AND entry_id = ?',
      whereArgs: [ReminderScope.item.name, id],
    );
  }

  @override
  Future<void> updateItemExpiry(int itemId, ItemExpiry? expiry) async {
    await (await _open()).transaction((transaction) async {
      if (expiry != null) {
        final rows = await transaction.query(
          'items',
          columns: ['purchased_on'],
          where: 'id = ?',
          whereArgs: [itemId],
        );
        if (rows.isEmpty) throw StateError('Item no longer exists');
        final purchased = rows.single['purchased_on'] as int?;
        _validateExpiry(
          expiry,
          purchased == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(purchased, isUtc: true),
        );
      }
      await transaction.update(
        'items',
        _expiryValues(expiry),
        where: 'id = ?',
        whereArgs: [itemId],
      );
      if (expiry == null) await _clearItemReminder(transaction, itemId);
    });
  }

  @override
  Future<Uint8List?> readItemCover(int id) async {
    final rows = await (await _open()).rawQuery(
      '''
      SELECT bytes FROM item_photo_chunks
      WHERE item_id = ? AND photo_index = (
        SELECT MIN(photo_index) FROM item_photo_chunks WHERE item_id = ?
      )
      ORDER BY chunk_index
    ''',
      [id, id],
    );
    if (rows.isEmpty) return null;
    final photo = BytesBuilder(copy: false);
    for (final row in rows) {
      photo.add(row['bytes'] as Uint8List);
    }
    return photo.takeBytes();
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

  Future<Map<String, String>> readUiPreferences() async {
    final database = await _open();
    final rows = await database.query(
      'app_settings',
      where: 'key IN (?, ?, ?)',
      whereArgs: ['ui_appearance', 'ui_expiry_warning', 'ui_item_grid'],
    );
    return {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  Future<void> writeUiPreferences(Map<String, String> values) async {
    final database = await _open();
    await database.transaction((transaction) async {
      for (final entry in values.entries) {
        await transaction.insert('app_settings', {
          'key': entry.key,
          'value': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<AppTimeZone> readTimeZone() async {
    final database = await _open();
    final rows = await database.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['time_zone'],
    );
    return rows.firstOrNull?['value'] == AppTimeZone.device.name
        ? AppTimeZone.device
        : AppTimeZone.beijing;
  }

  @override
  Future<void> writeTimeZone(AppTimeZone timeZone) async {
    final database = await _open();
    await database.insert('app_settings', {
      'key': 'time_zone',
      'value': timeZone.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<Uint8List>> readCredentialCiphertexts() async => [
    for (final record in await readVaultRecords()) record.ciphertext,
  ];

  @override
  Future<List<CredentialCiphertext>> readVaultRecords() async {
    final rows = await (await _open()).query(
      'credential_vault',
      orderBy: 'id DESC',
    );
    return [
      for (final row in rows)
        (id: row['id'] as int, ciphertext: row['ciphertext'] as Uint8List),
    ];
  }

  @override
  Future<void> updateVaultRecord(int id, Uint8List ciphertext) async {
    final count = await (await _open()).update(
      'credential_vault',
      {'ciphertext': ciphertext},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Credential no longer exists');
  }

  @override
  Future<void> deleteVaultRecord(int id) async {
    await (await _open()).delete(
      'credential_vault',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> addCredentialCiphertext(Uint8List ciphertext) async {
    await insertVaultRecord(ciphertext);
  }

  @override
  Future<int> insertVaultRecord(Uint8List ciphertext) async =>
      (await _open()).insert('credential_vault', {'ciphertext': ciphertext});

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
