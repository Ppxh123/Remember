import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../storage/open_remember_database.dart';
import '../vault/credential_vault.dart';

final class BackupSource {
  const BackupSource(this.databaseName);

  final String databaseName;

  Future<bool> hasCredentials() async {
    final database = await openRememberDatabase(databaseName);
    return (await database.query(
      'credential_vault',
      columns: ['id'],
      limit: 1,
    )).isNotEmpty;
  }

  Future<T> readSnapshot<T>(
    Future<T> Function(BackupSnapshot snapshot) read,
  ) async {
    final database = await openRememberDatabase(databaseName);
    return database.transaction((transaction) async {
      final photos = await transaction.rawQuery('''
        SELECT item_id, photo_index, SUM(length(bytes)) AS length
        FROM item_photo_chunks
        GROUP BY item_id, photo_index
        ORDER BY item_id, photo_index
      ''');
      return read(BackupSnapshot._(transaction, photos));
    });
  }
}

final class BackupSnapshot {
  const BackupSnapshot._(this._transaction, this._photos);

  final Transaction _transaction;
  final List<Map<String, Object?>> _photos;

  Future<Map<String, Object?>> records(VaultSession? session) async {
    final ciphertexts = await _transaction.query(
      'credential_vault',
      columns: ['ciphertext'],
      orderBy: 'id DESC',
    );
    final credentials = ciphertexts.isEmpty
        ? <Credential>[]
        : await (session ??
                  (throw const VaultException(VaultIssue.unavailable)))
              .read(
                ciphertexts: [
                  for (final row in ciphertexts) row['ciphertext'] as Uint8List,
                ],
              );

    return {
      'dates': await _transaction.query(
        'date_entries',
        columns: [
          'id',
          'title',
          'type',
          'target_date',
          'lunar_year',
          'lunar_month',
          'lunar_day',
        ],
        orderBy: 'id',
      ),
      'items': await _transaction.query(
        'items',
        columns: [
          'id',
          'name',
          'purchased_on',
          'expires_on',
          'produced_on',
          'shelf_life_amount',
          'shelf_life_unit',
        ],
        orderBy: 'id',
      ),
      'photos': _photos,
      'credentials': [
        for (final credential in credentials)
          {
            'service': credential.service,
            'account': credential.account,
            'password': credential.password,
          },
      ],
      'reminders': await _transaction.query(
        'reminders',
        columns: ['scope', 'entry_id', 'lead_days', 'hour', 'minute'],
        orderBy: 'scope, entry_id',
      ),
      'settings': {
        for (final row in await _transaction.query(
          'app_settings',
          where: 'key = ?',
          whereArgs: ['time_zone'],
        ))
          row['key'] as String: row['value'],
      },
    };
  }

  Stream<Uint8List> photoBytes() async* {
    for (final photo in _photos) {
      var size = 0;
      var nextChunk = 0;
      while (true) {
        final chunks = await _transaction.query(
          'item_photo_chunks',
          columns: ['chunk_index', 'bytes'],
          where: 'item_id = ? AND photo_index = ? AND chunk_index >= ?',
          whereArgs: [photo['item_id'], photo['photo_index'], nextChunk],
          orderBy: 'chunk_index',
          limit: 4,
        );
        if (chunks.isEmpty) break;
        for (final chunk in chunks) {
          if (chunk['chunk_index'] != nextChunk++) {
            throw const FormatException('Missing photo chunk');
          }
          final bytes = chunk['bytes'] as Uint8List;
          size += bytes.length;
          yield bytes;
        }
      }
      if (size != photo['length']) {
        throw const FormatException('Invalid photo size');
      }
    }
  }
}
