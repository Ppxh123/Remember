import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/local_preferences.dart';
import 'package:remember/backup/backup_format.dart';
import 'package:remember/backup/backup_importer.dart';
import 'package:remember/backup/backup_snapshot.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/open_remember_database.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('恢复中途写入失败后保留旧记录，随后可确认整体替换', (_) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final source = RememberDatabase(databaseName: 'replace-source-$stamp.db');
    final target = RememberDatabase(databaseName: 'replace-target-$stamp.db');
    final directory = await Directory.systemTemp.createTemp('replace-test-');
    addTearDown(() async {
      await source.close();
      await target.close();
      await directory.delete(recursive: true);
    });
    final oldPhoto = Uint8List.fromList([53, 79, 83]);
    final newPhoto = Uint8List.fromList([2, 3, 5, 7]);
    final oldCiphertext = Uint8List.fromList(List.filled(48, 17));
    await _addRecords(target, '旧', oldPhoto);
    final oldId = (await target.read()).single.id!;
    await target.writeDatePins((ids: [oldId], manual: true));
    await target.writePreference(appearancePreference, 'dark');
    await target.addCredentialCiphertext(oldCiphertext);
    await target.writeTimeZone(AppTimeZone.device);
    await _addRecords(source, '新', newPhoto);
    final file = File('${directory.path}/replace.remember');
    const passphrase = '替换测试口令-26';
    await BackupSource(source.databaseName).readSnapshot(
      (snapshot) async => writeBackupFile(
        file: file,
        passphrase: passphrase,
        records: await snapshot.records(null),
        photos: snapshot.photoBytes(),
      ),
    );

    final importer = BackupImporter(
      databaseName: target.databaseName,
      vault: CredentialVault(target),
    );
    final validated = await importer.validate(file, passphrase);
    expect(await importer.hasLocalData(), isTrue);
    await expectLater(
      importer.restore(
        file,
        passphrase,
        hasCredentials: validated.hasCredentials,
      ),
      throwsA(isA<ExistingBackupData>()),
    );

    final sqlite = await openRememberDatabase(target.databaseName);
    await sqlite.execute('''
      CREATE TRIGGER fail_restore_photo BEFORE INSERT ON item_photo_chunks
      BEGIN SELECT RAISE(ABORT, 'simulated restore write failure'); END
    ''');
    Future<void> replace() => importer.restore(
      file,
      passphrase,
      hasCredentials: validated.hasCredentials,
      replaceExisting: true,
    );
    await expectLater(
      replace(),
      throwsA(
        isA<DatabaseException>().having(
          (error) => error.toString(),
          'cause',
          contains('simulated restore write failure'),
        ),
      ),
    );
    await target.close();

    final oldDate = (await target.read()).single;
    final oldItem = (await target.readItems()).single;
    expect(oldDate.title, '旧日期');
    expect(oldItem.name, '旧物品');
    expect(await target.readItemPhotos(oldItem.id), [oldPhoto]);
    expect(await target.readCredentialCiphertexts(), [oldCiphertext]);
    expect(await target.readTimeZone(), AppTimeZone.device);
    expect((await target.readDatePins()).ids, [oldId]);
    final oldReminder = (await target.readReminders()).single;
    expect(oldReminder.key, (scope: ReminderScope.date, id: oldDate.id));
    expect(oldReminder.options.hour, 11);

    final reopened = await openRememberDatabase(target.databaseName);
    await reopened.execute('DROP TRIGGER fail_restore_photo');
    await replace();
    await target.close();

    final newDate = (await target.read()).single;
    final newItem = (await target.readItems()).single;
    expect(newDate.title, '新日期');
    expect(newItem.name, '新物品');
    expect(await target.readItemPhotos(newItem.id), [newPhoto]);
    expect(await target.readCredentialCiphertexts(), isEmpty);
    expect(await target.readTimeZone(), AppTimeZone.beijing);
    expect((await target.readDatePins()).ids, isEmpty);
    expect(await target.readPreference(appearancePreference), 'dark');
    final newReminder = (await target.readReminders()).single;
    expect(newReminder.key, (scope: ReminderScope.date, id: newDate.id));
    expect(newReminder.options.hour, 8);
  });
}

Future<void> _addRecords(
  RememberDatabase database,
  String prefix,
  Uint8List photo,
) async {
  final targetDate = DateTime.utc(2038, 4, 2);
  await database.add(DateEntry(title: '$prefix日期', targetDate: targetDate));
  await database.addItem(
    ItemDraft(
      name: '$prefix物品',
      expiry: ItemExpiry.direct(targetDate),
      photos: [photo],
    ),
  );
  final date = (await database.read()).single;
  await database.writeReminder((
    scope: ReminderScope.date,
    id: date.id!,
  ), ReminderOptions(hour: prefix == '旧' ? 11 : 8));
}
