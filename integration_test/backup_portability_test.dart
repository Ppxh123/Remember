import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/backup/backup_exporter.dart';
import 'package:remember/backup/backup_importer.dart';
import 'package:remember/backup/backup_snapshot.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';
import 'package:sodium_libs/sodium_libs_sumo.dart';

const _passphrase = 'RememberPortability2026';
const _androidBackup = String.fromEnvironment('REMEMBER_ANDROID_BACKUP');
const _runId = String.fromEnvironment('REMEMBER_BACKUP_RUN');
const _fixturePhoto =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEklEQVR4nGP8z4AdMOEQH6QSAM1BAQ/oQeJvAAAAAElFTkSuQmCC';
const _fixtureCredential = (
  service: 'MowangVaultFixture26',
  account: 'MowangAccountFixture26',
  password: 'MowangPassFixture26',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('恢复 Android 实际备份并导出可供反向恢复的文件', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final cache = (await BackupExporter.channel.invokeMethod<String>(
      'cacheDirectory',
    ))!;
    final work = await Directory(cache).createTemp('portability-');
    final incoming = File('${work.path}/android.remember');
    await incoming.writeAsBytes(base64Decode(_androidBackup));
    final outgoing = File(
      Platform.isIOS
          ? '$cache/remember-iphone.remember'
          : '$cache/remember-transfer-check.remember',
    );
    final target = _targetDatabase();
    final vault = CredentialVault(target);
    final sodium = await SodiumSumoInit.init();
    final simulatorVault = Platform.isIOS ? null : _SimulatedVault(sodium);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(CredentialVault.channel, null);
      messenger.setMockMethodCallHandler(BackupExporter.channel, null);
      simulatorVault?.dispose();
      await target.close();
      await work.delete(recursive: true);
    });

    // The local Android test run has no interactive PIN prompt. The iPhone
    // run uses the real native vault with the simulator's authentication.
    if (simulatorVault != null) {
      messenger.setMockMethodCallHandler(
        CredentialVault.channel,
        simulatorVault.handle,
      );
    }
    final transfer = BackupImporter(
      databaseName: target.databaseName,
      vault: vault,
    );
    await expectLater(
      transfer.validate(incoming, 'wrong-password'),
      throwsFormatException,
    );
    expect(await transfer.hasLocalData(), isFalse);
    final validated = await transfer.validate(incoming, _passphrase);
    expect(validated.hasCredentials, isTrue);
    await transfer.restore(
      incoming,
      _passphrase,
      hasCredentials: validated.hasCredentials,
    );
    await target.close();

    final date = (await target.read()).single;
    expect(date.title, 'Android transfer birthday');
    expect(date.lunarDate?.signedMonth, -2);
    expect(date.targetDate, DateTime.utc(2042, 3, 31));
    final item = (await target.readItems()).single;
    expect(item.name, 'Android transfer item');
    expect(item.expiry?.shelfLife?.amount, 1);
    expect(await target.readItemPhotos(item.id), [base64Decode(_fixturePhoto)]);
    expect(await target.readTimeZone(), AppTimeZone.device);
    expect((await target.readReminders()).single.options.hour, 11);
    expect(simulatorVault?.session, isNull);
    final ciphertext = (await target.readCredentialCiphertexts()).single;
    expect(
      latin1.decode(ciphertext),
      isNot(contains(_fixtureCredential.password)),
    );
    final session = await vault.unlock();
    expect(await session.read(), [_fixtureCredential]);
    await session.lock();
    await session.confirmRedactedFrame();
    await expectLater(session.read(), throwsA(isA<VaultException>()));

    await target.add(
      DateEntry(
        title: 'iPhone transfer marker',
        targetDate: DateTime.utc(2042, 6, 18),
      ),
    );
    messenger.setMockMethodCallHandler(BackupExporter.channel, (call) async {
      switch (call.method) {
        case 'cacheDirectory':
          return cache;
        case 'open':
          await incoming.copy(call.arguments as String);
          return 'Android transfer.remember';
        case 'save':
          await File(call.arguments as String).copy(outgoing.path);
          return true;
      }
      throw MissingPluginException(call.method);
    });
    final exporter = BackupExporter(
      source: BackupSource(target.databaseName),
      vault: vault,
    );
    await tester.pumpWidget(
      MainApp(
        dateEntries: target,
        timeZones: target,
        items: target,
        vault: vault,
        backupImporter: transfer,
        backupExporter: exporter,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(NavigationDestination, '设置'));
    await _tap(tester, find.text('备份与恢复'));
    await _tap(tester, find.text('从备份恢复'));
    await _tap(tester, find.text('选择备份文件'));
    await _waitFor(tester, find.text('Android transfer.remember'));
    await tester.enterText(find.byType(TextField), _passphrase);
    await _tap(tester, find.text('校验备份'));
    await _waitFor(tester, find.text('替换此设备的数据？'));
    await _tap(tester, find.text('先导出当前数据'));
    final beforeExport = await vault.unlock();
    final passwords = find.byType(TextFormField);
    await tester.enterText(passwords.at(0), _passphrase);
    await tester.enterText(passwords.at(1), _passphrase);
    await _tap(tester, find.text('导出备份'));
    await _waitFor(tester, find.text('加密备份已保存'));
    expect(await outgoing.length(), greaterThan(100));
    expect(simulatorVault?.session, isNull);
    await expectLater(
      beforeExport.read(ciphertexts: [ciphertext]),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'locked',
        ),
      ),
    );
    await _tap(tester, find.byType(BackButton));
    await _waitFor(tester, find.text('替换此设备的数据？'));
    await _tap(tester, find.text('取消'));
    await _waitFor(tester, find.text('已取消恢复，原数据未改动。'));
    expect(
      (await target.read()).map((entry) => entry.title),
      contains('iPhone transfer marker'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: _androidBackup.isEmpty);
}

