import 'package:flutter/material.dart';

import '../app/remember_theme.dart';
import 'credential_vault.dart';

class CredentialForm extends StatefulWidget {
  const CredentialForm({
    required this.save,
    required this.cancel,
    this.initial,
    super.key,
  });

  final Credential? initial;

  final Future<void> Function(Credential) save;
  final VoidCallback cancel;

  @override
  State<CredentialForm> createState() => _CredentialFormState();
}

class _CredentialFormState extends State<CredentialForm> {
  final _form = GlobalKey<FormState>();
  late final _service = TextEditingController(text: widget.initial?.service);
  late final _account = TextEditingController(text: widget.initial?.account);
  late final _password = TextEditingController(text: widget.initial?.password);
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _service.dispose();
    _account.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.save((
        service: _service.text.trim(),
        account: _account.text.trim(),
        password: _password.text,
      ));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: ListView(
      padding: pagePadding,
      children: [
        PageHeading(widget.initial == null ? '添加凭据' : '编辑凭据'),
        const SizedBox(height: 14),
        _field('服务', _service, trim: true),
        _field('账号', _account, trim: true),
        _field('密码', _password, secret: true),
        if (_failed) const Text('保存凭据失败，请重试'),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('保存凭据'),
        ),
        TextButton(
          onPressed: _saving ? null : widget.cancel,
          child: const Text('取消'),
        ),
      ],
    ),
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    bool trim = false,
    bool secret = false,
  }) => TextFormField(
    controller: controller,
    enabled: !_saving,
    decoration: InputDecoration(labelText: label),
    obscureText: secret,
    autocorrect: false,
    enableSuggestions: false,
    validator: (value) {
      final text = value ?? '';
      return (trim ? text.trim() : text).isEmpty ? '请输入$label' : null;
    },
  );
}
