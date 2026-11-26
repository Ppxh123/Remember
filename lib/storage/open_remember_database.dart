import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

const _storage = MethodChannel('io.github.ppxh123.remember/storage');
const _dateEntryType = "type TEXT NOT NULL DEFAULT 'oneTime'";
const _lunarColumns = [
  'lunar_year INTEGER',
  'lunar_month INTEGER',
  'lunar_day INTEGER',
];

const _createSettings = '''
  CREATE TABLE app_settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )
''';

const _expiryColumns = [
  'expires_on INTEGER',
  'produced_on INTEGER',
  'shelf_life_amount INTEGER',
  'shelf_life_unit TEXT',
];

final _createItems =
    '''
  CREATE TABLE items (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    purchased_on INTEGER,
    ${_expiryColumns.join(', ')}
  )
''';

const _createPhotoChunks = '''
  CREATE TABLE item_photo_chunks (
    item_id INTEGER NOT NULL REFERENCES items(id),
    photo_index INTEGER NOT NULL,
    chunk_index INTEGER NOT NULL,
    bytes BLOB NOT NULL,
    PRIMARY KEY (item_id, photo_index, chunk_index)
  )
''';

const _createReminders = '''
  CREATE TABLE reminders (
    scope TEXT NOT NULL,
    entry_id INTEGER NOT NULL,
    lead_days INTEGER NOT NULL,
    hour INTEGER NOT NULL,
    minute INTEGER NOT NULL,
    PRIMARY KEY (scope, entry_id)
  )
''';

const _createReminderHistory = '''
  CREATE TABLE reminder_history (
    notification_id INTEGER PRIMARY KEY,
    occurrence TEXT NOT NULL,
    scheduled_at INTEGER NOT NULL
  )
''';

const _createCredentialVault = '''
  CREATE TABLE credential_vault (
    id INTEGER PRIMARY KEY,
    ciphertext BLOB NOT NULL
  )
''';

Future<Database> openRememberDatabase(String databaseName) async {
  var path = databaseName;
  if (Platform.isIOS) {
    final directory = await _storage.invokeMethod<String>(
      'prepareLocalDirectory',
    );
    if (directory == null) throw StateError('Local storage unavailable');
    path = '$directory/$databaseName';
  }

  return openDatabase(
    path,
    version: 9,
    onCreate: (database, _) async {
      await database.execute('''
        CREATE TABLE date_entries (
          id INTEGER PRIMARY KEY,
          title TEXT NOT NULL,
          target_date INTEGER NOT NULL,
          $_dateEntryType,
          ${_lunarColumns.join(', ')}
        )
      ''');
      await database.execute(_createSettings);
      await database.execute(_createItems);
      await database.execute(_createPhotoChunks);
      await database.execute(_createReminders);
      await database.execute(_createReminderHistory);
      await database.execute(_createCredentialVault);
    },
    onUpgrade: (database, oldVersion, _) async {
      if (oldVersion < 2) await database.execute(_createSettings);
      if (oldVersion < 3) {
        await database.execute('ALTER TABLE date_entries ADD $_dateEntryType');
      }
      if (oldVersion < 4) {
        for (final column in _lunarColumns) {
          await database.execute('ALTER TABLE date_entries ADD $column');
        }
      }
      if (oldVersion < 5) {
        await database.execute(_createItems);
        await database.execute(_createPhotoChunks);
      } else if (oldVersion < 6) {
        for (final column in _expiryColumns) {
          await database.execute('ALTER TABLE items ADD $column');
        }
      }
      if (oldVersion < 7) await database.execute(_createReminders);
      if (oldVersion < 8) await database.execute(_createReminderHistory);
      if (oldVersion < 9) await database.execute(_createCredentialVault);
    },
  );
}