void verifyAfterRestart() {
  testWidgets('iPhone 重启后使用原生保险箱读回迁移凭据', (_) async {
    final target = _targetDatabase();
    addTearDown(target.close);
    final entries = await target.read();
    expect(
      entries.map((entry) => entry.title),
      contains('iPhone transfer marker'),
    );
    final vault = CredentialVault(target);
    final session = await vault.unlock();
    try {
      expect(await session.read(), [_fixtureCredential]);
    } finally {
      await session.lock();
      await session.confirmRedactedFrame();
    }
  }, skip: _runId.isEmpty);
}

RememberDatabase _targetDatabase() => RememberDatabase(
  databaseName:
      'backup-transfer-${_runId.isEmpty ? DateTime.now().microsecondsSinceEpoch : _runId}.db',
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 50; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}

final class _SimulatedVault {
  _SimulatedVault(SodiumSumo sodium)
    : _box = sodium.crypto.secretBox,
      _random = sodium.randombytes,
      _key = sodium.crypto.secretBox.keygen();

  final SecretBox _box;
  final Randombytes _random;
  final SecureKey _key;
  int _nextSession = 0;
  int? session;

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'unlock':
        return session = ++_nextSession;
      case 'lock':
        if (call.arguments == session) session = null;
        return null;
      case 'redacted':
        return null;
      case 'encrypt':
      case 'decrypt':
        final args = call.arguments as Map<Object?, Object?>;
        if (session == null || args['session'] != session) {
          throw PlatformException(code: 'locked');
        }
        final bytes = args['bytes'] as Uint8List;
        if (call.method == 'encrypt') {
          final nonce = _random.buf(_box.nonceBytes);
          return Uint8List.fromList([
            ...nonce,
            ..._box.easy(message: bytes, nonce: nonce, key: _key),
          ]);
        }
        return _box.openEasy(
          cipherText: Uint8List.sublistView(bytes, _box.nonceBytes),
          nonce: Uint8List.sublistView(bytes, 0, _box.nonceBytes),
          key: _key,
        );
    }
    throw MissingPluginException(call.method);
  }

  void dispose() => _key.dispose();
}
