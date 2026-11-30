import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/remember_theme.dart';

import 'credential_form.dart';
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
  List<VaultEntry> _credentials = [];
  String? _message;
  bool _waiting = false;
  int _attempt = 0;
  bool _editing = false;
  VaultEntry? _selected;
  String _query = '';
  final _search = TextEditingController();
  bool _revealAccount = false;
  bool _revealPassword = false;
  bool _changing = false;
  int _formRevision = 0;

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
    _selected = null;
    _query = '';
    _search.clear();
    _revealAccount = false;
    _revealPassword = false;
    _changing = false;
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
    _search.dispose();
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
      final credentials = await session.readEntries();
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

  Future<void> _save(Credential credential) async {
    final session = _session;
    if (session == null) return;
    final selected = _selected;
    if (selected == null) {
      await session.add(credential);
    } else {
      await session.change(selected, credential);
    }
    if (!mounted || session != _session) return;
    setState(() {
      _editing = false;
      _closeDetail();
      _waiting = true;
    });
    await _showCredentials(session);
  }

  void _closeDetail() {
    _selected = null;
    _revealAccount = false;
    _revealPassword = false;
  }

  void _beginForm() => setState(() {
    _editing = true;
    _revealAccount = false;
    _revealPassword = false;
    _formRevision++;
  });

  Future<void> _delete(VaultEntry entry) async {
    final session = _session;
    if (session == null || _changing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条凭据？'),
        content: const Text('凭据将从本机保险箱移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _session != session) return;
    setState(() => _changing = true);
    try {
      await session.change(entry, null);
      if (!mounted || _session != session) return;
      setState(() {
        _closeDetail();
        _waiting = true;
      });
      await _showCredentials(session);
    } catch (_) {
      if (mounted && _session == session) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('删除凭据失败，请重试')));
      }
    } finally {
      if (mounted && _session == session) setState(() => _changing = false);
    }
  }

  Future<void> _copy(String value) async {
    final session = _session;
    if (session == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted && _session == session) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已复制')));
      }
    } catch (_) {
      if (mounted && _session == session) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('复制失败，请重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final selected = _selected;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: switch ((session, _waiting, _editing, selected)) {
          (null, _, _, _) || (_, true, _, _) => _locked(context),
          (_, _, true, _) => PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) setState(() => _editing = false);
            },
            child: CredentialForm(
              key: ValueKey(_formRevision),
              initial: selected?.credential,
              save: _save,
              cancel: () => setState(() => _editing = false),
            ),
          ),
          (final VaultSession active, _, _, final VaultEntry entry) => PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) setState(_closeDetail);
            },
            child: _detail(entry, active.canEdit),
          ),
          _ => _list(context),
        },
      ),
    );
  }

  Widget _locked(BuildContext context) => ListView(
    padding: pagePadding,
    children: [
      const PageHeading('保险箱', caption: Text('私人凭据')),
      const SizedBox(height: 30),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 42),
        child: Column(
          children: [
            const IconTile(Icons.lock_outline, size: 96),
            const SizedBox(height: 16),
            Text('保险箱已上锁', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '使用设备身份验证，\n安全访问你的账号凭据。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(message, textAlign: TextAlign.center),
              ),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 220),
              child: FilledButton.icon(
                onPressed: _waiting ? null : _unlock,
                icon: const Icon(Icons.fingerprint),
                label: Text(_waiting ? '正在验证' : '验证身份'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
              ),
            ),
            const SizedBox(height: 12),
            Text('离开保险箱时自动上锁', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ],
  );

  Widget _list(BuildContext context) {
    final matches = _credentials.where((entry) {
      final value = entry.credential;
      return '${value.service} ${value.account}'.toLowerCase().contains(_query);
    });
    return ListView(
      padding: pagePadding,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        PageHeading(
          '保险箱',
          caption: Text('已解锁 · ${_credentials.length} 条凭据'),
          actions: [
            PageAction('立即锁定', Icons.lock_outline, () => setState(_lock)),
            PageAction('添加凭据', Icons.add, _beginForm, primary: true),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          decoration: const InputDecoration(
            hintText: '搜索服务或账号',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          controller: _search,
        ),
        const SizedBox(height: 14),
        Card(
          child: Column(
            children: [
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(_credentials.isEmpty ? '还没有账号凭据' : '没有匹配凭据'),
                ),
              for (final (index, entry) in matches.indexed) ...[
                if (index > 0) const Divider(height: 1, indent: 62),
                ListTile(
                  leading: _serviceIcon(context, entry.credential.service),
                  title: Text(entry.credential.service),
                  subtitle: Text(entry.credential.account),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => _selected = entry);
                  },
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            '离开保险箱或应用切入后台时自动上锁。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _serviceIcon(BuildContext context, String service) => CircleAvatar(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
    foregroundColor: Theme.of(context).colorScheme.onSurface,
    child: Text(service.characters.firstOrNull?.toUpperCase() ?? '?'),
  );

  Widget _detail(VaultEntry entry, bool editable) {
    final record = entry.credential;
    return ListView(
      padding: pagePadding,
      children: [
        PageHeading(
          '凭据详情',
          actions: [
            PageAction(
              '返回凭据列表',
              Icons.arrow_back,
              () => setState(_closeDetail),
            ),
            if (editable)
              PageAction(
                '编辑凭据',
                Icons.edit_outlined,
                _changing ? null : _beginForm,
              ),
          ],
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: _serviceIcon(context, record.service),
            title: Text(
              record.service,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Column(
            children: [
              _field(
                context,
                '账号',
                record.account,
                _revealAccount,
                () => setState(() => _revealAccount = !_revealAccount),
              ),
              const Divider(height: 1, indent: 16),
              _field(
                context,
                '密码',
                record.password,
                _revealPassword,
                () => setState(() => _revealPassword = !_revealPassword),
              ),
            ],
          ),
        ),
        if (editable)
          ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('删除凭据'),
            onTap: _changing ? null : () => _delete(entry),
          ),
      ],
    );
  }

  Widget _field(
    BuildContext context,
    String label,
    String value,
    bool revealed,
    VoidCallback onToggle,
  ) => ListTile(
    title: Text(label),
    subtitle: Text(revealed ? value : '••••••••'),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: '${revealed ? '隐藏' : '显示'}$label',
          onPressed: onToggle,
          icon: Icon(
            revealed
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
        ),
        IconButton(
          tooltip: '复制$label',
          onPressed: () => _copy(value),
          icon: const Icon(Icons.copy_outlined),
        ),
      ],
    ),
  );
}
