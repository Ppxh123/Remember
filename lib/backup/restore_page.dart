import 'dart:async';

import 'package:flutter/material.dart';

import '../app/remember_theme.dart';
import '../vault/credential_vault.dart';
import 'backup_format.dart';
import 'backup_importer.dart';

enum _Replacement { export, confirm }

class RestorePage extends StatefulWidget {
  const RestorePage({
    super.key,
    required this.importer,
    required this.openExport,
  });

  final BackupImporter importer;
  final Future<void> Function(BuildContext context) openExport;

  @override
  State<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<RestorePage> {
  final _passphrase = TextEditingController();
  BackupDocument? _document;
  bool _working = false;
  String? _message;

  @override
  void dispose() {
    _passphrase.dispose();
    final document = _document;
    if (document != null) unawaited(document.dispose());
    super.dispose();
  }

  Future<void> _select() async {
    if (_working) return;
    setState(() {
      _working = true;
      _message = null;
    });
    try {
      final selected = await widget.importer.select();
      if (selected == null) return;
      if (!mounted) {
        await selected.dispose();
        return;
      }
      final previous = _document;
      setState(() {
        _document = selected;
        _passphrase.clear();
      });
      await previous?.dispose();
    } catch (_) {
      if (mounted) setState(() => _message = '读取备份文件失败，请重试。');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _restore() async {
    final document = _document;
    final passphrase = _passphrase.text;
    if (document == null || _working) return;
    if (passphrase.trim().isEmpty) {
      setState(() => _message = '请输入备份口令。');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _working = true;
      _message = null;
    });
    var restored = false;
    try {
      final validated = await widget.importer.validate(
        document.file,
        passphrase,
      );
      if (!mounted) return;
      final hasLocalData = await widget.importer.hasLocalData();
      if (!mounted) return;
      if (hasLocalData && !await _confirmReplacement()) {
        _message = '已取消恢复，原数据未改动。';
        return;
      }
      if (!mounted) return;
      await widget.importer.restore(
        document.file,
        passphrase,
        hasCredentials: validated.hasCredentials,
        replaceExisting: hasLocalData,
      );
      restored = true;
    } on UnsupportedBackupVersion {
      _message = '此备份版本需要更新的莫忘，请更新后重试。';
    } on FormatException {
      _message = '备份口令错误或文件已损坏，原数据未改动。';
    } on ExistingBackupData {
      _message = '本机记录刚刚发生变化，请重新校验备份并确认是否替换。';
    } on VaultException catch (error) {
      _message = switch (error.issue) {
        VaultIssue.cancelled => '已取消设备验证，原数据未改动。',
        VaultIssue.noDeviceLock => '请先设置系统锁屏密码，再恢复账号凭据。',
        VaultIssue.unavailable => '无法保护恢复的账号凭据，原数据未改动。',
      };
    } catch (_) {
      _message = '恢复失败，原数据未改动。请重试。';
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (mounted && restored) Navigator.of(context).pop(true);
  }

  Future<bool> _confirmReplacement() async {
    while (true) {
      if (!mounted) return false;
      final choice = await showDialog<_Replacement>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('替换此设备的数据？'),
          content: const Text(
            '备份校验通过。恢复将整体替换本机的日期、物品、照片、凭据、提醒及应用时区。你可以先导出当前数据。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(_Replacement.export),
              child: const Text('先导出当前数据'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_Replacement.confirm),
              child: const Text('整体替换'),
            ),
          ],
        ),
      );
      if (choice == _Replacement.confirm) return true;
      if (!mounted || choice != _Replacement.export) return false;
      await widget.openExport(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_working,
    child: Scaffold(
      appBar: AppBar(title: const Text('从备份恢复')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: pagePadding,
          children: [
            const Text('选择 .remember 文件，并输入导出时设置的备份口令。'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _working ? null : _select,
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('选择备份文件'),
            ),
            if (_document case final document?)
              Text(document.name, maxLines: 2, overflow: TextOverflow.ellipsis),
            TextField(
              controller: _passphrase,
              enabled: !_working && _document != null,
              decoration: const InputDecoration(labelText: '备份口令'),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _working || _document == null ? null : _restore,
              child: Text(_working ? '处理中…' : '校验备份'),
            ),
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(liveRegion: true, child: Text(message)),
              ),
          ],
        ),
      ),
    ),
  );
}
