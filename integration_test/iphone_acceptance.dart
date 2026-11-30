import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember/vault/credential_vault.dart';

import 'annual_dates_test.dart' as annual_dates;
import 'annual_reminders_test.dart' as annual_reminders;
import 'backup_format_test.dart' as backup_format;
import 'backup_portability_test.dart' as backup_portability;
import 'backup_replace_test.dart' as backup_replace;
import 'backup_restore_test.dart' as backup_restore;
import 'date_persistence_test.dart' as date_persistence;
import 'item_expiry_test.dart' as item_expiry;
import 'item_reminders_test.dart' as item_reminders;
import 'items_test.dart' as items;
import 'lunar_dates_test.dart' as lunar_dates;
import 'native_reminder_test.dart' as native_reminders;
import 'ui_redesign_test.dart' as ui_redesign;

void main() {
  const verifying =
      String.fromEnvironment('REMEMBER_RESTART_PHASE') == 'verify';
  const notificationPermission = bool.fromEnvironment(
    'REMEMBER_IOS_NOTIFICATIONS',
  );
  date_persistence.main();
  annual_dates.main();
  lunar_dates.main();
  items.main();
  item_expiry.main();
  if (verifying) {
    backup_portability.verifyAfterRestart();
    if (notificationPermission) {
      native_reminders.main();
      annual_reminders.main();
      item_reminders.main();
    }
    return;
  }
  testWidgets('iPhone 原生保险箱会拒绝不存在的会话', (_) async {
    await expectLater(
      CredentialVault.channel.invokeMethod<void>('decrypt', {'session': -1}),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'locked',
        ),
      ),
    );
  });
  backup_format.main();
  backup_restore.main();
  backup_replace.main();
  backup_portability.main();
  ui_redesign.main();
}
