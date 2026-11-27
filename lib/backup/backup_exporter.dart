import 'dart:io';

import 'package:flutter/services.dart';

import '../vault/credential_vault.dart';
import 'backup_format.dart';
import 'backup_snapshot.dart';

final class BackupExporter {
  const BackupExporter({required this.source, required this.vault});

  static const channel = MethodChannel('io.github.ppxh123.remember/backup');
  final BackupSource source;
  final CredentialVault vault;

  Future<bool> export(String passphrase) async {
    final root = await channel.invokeMethod<String>('cacheDirectory');
    if (root == null) throw StateError('Backup cache unavailable');
    final staging = await Directory(root).createTemp('remember-backup-');
    try {
      final date = DateTime.now().toIso8601String().substring(0, 10);
      final file = File('${staging.path}/莫忘-$date.remember');
      var session = await source.hasCredentials()
          ? await vault.unlock(reason: '验证身份以导出含账号凭据的备份')
          : null;
      Future<void> lockVault() async {
        final authenticated = session;
        if (authenticated == null) return;
        session = null;
        await authenticated.lock();
        await authenticated.confirmRedactedFrame();
      }

      try {
        await source.readSnapshot((snapshot) async {
          final records = await snapshot.records(session);
          await lockVault();
          await writeBackupFile(
            file: file,
            passphrase: passphrase,
            records: records,
            photos: snapshot.photoBytes(),
          );
        });
      } finally {
        await lockVault();
      }
      return await channel.invokeMethod<bool>('save', file.path) ?? false;
    } finally {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // The cache contains only encrypted bytes. Preserve the save outcome.
      }
    }
  }
}
