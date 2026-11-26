import 'dart:async';

import 'package:flutter/material.dart';

import 'credential_vault.dart';

class VaultPage extends StatefulWidget {
  const VaultPage({super.key, required this.vault});

  final CredentialVault? vault;

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  late final AppLifecycleListener _lifecycle;
  VaultSession? _awaitingForeground;
  VaultSession? _session;
  List<Credential> _credentials = [];
  String? _message;
  bool _waiting = false;
  int _attempt = 0;
  bool _editing = false;
  int? _revealed;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: () {
        if (_session != null) {
          setState(_lock);
        }
      },
      onHide: () {
        if (_awaitingForeground != null) setState(_lock);
      },
      onResume: () {
        if (_awaitingForeground case final session?) {
          _awaitingForeground = null;
          unawaited(_showCredentials(session));
        }
      },
    );
  }

  void _lock() {
    _attempt++;
    final session = _session ?? _awaitingForeground;
    _session = null;
    _awaitingForeground = null;
    _waiting = false;
    _credentials = [];
    _editing = false;
    _revealed = null;
    _message = null;
    if (session != null) unawaited(_close(session));
  }

  Future<void> _close(VaultSession session) async {
    try {
      await session.lock();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(session.confirmRedactedFrame().catchError((Object _) {}));
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    } catch (_) {
      // The screen is already locked. A dissolved platform channel owns no UI.
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _lock();
    super.dispose();
  }

  Future<void> _unlock() async {
    final attempt = ++_attempt;
    setState(() {
      _waiting = true;
      _message = null;
    });
    try {
      final vault = widget.vault;
      if (vault == null) throw const VaultException(VaultIssue.unavailable);
      final session = await vault.unlock();
      if (!mounted || attempt != _attempt) {
        await _close(session);
        return;
      }
      switch (WidgetsBinding.instance.lifecycleState) {
        case AppLifecycleState.resumed:
          await _showCredentials(session);
        case AppLifecycleState.inactive:
          _awaitingForeground = session;
        default:
          await _close(session);
      }
    } on VaultException catch (error) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _lock();
        _message = switch (error.issue) {
          VaultIssue.noDeviceLock => '请先在手机系统设置中启用锁屏密码，再回来验证身份。',
          VaultIssue.cancelled => null,
          VaultIssue.unavailable => '暂时无法打开保险箱，请重试。',
        };
      });
    } catch (_) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _lock();
        _message = '暂时无法打开保险箱，请重试。';
      });
    } finally {
      if (mounted &&
          attempt == _attempt &&
          _awaitingForeground == null &&
          _waiting) {
        setState(() => _waiting = false);
      }
    }
  }

  Future<void> _showCredentials(VaultSession session) async {
    _session = session;
    try {
      final credentials = await session.read();
      if (!mounted || session != _session) return;
      setState(() {
        _credentials = credentials;
        _waiting = false;
      });
    } catch (_) {
      if (!mounted || session != _session) return;
      setState(() {
        _lock();
        _message = '暂时无法打开保险箱，请重试。';
      });
    }
  }

  Future<void> _add(Credential credential) async {
    final session = _session;
    if (session == null) return;
    await session.add(credential);
    if (!mounted || session != _session) return;
    setState(() {
      _credentials = [credential, ..._credentials];
      _editing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_session == null || _waiting) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 40),
              const SizedBox(height: 16),
              Text('保险箱已上锁', style: Theme.of(context).textTheme.titleLarge),
              if (_message case final message?) ...[
                const SizedBox(height: 8),
                Text(message, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _waiting ? null : _unlock,
                child: Text(_waiting ? '正在验证' : '验证身份'),
              ),
            ],
          ),
        ),
      );
    }

    if (_editing) {
      return _CredentialForm(
        save: _add,
        cancel: () => setState(() => _editing = false),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          onPressed: () => setState(() {
            _revealed = null;
            _editing = true;
          }),
          icon: const Icon(Icons.add),
          label: const Text('添加凭据'),
        ),
        if (_credentials.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('还没有账号凭据')),
        for (final (index, credential) in _credentials.indexed)
          ListTile(
            title: Text(credential.service),
            subtitle: Text(
              index == _revealed
                  ? '${credential.account}\n${credential.password}'
                  : credential.account,
            ),
            trailing: IconButton(
              tooltip: index == _revealed ? '隐藏密码' : '显示密码',
              icon: Icon(
                index == _revealed ? Icons.visibility_off : Icons.visibility,
              ),
              onPressed: () => setState(() {
                _revealed = index == _revealed ? null : index;
              }),
            ),
          ),
      ],
    );
  }
}

class _CredentialForm extends StatefulWidget {
  const _CredentialForm({required this.save, required this.cancel});

  final Future<void> Function(Credential) save;
  final VoidCallback cancel;

  @override
  State<_CredentialForm> createState() => _CredentialFormState();
}

class _CredentialFormState extends State<_CredentialForm> {
  final _form = GlobalKey<FormState>();
  final _service = TextEditingController();
  final _account = TextEditingController();
  final _password = TextEditingController();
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
      padding: const EdgeInsets.all(16),
      children: [
        Text('添加凭据', style: Theme.of(context).textTheme.titleLarge),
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
