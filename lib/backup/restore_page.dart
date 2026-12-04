import 'dart:async';

import 'package:flutter/material.dart';

import '../vault/credential_vault.dart';
import '../app/remember_ui.dart';
import 'backup_format.dart';
import 'backup_importer.dart';

typedef _Replacement = ({bool confirmed, Rect? exportSource});

class RestorePage extends StatefulWidget {
  const RestorePage({
    super.key,
    required this.importer,
    required this.openExport,
  });

  final BackupImporter importer;
  final Future<void> Function(BuildContext context, Rect? source) openExport;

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
      final choice = await showRememberSheet<_Replacement>(
        context,
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHeader(title: '替换此设备的数据？'),
            const SizedBox(height: 8),
            const Text('备份校验通过。恢复将整体替换本机的日期、物品、凭据和应用时区。你可以先导出当前数据。'),
            const SizedBox(height: 16),
            Builder(
              builder: (source) => RememberPress.button(
                OutlinedButton(
                  onPressed: () => Navigator.pop<_Replacement>(context, (
                    confirmed: false,
                    exportSource: RememberZoomRoute.captureSource(source),
                  )),
                  child: const Text('先导出当前数据'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            RememberPress.button(
              FilledButton(
                onPressed: () => Navigator.pop<_Replacement>(context, (
                  confirmed: true,
                  exportSource: null,
                )),
                child: const Text('整体替换'),
              ),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return false;
      if (choice.confirmed) return true;
      await widget.openExport(context, choice.exportSource);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_working,
      child: Scaffold(
        appBar: AppBar(title: const Text('从备份恢复')),
        body: SafeArea(
          top: false,
          child: PageWidth(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('恢复记录', style: theme.textTheme.headlineLarge),
                const SizedBox(height: 6),
                Text(
                  '选择 .remember 文件，并输入导出时设置的备份口令。',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                SurfaceGroup(
                  children: [
                    ListTile(
                      title: const Text('选择备份文件'),
                      subtitle: Text(_document?.name ?? '未选择'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _working ? null : _select,
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    TextField(
                      controller: _passphrase,
                      onChanged: (_) => setState(() {}),
                      enabled: !_working && _document != null,
                      decoration: const InputDecoration(labelText: '备份口令'),
                      obscureText: true,
                      enableIMEPersonalizedLearning: false,
                      autocorrect: false,
                      enableSuggestions: false,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                RememberPress.button(
                  FilledButton(
                    onPressed:
                        _working ||
                            _document == null ||
                            _passphrase.text.trim().isEmpty
                        ? null
                        : _restore,
                    child: Text(_working ? '处理中…' : '校验备份'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    '校验失败不会修改本机记录。',
                    style: theme.textTheme.bodySmall,
                  ),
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
      ),
    );
  }
}
