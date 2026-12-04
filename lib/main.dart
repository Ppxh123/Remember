import 'dart:io';

import 'package:flutter/material.dart';

import 'app/remember_app.dart';
import 'app/ui_preferences.dart';
import 'backup/backup_exporter.dart';
import 'backup/backup_importer.dart';
import 'backup/backup_snapshot.dart';
import 'calendar/device_clock.dart' as device_clock;
import 'reminders/notification_delivery.dart';
import 'reminders/reminders.dart';
import 'storage/remember_database.dart';
import 'vault/credential_vault.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const database = RememberDatabase();
  const vault = CredentialVault(database);
  runApp(
    MainApp(
      loadPreferences: () async {
        try {
          return UiPreferences.fromValues(await database.readUiPreferences());
        } catch (error) {
          debugPrint('Unable to load UI preferences: $error');
          return const UiPreferences();
        }
      },
      savePreferences: (value) => database.writeUiPreferences(value.values),
      dateEntries: database,
      items: database,
      vault: vault,
      autoUnlockVault: Platform.isAndroid,
      backupExporter: BackupExporter(
        source: BackupSource(database.databaseName),
        vault: vault,
      ),
      backupImporter: BackupImporter(
        databaseName: database.databaseName,
        vault: vault,
      ),
      reminders: Reminders(
        store: database,
        dates: database,
        readItems: database.readItems,
        timeZones: database,
        delivery: NotificationDelivery(history: database),
        deviceDayAt: device_clock.deviceDayAt,
        deviceInstantAt: device_clock.deviceInstantAt,
      ),
      timeZones: database,
      deviceTimeChanges: device_clock.deviceTimeChanges,
    ),
  );
}
