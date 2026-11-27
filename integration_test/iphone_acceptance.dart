import 'package:flutter_test/flutter_test.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

import 'annual_dates_test.dart' as annual_dates;
import 'backup_format_test.dart' as backup_format;
import 'backup_portability_test.dart' as backup_portability;
import 'backup_replace_test.dart' as backup_replace;
import 'backup_restore_test.dart' as backup_restore;
import 'item_expiry_test.dart' as item_expiry;
import 'items_test.dart' as items;
import 'lunar_dates_test.dart' as lunar_dates;

void main() {
  annual_dates.main();
  lunar_dates.main();
  items.main();
  item_expiry.main();
  testWidgets('没有设备认证时，原生 iPhone 保险箱保持上锁', (_) async {
    const vault = CredentialVault(RememberDatabase());
    await expectLater(
      vault.unlock().timeout(const Duration(seconds: 8)),
      throwsA(isA<VaultException>()),
    );
  });
  backup_format.main();
  backup_restore.main();
  backup_replace.main();
  backup_portability.main();
}
