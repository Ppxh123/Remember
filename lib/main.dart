import 'package:flutter/material.dart';

import 'app/remember_app.dart';
import 'calendar/device_clock.dart' as device_clock;
import 'reminders/notification_delivery.dart';
import 'reminders/reminders.dart';
import 'storage/remember_database.dart';
import 'vault/credential_vault.dart';

void main() {
  const database = RememberDatabase();
  runApp(
    MainApp(
      dateEntries: database,
      items: database,
      vault: CredentialVault(database),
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
