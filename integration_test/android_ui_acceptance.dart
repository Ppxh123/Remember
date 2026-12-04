import 'package:integration_test/integration_test.dart';

import 'annual_dates_test.dart' as annual_dates;
import 'annual_reminders_test.dart' as annual_reminders;
import 'backup_format_test.dart' as backup_format;
import 'backup_replace_test.dart' as backup_replace;
import 'backup_restore_test.dart' as backup_restore;
import 'date_persistence_test.dart' as date_persistence;
import 'item_expiry_test.dart' as item_expiry;
import 'item_reminders_test.dart' as item_reminders;
import 'items_test.dart' as items;
import 'lunar_dates_test.dart' as lunar_dates;
import 'native_reminder_test.dart' as native_reminder;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  date_persistence.main();
  annual_dates.main();
  lunar_dates.main();
  items.main();
  item_expiry.main();
  backup_format.main();
  backup_restore.main();
  backup_replace.main();
  annual_reminders.main();
  item_reminders.main();
  native_reminder.main();
}
