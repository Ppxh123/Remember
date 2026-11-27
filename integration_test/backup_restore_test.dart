import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/backup/backup_format.dart';
import 'package:remember/backup/backup_importer.dart';
import 'package:remember/backup/backup_snapshot.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/lunar_date.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('空设备恢复实际备份并在重新打开数据库后读回记录', (_) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final source = RememberDatabase(databaseName: 'restore-source-$stamp.db');
    final target = RememberDatabase(databaseName: 'restore-target-$stamp.db');
    final directory = await Directory.systemTemp.createTemp('restore-test-');
    addTearDown(() async {
      await source.close();
      await target.close();
      await directory.delete(recursive: true);
    });
    final lunar = LunarDate(year: 2023, month: 2, day: 10, isLeapMonth: true);
    await source.add(
      DateEntry.lunar(
        title: '闰二月生日',
        type: DateEntryType.birthday,
        originalDate: lunar,
      ),
    );
    final firstPhoto = Uint8List.fromList(
      List.generate(300000, (index) => index % 251),
    );
    final secondPhoto = Uint8List.fromList([5, 8, 13]);
    await source.addItem(
      ItemDraft(
        name: '测试物品',
        purchasedOn: DateTime.utc(2030, 1, 31),
        expiry: ItemExpiry.calculated(
          ShelfLife(
            producedOn: DateTime.utc(2030, 1, 31),
            amount: 1,
            unit: ShelfLifeUnit.months,
          ),
        ),
        photos: [firstPhoto, secondPhoto],
      ),
    );
    final date = (await source.read()).single;
    final item = (await source.readItems()).single;
    const options = ReminderOptions(leadDays: 2, hour: 11, minute: 36);
    await source.writeReminder((
      scope: ReminderScope.item,
      id: item.id,
    ), options);
    await source.writeTimeZone(AppTimeZone.device);
    final file = File('${directory.path}/from-device.remember');
    const passphrase = '换机专用测试口令-26';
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
    await expectLater(importer.validate(file, '错误口令'), throwsFormatException);
    final corrupted = File('${directory.path}/truncated.remember');
    final bytes = await file.readAsBytes();
    await corrupted.writeAsBytes(
      Uint8List.sublistView(bytes, 0, bytes.length - 1),
    );
    await expectLater(
      importer.validate(corrupted, passphrase),
      throwsFormatException,
    );
    expect(await target.read(), isEmpty);
    expect(await target.readItems(), isEmpty);
    expect(await target.readReminders(), isEmpty);
    expect(await target.readCredentialCiphertexts(), isEmpty);
    expect(await target.readTimeZone(), AppTimeZone.beijing);

    final validated = await importer.validate(file, passphrase);
    await importer.restore(
      file,
      passphrase,
      hasCredentials: validated.hasCredentials,
    );
    await target.close();

    final restoredDate = (await target.read()).single;
    expect(restoredDate.title, '闰二月生日');
    expect(restoredDate.id, date.id);
    expect(restoredDate.lunarDate?.signedMonth, -2);
    expect(restoredDate.targetDate, DateTime.utc(2023, 3, 31));
    final restoredItem = (await target.readItems()).single;
    expect(restoredItem.name, '测试物品');
    expect(restoredItem.purchasedOn, DateTime.utc(2030, 1, 31));
    expect(restoredItem.expiry?.date, DateTime.utc(2030, 2, 28));
    expect(restoredItem.expiry?.shelfLife?.unit, ShelfLifeUnit.months);
    expect(await target.readItemPhotos(restoredItem.id), [
      firstPhoto,
      secondPhoto,
    ]);
    final reminder = (await target.readReminders()).single;
    expect(reminder.key, (scope: ReminderScope.item, id: restoredItem.id));
    expect(reminder.options.leadDays, 2);
    expect(reminder.options.hour, 11);
    expect(reminder.options.minute, 36);
    expect(await target.readTimeZone(), AppTimeZone.device);
    await expectLater(
      importer.restore(file, passphrase, hasCredentials: false),
      throwsA(isA<ExistingBackupData>()),
    );
  });
}
