import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/remember_theme.dart';
import '../vault/credential_vault.dart';
import 'backup_exporter.dart';
import 'backup_importer.dart';
import 'restore_page.dart';

class BackupHomePage extends StatelessWidget {
  const BackupHomePage({required this.exporter, this.importer, super.key});

  final BackupExporter exporter;
  final BackupImporter? importer;

  Future<void> _openExport(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => BackupPage(exporter: exporter)),
      );

  Future<void> _openRestore(
    BuildContext context,
    BackupImporter importer,
  ) async {
    final restored = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            RestorePage(importer: importer, openExport: _openExport),
      ),
    );
    if (restored == true && context.mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final restore = importer;
    return Scaffold(
      appBar: AppBar(title: const Text('备份与恢复')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: pagePadding,
              children: [
                const PageHeading(
                  '备份与恢复',
                  caption: Text('在 Android 和 iPhone 之间迁移数据'),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.lock_outline, size: 30),
                        const SizedBox(height: 12),
                        Text(
                          '加密备份',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '备份包含日期条目、物品记录及照片和账号凭据。请妥善保管 .remember 文件与备份口令。',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.upload_outlined),
                        title: const Text('导出加密备份'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openExport(context),
                      ),
                      if (restore != null) const Divider(height: 1, indent: 54),
                      if (restore != null)
                        ListTile(
                          leading: const Icon(Icons.restore),
                          title: const Text('从备份恢复'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openRestore(context, restore),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, required this.exporter});

  final BackupExporter exporter;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final _form = GlobalKey<FormState>();
  final _passphrase = TextEditingController();
  final _confirmation = TextEditingController();
  bool _exporting = false;
  String? _message;

  @override
  void dispose() {
    _passphrase.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    if (_exporting || !_form.currentState!.validate()) return;
    final passphrase = _passphrase.text;
    FocusScope.of(context).unfocus();
    setState(() {
      _exporting = true;
      _message = null;
    });
    try {
      final saved = await widget.exporter.export(passphrase);
      if (!mounted) return;
      if (saved) {
        _passphrase.clear();
        _confirmation.clear();
      }
      setState(() => _message = saved ? '加密备份已保存' : '已取消保存');
    } on VaultException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = switch (error.issue) {
          VaultIssue.cancelled => '已取消设备验证',
          VaultIssue.noDeviceLock => '请先在手机系统设置中启用锁屏密码，再导出备份。',
          VaultIssue.unavailable => '设备验证或凭据读取失败，请重试。',
        };
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.code == 'incomplete_document'
            ? '备份写入失败，保存位置可能有不完整文件。请删除该文件后重试。'
            : '备份导出失败，请重试。';
      });
    } catch (_) {
      if (mounted) setState(() => _message = '备份导出失败，请重试。');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_exporting,
    child: Scaffold(
      appBar: AppBar(title: const Text('导出当前数据')),
      body: SafeArea(
        top: false,
        child: Form(
          key: _form,
          child: ListView(
            padding: pagePadding,
            children: [
              const Text('备份包含日期、物品照片和账号凭据。恢复时需要这份文件和备份口令。'),
              const SizedBox(height: 8),
              _password(
                label: '备份口令',
                controller: _passphrase,
                validate: (value) =>
                    (value ?? '').trim().isEmpty ? '请输入备份口令' : null,
              ),
              _password(
                label: '确认备份口令',
                controller: _confirmation,
                validate: (value) =>
                    value == _passphrase.text ? null : '两次输入的口令不一致',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _exporting ? null : _export,
                child: Text(_exporting ? '正在导出' : '导出备份'),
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

  Widget _password({
    required String label,
    required TextEditingController controller,
    required FormFieldValidator<String> validate,
  }) => TextFormField(
    controller: controller,
    enabled: !_exporting,
    decoration: InputDecoration(labelText: label),
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    validator: validate,
  );
}
