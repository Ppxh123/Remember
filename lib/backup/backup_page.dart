import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/remember_ui.dart';
import '../vault/credential_vault.dart';
import 'backup_exporter.dart';
import 'backup_importer.dart';
import 'restore_page.dart';

class BackupHomePage extends StatelessWidget {
  const BackupHomePage({super.key, required this.exporter, this.importer});

  final BackupExporter exporter;
  final BackupImporter? importer;

  Widget _exportPage(BuildContext context) => BackupPage(exporter: exporter);

  Future<void> _openExportFromConfirmation(
    BuildContext context,
    Rect? source,
  ) => Navigator.of(context).push<void>(
    RememberZoomRoute.fromDismissedSource(source, builder: _exportPage),
  );

  Future<void> _restore(
    BuildContext context,
    BuildContext source,
    BackupImporter importer,
  ) async {
    final restored = await Navigator.of(context).push<bool>(
      RememberZoomRoute(
        source,
        builder: (_) => RestorePage(
          importer: importer,
          openExport: _openExportFromConfirmation,
        ),
      ),
    );
    if (context.mounted && restored == true) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('备份与恢复')),
      body: SafeArea(
        top: false,
        child: PageWidth(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SurfaceGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(26),
                    child: Column(
                      children: [
                        const Icon(Icons.save_alt, size: 38),
                        const SizedBox(height: 14),
                        Text(
                          '你的记录，由你保管',
                          style: theme.textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '将日期、物品照片和账号凭据保存为加密文件。',
                          style: theme.textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SurfaceGroup(
                children: [
                  Builder(
                    builder: (source) => ListTile(
                      leading: const Icon(Icons.upload_outlined),
                      title: const Text('导出加密备份'),
                      subtitle: const Text('保存为 .remember 文件'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(source).push<void>(
                        RememberZoomRoute(source, builder: _exportPage),
                      ),
                    ),
                  ),
                  if (importer case final available?) ...[
                    const Divider(indent: 54, endIndent: 16),
                    Builder(
                      builder: (source) => ListTile(
                        leading: const Icon(Icons.folder_open_outlined),
                        title: const Text('从备份恢复'),
                        subtitle: const Text('选择文件并验证备份口令'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _restore(context, source, available),
                      ),
                    ),
                  ],
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '请妥善保管文件和口令。恢复备份会整体替换本机记录。',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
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
  final _passphrase = RememberPasswordController();
  final _confirmation = RememberPasswordController();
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
      appBar: AppBar(title: const Text('导出加密备份')),
      body: SafeArea(
        top: false,
        child: PageWidth(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('创建备份', style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: 6),
                Text(
                  '备份包含日期、物品照片和账号凭据。恢复时需要这份文件和备份口令。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                SurfaceGroup(
                  children: [
                    _password(
                      label: '备份口令',
                      controller: _passphrase,
                      validate: (value) =>
                          (value ?? '').trim().isEmpty ? '请输入备份口令' : null,
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    _password(
                      label: '确认备份口令',
                      controller: _confirmation,
                      validate: (value) =>
                          value == _passphrase.text ? null : '两次输入的口令不一致',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                RememberPress.button(
                  FilledButton(
                    onPressed: _exporting ? null : _export,
                    child: Text(_exporting ? '正在导出' : '导出备份'),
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
    ),
  );

  Widget _password({
    required String label,
    required RememberPasswordController controller,
    required FormFieldValidator<String> validate,
  }) => RememberPasswordField(
    label: label,
    controller: controller,
    enabled: !_exporting,
    validator: validate,
  );
}
