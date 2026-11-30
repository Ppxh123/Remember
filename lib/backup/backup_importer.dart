import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../dates/date_entries.dart';
import '../storage/open_remember_database.dart';
import '../vault/credential_vault.dart';
import 'backup_exporter.dart';
import 'backup_format.dart';
import 'backup_records.dart';

final class ExistingBackupData implements Exception {
  const ExistingBackupData();
}

final class BackupImporter {
  const BackupImporter({required this.databaseName, required this.vault});

  final String databaseName;
  final CredentialVault vault;

  Future<BackupDocument?> select() async {
    final channel = BackupExporter.channel;
    final root = await channel.invokeMethod<String>('cacheDirectory');
    if (root == null) throw StateError('Backup cache unavailable');
    final staging = await Directory(root).createTemp('remember-restore-');
    final file = File('${staging.path}/import.remember');
    try {
      final name = await channel.invokeMethod<String>('open', file.path);
      if (name != null) {
        return BackupDocument._(staging, file, name);
      }
    } catch (_) {
      await _discardStaging(staging);
      rethrow;
    }
    await _discardStaging(staging);
    return null;
  }

  Future<({bool hasCredentials})> validate(File file, String passphrase) =>
      _read(
        file,
        passphrase,
        (records) async => (hasCredentials: records.credentials.isNotEmpty),
      );

  Future<bool> hasLocalData() async =>
      _hasData(await openRememberDatabase(databaseName));

  Future<void> restore(
    File file,
    String passphrase, {
    required bool hasCredentials,
    bool replaceExisting = false,
  }) async {
    final database = await openRememberDatabase(databaseName);
    if (!replaceExisting && await _hasData(database)) {
      throw const ExistingBackupData();
    }
    final session = hasCredentials
        ? await vault.unlock(reason: '验证身份以保护恢复的账号凭据')
        : null;
    var locked = false;
    Future<void> lockVault() async {
      if (session == null || locked) return;
      locked = true;
      await session.lock();
      await session.confirmRedactedFrame();
    }

    try {
      await database.transaction((transaction) async {
        if (!replaceExisting && await _hasData(transaction)) {
          throw const ExistingBackupData();
        }
        await _read(
          file,
          passphrase,
          (records) async {
            if (records.credentials.isNotEmpty && session == null) {
              throw const VaultException(VaultIssue.unavailable);
            }
            if (replaceExisting) {
              for (final table in [
                'reminders',
                'item_photo_chunks',
                'items',
                'date_entries',
                'credential_vault',
              ]) {
                await transaction.delete(table);
              }
            }
            await transaction.delete('reminder_history');
            for (final credential in records.credentials.reversed) {
              await transaction.insert('credential_vault', {
                'ciphertext': await session!.encrypt(credential),
              });
            }
            await lockVault();
            await _insertRows(transaction, 'date_entries', records.dates);
            await _insertRows(transaction, 'items', records.items);
            await _insertRows(transaction, 'reminders', records.reminders);
            await transaction.delete(
              'app_settings',
              where: 'key IN (?, ?)',
              whereArgs: ['time_zone', datePinsPreference],
            );
            if (records.timeZone case final zone?) {
              await transaction.insert('app_settings', {
                'key': 'time_zone',
                'value': zone,
              });
            }
          },
          onPhotoChunk: (photo, index, bytes) async {
            await transaction.insert('item_photo_chunks', {
              'item_id': photo.itemId,
              'photo_index': photo.index,
              'chunk_index': index,
              'bytes': bytes,
            });
          },
        );
      });
    } finally {
      await lockVault();
    }
  }

  Future<T> _read<T>(
    File file,
    String passphrase,
    Future<T> Function(BackupRecords) onRecords, {
    Future<void> Function(BackupPhoto, int, Uint8List)? onPhotoChunk,
  }) => verifyBackupFile(
    file: file,
    passphrase: passphrase,
    read: (metadata, bytes) async {
      final records = BackupRecords.parse(metadata);
      final result = await onRecords(records);
      for (final photo in records.photos) {
        var remaining = photo.length;
        var chunkIndex = 0;
        while (remaining > 0) {
          final chunk = await bytes.read(math.min(remaining, 256 * 1024));
          if (onPhotoChunk != null) {
            await onPhotoChunk(photo, chunkIndex, chunk);
          }
          remaining -= chunk.length;
          chunkIndex++;
        }
      }
      return result;
    },
  );
}

final class BackupDocument {
  const BackupDocument._(this._staging, this.file, this.name);

  final Directory _staging;
  final File file;
  final String name;

  Future<void> dispose() => _discardStaging(_staging);
}

Future<void> _discardStaging(Directory staging) async {
  try {
    await staging.delete(recursive: true);
  } on FileSystemException {
    // Only the encrypted input is stored in the cache.
  }
}

Future<bool> _hasData(DatabaseExecutor database) async {
  final rows = await database.rawQuery('''
    SELECT EXISTS(SELECT 1 FROM date_entries)
        OR EXISTS(SELECT 1 FROM items)
        OR EXISTS(SELECT 1 FROM app_settings WHERE key = 'time_zone')
        OR EXISTS(SELECT 1 FROM reminders)
        OR EXISTS(SELECT 1 FROM credential_vault) AS has_data
  ''');
  return rows.single['has_data'] == 1;
}

Future<void> _insertRows(
  Transaction transaction,
  String table,
  List<BackupRow> rows,
) async {
  final batch = transaction.batch();
  for (final row in rows) {
    batch.insert(table, row);
  }
  await batch.commit(noResult: true);
}
