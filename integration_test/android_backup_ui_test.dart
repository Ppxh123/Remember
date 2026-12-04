import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/backup/backup_exporter.dart';
import 'package:remember/backup/backup_format.dart';
import 'package:remember/backup/backup_importer.dart';
import 'package:remember/backup/backup_page.dart';
import 'package:remember/backup/backup_snapshot.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  if (const bool.fromEnvironment('REMEMBER_BACKUP_NATIVE_CREDENTIAL_ONLY')) {
    _nativeCredentialBackup();
    return;
  }

  testWidgets('Android 恢复校验失败、替换取消和先导出再确认', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> shot(String name) async {
      if (capture && Platform.isAndroid) {
        await binding.takeScreenshot(name).timeout(const Duration(seconds: 12));
      }
    }

    final stamp = DateTime.now().microsecondsSinceEpoch;
    final workspace = await Directory.systemTemp.createTemp(
      'remember-qa-backup-ui-',
    );
    final source = RememberDatabase(
      databaseName: 'remember-qa-bui-source-$stamp.db',
    );
    final target = RememberDatabase(
      databaseName: 'remember-qa-bui-target-$stamp.db',
    );
    addTearDown(() async {
      await source.close();
      await target.close();
      await workspace.delete(recursive: true);
    });
    const secret = 'fixture-passphrase';
    final date = DateTime.utc(2035, 4, 20);
    final previous = await target.createDate(
      DateEntry(title: '旧日期夹具', targetDate: date),
    );
    final incoming = await source.createDate(
      DateEntry(title: '恢复日期夹具', targetDate: date),
    );
    await source.writeTimeZone(AppTimeZone.device);
    await source.writeReminder((
      scope: ReminderScope.date,
      id: incoming,
    ), const ReminderOptions(leadDays: 1, hour: 8));
    final valid = File('${workspace.path}/qa-valid.remember');
    await BackupSource(source.databaseName).readSnapshot(
      (snapshot) async => writeBackupFile(
        file: valid,
        passphrase: secret,
        records: await snapshot.records(null),
        photos: snapshot.photoBytes(),
      ),
    );
    final bytes = await valid.readAsBytes();
    final unsupported = File('${workspace.path}/qa-future.remember');
    final futureBytes = Uint8List.fromList(bytes)..[8] = 255;
    await unsupported.writeAsBytes(futureBytes);
    final broken = File('${workspace.path}/qa-damaged.remember');
    await broken.writeAsBytes(bytes.sublist(0, bytes.length - 13));

    File? nextDocument;
    var saveCalls = 0;
    Completer<bool>? saveResult;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(BackupExporter.channel, (call) async {
      switch (call.method) {
        case 'cacheDirectory':
          return workspace.path;
        case 'open':
          final selected = nextDocument;
          if (selected == null) return null;
          await selected.copy(call.arguments as String);
          return selected.uri.pathSegments.last;
        case 'save':
          saveCalls++;
          final data = await File(call.arguments as String).readAsBytes();
          expect(String.fromCharCodes(data.take(8)), 'REMEMBER');
          return await saveResult?.future ?? false;
        default:
          throw MissingPluginException(call.method);
      }
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(BackupExporter.channel, null),
    );
    final vault = CredentialVault(target);
    final delivery = _ReminderProbe();
    await tester.pumpWidget(
      MainApp(
        dateEntries: target,
        items: target,
        timeZones: target,
        initialPreferences: const UiPreferences(appearance: ThemeMode.dark),
        vault: vault,
        backupExporter: BackupExporter(
          source: BackupSource(target.databaseName),
          vault: vault,
        ),
        backupImporter: BackupImporter(
          databaseName: target.databaseName,
          vault: vault,
        ),
        reminders: Reminders(
          store: target,
          dates: target,
          readItems: target.readItems,
          timeZones: target,
          delivery: delivery,
          deviceDayAt: (time) async => beijingDayAt(time),
          deviceInstantAt: (day, hour, minute) async =>
              DateTime.utc(day.year, day.month, day.day, hour, minute),
          now: () => DateTime.utc(2026, 12, 1),
        ),
        now: () => DateTime.utc(2026, 12, 1),
      ),
    );
    await tester.pumpAndSettle();
    Finder tab(String label) =>
        find.widgetWithText(NavigationDestination, label);
    await _tap(tester, tab('设置'));
    await _tap(tester, find.text('备份与恢复'));
    await _tap(tester, find.text('从备份恢复'));
    final open = find.text('选择备份文件');
    final validate = find.text('校验备份');
    final field = find.byType(TextField);
    Future<void> unchanged() async {
      expect((await target.read()).single.title, '旧日期夹具');
      expect((await target.read()).single.id, previous);
      expect(await target.readTimeZone(), AppTimeZone.beijing);
      expect(await target.readReminders(), isEmpty);
    }

    await _tap(tester, open);
    expect(find.text('未选择'), findsOneWidget);
    await unchanged();
    Future<void> submit(File file, String passphrase) async {
      nextDocument = file;
      await _tap(tester, open);
      await _wait(tester, find.text(file.uri.pathSegments.last));
      for (
        var frame = 0;
        frame < 40 && tester.widget<TextField>(field).enabled != true;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.widget<TextField>(field).enabled, isTrue);
      final input = tester.widget<TextField>(field);
      input.controller!.text = passphrase;
      input.onChanged?.call(passphrase);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller?.text, passphrase);
      await _tap(tester, validate);
    }

    final confirm = find.text('替换此设备的数据？');
    const damaged = '备份口令错误或文件已损坏，原数据未改动。';
    for (final (file, passphrase, message) in [
      (unsupported, secret, '此备份版本需要更新的莫忘，请更新后重试。'),
      (broken, secret, damaged),
      (valid, 'wrong-fixture-passphrase', damaged),
    ]) {
      await submit(file, passphrase);
      await _wait(tester, find.text(message));
      expect(confirm, findsNothing);
      await unchanged();
    }
    await shot('B01-06-android-backup-wrong-passphrase');
    await submit(valid, secret);
    await _wait(tester, confirm);
    await shot('P44-android-dark-replace-confirm');
    await _tap(tester, find.text('取消'));
    await _wait(tester, find.text('已取消恢复，原数据未改动。'));
    await unchanged();
    await _tap(tester, validate);
    await _wait(tester, confirm);
    await _tap(tester, find.text('先导出当前数据'));
    expect(find.text('创建备份'), findsOneWidget);
    final export = find.text('导出备份');
    await _tap(tester, export);
    expect(saveCalls, 0);
    expect(find.text('请输入备份口令'), findsOneWidget);
    final passwords = find.byType(TextFormField);
    tester.widget<TextFormField>(passwords.at(0)).controller!.text = secret;
    tester.widget<TextFormField>(passwords.at(1)).controller!.text =
        'not-matching';
    await tester.pumpAndSettle();
    await _tap(tester, export);
    expect(saveCalls, 0);
    expect(find.text('两次输入的口令不一致'), findsOneWidget);
    tester.widget<TextFormField>(passwords.at(1)).controller!.text = secret;
    await tester.pumpAndSettle();
    final response = Completer<bool>();
    saveResult = response;
    await _tap(tester, export);
    await _wait(tester, find.text('正在导出'));
    await unchanged();
    response.complete(false);
    await _wait(tester, find.text('已取消保存'));
    expect(saveCalls, 1);
    await shot('B01-02-android-export-cancelled');
    await _tap(tester, find.byType(BackButton));
    await _wait(tester, confirm);
    await unchanged();
    await _tap(tester, find.text('整体替换'));
    await _wait(tester, tab('日期'));
    await _tap(tester, tab('日期'));
    await _wait(tester, find.widgetWithText(ListTile, '恢复日期夹具'));
    expect(find.widgetWithText(ListTile, '旧日期夹具'), findsNothing);
    expect(await target.readTimeZone(), AppTimeZone.device);
    for (var frame = 0; frame < 40 && delivery.pending.isEmpty; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(delivery.pending.single.title, '恢复日期夹具');
    expect(delivery.pending.single.at, DateTime.utc(2035, 4, 19, 8));
    await _tap(tester, tab('保险箱'));
    expect(find.text('保险箱已锁定'), findsOneWidget);
    debugPrint(
      'QA_BACKUP_UI: validation/replace/export-return/notification-refresh passed',
    );
  });
}

