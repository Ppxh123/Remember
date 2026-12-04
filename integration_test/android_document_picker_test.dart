import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/backup/backup_exporter.dart';
import 'package:remember/backup/backup_importer.dart';
import 'package:remember/backup/backup_snapshot.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android 系统文件选择器导出、取消、恢复',
    skip: !const bool.fromEnvironment('REMEMBER_NATIVE_DOCUMENT_PICKER'),
    (tester) async {
      final run = DateTime.now().microsecondsSinceEpoch;
      final source = RememberDatabase(
        databaseName: 'remember-picker-out-$run.db',
      );
      final target = RememberDatabase(
        databaseName: 'remember-picker-in-$run.db',
      );
      final exporter = BackupExporter(
        source: BackupSource(source.databaseName),
        vault: CredentialVault(source),
      );
      final importer = BackupImporter(
        databaseName: target.databaseName,
        vault: CredentialVault(target),
      );
      const title = 'Android 文件选择器测试记录';
      const passphrase = 'Fixture-only document passphrase';
      await source.add(
        DateEntry(title: title, targetDate: DateTime.utc(2026, 12, 13)),
      );
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Android 文件选择器验收'))),
      );

      debugPrint('REMEMBER_PICKER_SAVE_CANCEL');
      expect(await exporter.export(passphrase), isFalse);
      debugPrint('REMEMBER_PICKER_SAVE_CONFIRM');
      expect(await exporter.export(passphrase), isTrue);
      debugPrint('REMEMBER_PICKER_OPEN_CANCEL');
      expect(await importer.select(), isNull);
      expect(await target.read(), isEmpty);
      debugPrint('REMEMBER_PICKER_OPEN_CONFIRM');
      final document = await importer.select();
      expect(document, isNotNull);
      try {
        final selected = document!;
        final result = await importer.validate(selected.file, passphrase);
        expect(result.hasCredentials, isFalse);
        await importer.restore(
          selected.file,
          passphrase,
          hasCredentials: result.hasCredentials,
        );
        expect((await target.read()).single.title, title);
      } finally {
        await document?.dispose();
      }
      debugPrint('REMEMBER_PICKER_ALL_DONE');
    },
  );
}
