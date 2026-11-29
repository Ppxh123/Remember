import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../vault/credential_vault.dart';
import 'backup_exporter.dart';
import 'backup_importer.dart';
import 'restore_page.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, required this.exporter, this.importer});

  final BackupExporter exporter;
  final BackupImporter? importer;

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
      appBar: AppBar(title: Text(widget.importer == null ? '导出当前数据' : '备份与恢复')),
      body: SafeArea(
        top: false,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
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
              if (widget.importer case final importer?) ...[
                const Divider(height: 32),
                OutlinedButton.icon(
                  onPressed: _exporting
                      ? null
                      : () async {
                          final restored = await Navigator.of(context)
                              .push<bool>(
                                MaterialPageRoute(
                                  builder: (_) => RestorePage(
                                    importer: importer,
                                    openExport: (context) async {
                                      await Navigator.of(context).push<void>(
                                        MaterialPageRoute(
                                          builder: (_) => BackupPage(
                                            exporter: widget.exporter,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                          if (context.mounted && restored == true) {
                            Navigator.of(context).pop(true);
                          }
                        },
                  icon: const Icon(Icons.restore_rounded),
                  label: const Text('从备份恢复'),
                ),
              ],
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