void _nativeCredentialBackup() {
  testWidgets('Android 凭据备份独立认证和恢复后重新加密', (tester) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final source = RememberDatabase(
      databaseName: 'remember-qa-native-vault-source-$stamp.db',
    );
    final target = RememberDatabase(
      databaseName: 'remember-qa-native-vault-target-$stamp.db',
    );
    final workspace = await Directory.systemTemp.createTemp(
      'remember-qa-vault-backup-',
    );
    addTearDown(() async {
      await source.close();
      await target.close();
      await workspace.delete(recursive: true);
    });
    const passphrase = 'native-fixture-backup-passphrase';
    const fixture = (
      service: '图书馆夹具',
      account: 'test-fixture-account',
      password: 'test-fixture-secret',
    );
    final vault = CredentialVault(source);
    final targetVault = CredentialVault(target);
    final exporter = BackupExporter(
      source: BackupSource(source.databaseName),
      vault: vault,
    );
    final importer = BackupImporter(
      databaseName: target.databaseName,
      vault: targetVault,
    );
    final portable = File('${workspace.path}/qa-portable.remember');
    var saves = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(BackupExporter.channel, (call) async {
      if (call.method == 'cacheDirectory') return workspace.path;
      if (call.method == 'save') {
        saves++;
        await File(call.arguments as String).copy(portable.path);
        return true;
      }
      throw MissingPluginException(call.method);
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(BackupExporter.channel, null),
    );
    await tester.pumpWidget(MaterialApp(home: BackupPage(exporter: exporter)));
    await tester.pumpAndSettle();
    debugPrint('QA_BACKUP_NATIVE_AUTH_SEED_PIN');
    final originalSession = await vault.unlock();
    await originalSession.addRecord(fixture);
    final original = (await source.readVaultRecords()).single.ciphertext;
    await originalSession.lock();
    await originalSession.confirmRedactedFrame();
    final fields = find.byType(TextFormField);
    tester.widget<TextFormField>(fields.at(0)).controller!.text = passphrase;
    tester.widget<TextFormField>(fields.at(1)).controller!.text = passphrase;
    await tester.pumpAndSettle();
    final export = find.text('导出备份');
    debugPrint('QA_BACKUP_NATIVE_AUTH_EXPORT_CANCEL');
    await _tap(tester, export);
    await _wait(tester, find.text('已取消设备验证'));
    expect(saves, 0);
    expect(await portable.exists(), isFalse);
    debugPrint('QA_BACKUP_NATIVE_AUTH_EXPORT_PIN');
    await _tap(tester, export);
    await _wait(tester, find.text('加密备份已保存'));
    expect(saves, 1);
    expect(
      tester.widget<TextFormField>(fields.at(0)).controller!.text,
      isEmpty,
    );
    final validated = await importer.validate(portable, passphrase);
    expect(validated.hasCredentials, isTrue);
    debugPrint('QA_BACKUP_NATIVE_AUTH_RESTORE_PIN');
    await importer.restore(portable, passphrase, hasCredentials: true);
    final restored = (await target.readVaultRecords()).single.ciphertext;
    expect(restored, isNot(orderedEquals(original)));
    debugPrint('QA_BACKUP_NATIVE_AUTH_VERIFY_PIN');
    final restoredSession = await targetVault.unlock();
    try {
      expect((await restoredSession.readRecords()).single.credential, fixture);
    } finally {
      await restoredSession.lock();
      await restoredSession.confirmRedactedFrame();
    }
    debugPrint(
      'QA_NATIVE_VAULT_BACKUP: independent cancel/retry, authenticated restore and fresh ciphertext',
    );
  });
}

class _ReminderProbe implements ReminderDelivery {
  List<PlannedReminder> pending = [];
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> replacePending(List<PlannedReminder> plans) async =>
      pending = plans;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _wait(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
  await tester.pumpAndSettle();
}
