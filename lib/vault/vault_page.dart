import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;

import '../app/remember_ui.dart';
import 'credential_vault.dart';

class VaultPage extends StatefulWidget {
  const VaultPage({super.key, required this.vault, this.autoUnlock = false});

  final CredentialVault? vault;
  final bool autoUnlock;

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  late final AppLifecycleListener _lifecycle;
  Timer? _autoUnlock;
  VaultSession? _awaitingForeground;
  VaultSession? _session;
  List<VaultRecord> _credentials = [];
  String? _message;
  bool _waiting = false;
  bool _legacyCredentialActivity = false;
  int _attempt = 0;
  VaultRecord? _selected;
  ({int? id, String query, double offset})? _returnTo;
  bool _verifyOnResume = false;
  final _listScroll = ScrollController();
  bool _deleting = false;
  bool _revealed = false;
  final _search = TextEditingController();
  final _subpageRevision = ValueNotifier(0);
  final _subpages = <Route<dynamic>>{};
  MaterialPageRoute<void>? _detailRoute;
  MaterialPageRoute<void>? _formRoute;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        if (_session != null) {
          _returnTo ??= (
            id: _selected?.id,
            query: _search.text,
            offset: _listScroll.hasClients ? _listScroll.offset : 0,
          );
          _verifyOnResume = true;
          setState(() => _lock(keepReturn: true));
        } else if (_awaitingForeground != null ||
            (Platform.isAndroid && _waiting && !_legacyCredentialActivity)) {
          setState(() => _lock(keepReturn: _returnTo != null));
        }
      },
      onResume: () {
        if (_awaitingForeground case final session?) {
          _awaitingForeground = null;
          unawaited(_showCredentials(session));
        } else if (_verifyOnResume) {
          _verifyOnResume = false;
          unawaited(_unlock());
        }
      },
    );
    if (widget.autoUnlock && widget.vault != null) {
      _autoUnlock = Timer(const Duration(milliseconds: 180), () {
        if (mounted &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          unawaited(_unlock());
        }
      });
    }
  }

  void _lock({bool disposing = false, bool keepReturn = false}) {
    if (!keepReturn) {
      _returnTo = null;
      _verifyOnResume = false;
    }
    _attempt++;
    final session = _session ?? _awaitingForeground;
    _session = null;
    _awaitingForeground = null;
    _waiting = false;
    _legacyCredentialActivity = false;
    _credentials = [];
    _deleting = false;
    _revealed = false;
    _selected = null;
    _search.clear();
    _message = null;
    _dismissSubpages(
      refresh: !disposing,
      keepDetail: keepReturn && _returnTo?.id != null,
    );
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
    _autoUnlock?.cancel();
    _lifecycle.dispose();
    _lock(disposing: true);
    _subpageRevision.dispose();
    _search.dispose();
    _listScroll.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    _autoUnlock?.cancel();
    if (_waiting || _session != null) return;
    final attempt = ++_attempt;
    setState(() {
      _waiting = true;
      _legacyCredentialActivity = false;
      _message = null;
    });
    try {
      final vault = widget.vault;
      if (vault == null) throw const VaultException(VaultIssue.unavailable);
      if (Platform.isAndroid) {
        final legacy = await vault.usesLegacyCredentialActivity();
        if (!mounted || attempt != _attempt) return;
        _legacyCredentialActivity = legacy;
      }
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
        _lock(keepReturn: true);
        _message = switch (error.issue) {
          VaultIssue.noDeviceLock => '请先在手机系统设置中启用锁屏密码，再回来验证身份。',
          VaultIssue.cancelled => null,
          VaultIssue.unavailable => '暂时无法打开保险箱，请重试。',
        };
      });
    } catch (_) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _lock(keepReturn: true);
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
      final credentials = await session.readRecords();
      if (!mounted || session != _session) return;
      final location = _returnTo;
      final record = location?.id == null
          ? null
          : credentials
                .where((record) => record.id == location!.id)
                .firstOrNull;
      _returnTo = null;
      setState(() {
        _credentials = credentials;
        _waiting = false;
        _selected = _detailRoute == null ? null : record;
        if (location != null) _search.text = location.query;
      });
      if (_detailRoute != null && record == null) {
        _dismissSubpages(refresh: true);
      } else {
        _subpageRevision.value++;
      }
      if (location != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || session != _session) return;
          if (_listScroll.hasClients) {
            _listScroll.jumpTo(
              location.offset.clamp(0.0, _listScroll.position.maxScrollExtent),
            );
          }
        });
      }
    } catch (_) {
      if (!mounted || session != _session) return;
      setState(() {
        _lock(keepReturn: true);
        _message = '暂时无法打开保险箱，请重试。';
      });
    }
  }

  Future<void> _saveCredential(Credential credential) async {
    final session = _session;
    if (session == null) throw const VaultException(VaultIssue.cancelled);
    final previous = _selected;
    final id = previous?.id;
    if (id == null) {
      final created = await session.addRecord(credential);
      if (!mounted || session != _session) return;
      setState(() {
        _credentials = [(id: created, credential: credential), ..._credentials];
      });
    } else {
      await session.update(id, credential);
      if (!mounted || session != _session) return;
      final updated = (id: id, credential: credential);
      setState(() {
        _credentials = [
          for (final record in _credentials) record.id == id ? updated : record,
        ];
        _selected = updated;
        _revealed = false;
      });
      _subpageRevision.value++;
    }
  }

  void _notify(String message) {
    showRememberToast(_detailRoute?.subtreeContext ?? context, message);
  }

  Future<void> _copy(String value) async {
    final session = _session;
    final selected = _selected;
    if (session == null || selected == null || _deleting) return;
    try {
      await session.copy(value);
      if (mounted && session == _session && _selected == selected) {
        _notify('已复制');
      }
    } catch (_) {
      if (mounted && session == _session && _selected == selected) {
        _notify('复制失败，请重试');
      }
    }
  }

  Future<void> _delete(VaultRecord record) async {
    final session = _session;
    final id = record.id;
    if (session == null || id == null || _deleting) return;
    _revealed = false;
    _subpageRevision.value++;
    final confirmed = await confirmRemoval(
      context,
      title: '删除这条凭据？',
      message: '这条账号凭据会从本机删除。',
      onRouteCreated: (route) {
        _subpages.add(route);
        unawaited(route.completed.then((_) => _subpages.remove(route)));
      },
    );
    if (!confirmed || !mounted || session != _session || _selected != record) {
      return;
    }
    _deleting = true;
    _subpageRevision.value++;
    try {
      await session.delete(id);
      if (mounted && session == _session) {
        setState(() {
          _credentials = _credentials.where((value) => value.id != id).toList();
          _deleting = false;
        });
        if (_detailRoute case final route? when route.isCurrent) {
          route.navigator?.pop();
        }
      }
    } catch (_) {
      if (mounted && session == _session) {
        _deleting = false;
        _subpageRevision.value++;
        _notify('删除凭据失败，请重试');
      }
    }
  }

  String _initial(Credential credential) =>
      credential.service.characters.firstOrNull?.toUpperCase() ?? '•';

  MaterialPageRoute<void> _subpage(
    WidgetBuilder builder, {
    required BuildContext source,
    bool detail = false,
  }) {
    final session = _session;
    Widget page(BuildContext context) => Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _subpageRevision,
          builder: (context, _) {
            if (!mounted) return const SizedBox.expand();
            if (detail) {
              return _selected == null || _waiting
                  ? _buildLocked(context, inDetail: true)
                  : builder(context);
            }
            return session == _session
                ? builder(context)
                : const SizedBox.expand();
          },
        ),
      ),
    );
    return RememberZoomRoute<void>(source, builder: page);
  }

  Future<void> _pushSubpage(MaterialPageRoute<void> route) async {
    _subpages.add(route);
    await Navigator.of(context).push(route);
    await route.completed;
    _subpages.remove(route);
  }

  void _dismissSubpages({required bool refresh, bool keepDetail = false}) {
    if (_subpages.isEmpty) return;
    final preserved = keepDetail ? _detailRoute : null;
    final closing = _subpages
        .toList()
        .reversed
        .where((route) => route != preserved)
        .toList();
    _subpages.removeWhere((route) => route != preserved);
    _detailRoute = preserved;
    _formRoute = null;
    if (refresh) _subpageRevision.value++;
    void removePages() {
      for (final route in closing) {
        final navigator = route.navigator;
        if (navigator != null && navigator.mounted && route.isActive) {
          navigator.removeRoute(route);
        }
      }
    }

    final binding = WidgetsBinding.instance;
    if (refresh && binding.schedulerPhase == SchedulerPhase.idle) {
      removePages();
    } else {
      binding.addPostFrameCallback((_) => removePages());
      binding.ensureVisualUpdate();
    }
  }

  Future<void> _edit(BuildContext source) async {
    if (_session == null || _formRoute != null) return;
    _revealed = false;
    _subpageRevision.value++;
    final route = _subpage(
      (context) => _CredentialForm(
        initial: _selected?.credential,
        save: _saveCredential,
      ),
      source: source,
    );
    _formRoute = route;
    await _pushSubpage(route);
    if (_formRoute == route) _formRoute = null;
  }

  Future<void> _openDetails(BuildContext source, VaultRecord record) async {
    if (_session == null || _detailRoute != null || _formRoute != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _revealed = false;
    _selected = record;
    final route = _subpage(_buildDetails, source: source, detail: true);
    _detailRoute = route;
    await _pushSubpage(route);
    if (_detailRoute == route) {
      _detailRoute = null;
      _selected = null;
      _revealed = false;
      if (_returnTo case final location?) {
        _returnTo = (id: null, query: location.query, offset: location.offset);
      }
    }
  }

  Widget _buildLocked(BuildContext context, {bool inDetail = false}) {
    final theme = Theme.of(context);
    return PageWidth(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          if (inDetail)
            Align(
              alignment: Alignment.centerLeft,
              child: BackButton(onPressed: () => Navigator.maybePop(context)),
            )
          else
            const PageHeader(title: '保险箱', caption: '私人凭据'),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 430),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 13,
                children: [
                  Container(
                    width: 106,
                    height: 106,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: const Icon(Icons.lock_outline, size: 48),
                  ),
                  Text(
                    '保险箱已锁定',
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    '使用设备身份验证，\n安全访问你的账号凭据。',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  if (_message case final message?)
                    Semantics(
                      liveRegion: true,
                      child: Text(message, textAlign: TextAlign.center),
                    ),
                  SizedBox(
                    width: 220,
                    child: RememberPress.button(
                      FilledButton.icon(
                        onPressed: _waiting ? null : _unlock,
                        icon: const Icon(Icons.face_unlock_outlined),
                        label: Text(_waiting ? '正在验证' : '验证身份'),
                      ),
                    ),
                  ),
                  Text(
                    '离开保险箱时自动上锁',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_session == null || _waiting) return _buildLocked(context);
    final theme = Theme.of(context);

    final query = _search.text.trim().toLowerCase();
    final matches = _credentials
        .where(
          (record) =>
              record.credential.service.toLowerCase().contains(query) ||
              record.credential.account.toLowerCase().contains(query),
        )
        .toList();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: const Cubic(.2, .78, .25, 1),
      builder: (context, value, child) => Opacity(
        opacity: .45 + value * .55,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 7),
          child: child,
        ),
      ),
      child: PageWidth(
        child: CompactPage(
          title: '保险箱',
          addLabel: '新建凭据',
          onOpenAdd: _edit,
          child: ListView(
            controller: _listScroll,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              PageHeader(
                title: '保险箱',
                caption: '已解锁 · ${_credentials.length} 条凭据',
                actions: [
                  CircleAction(
                    label: '立即上锁',
                    icon: Icons.lock_outline,
                    onPressed: () => setState(_lock),
                  ),
                  CircleAction(
                    label: '添加凭据',
                    icon: Icons.add,
                    primary: true,
                    onOpen: _edit,
                  ),
                ],
              ),
              SearchField(
                hint: '搜索凭据',
                controller: _search,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(_credentials.isEmpty ? '还没有账号凭据' : '没有符合条件的凭据'),
                  ),
                )
              else
                SurfaceGroup(
                  children: [
                    for (final (index, record) in matches.indexed) ...[
                      if (index > 0) const Divider(indent: 66, endIndent: 16),
                      Builder(
                        builder: (source) => ListTile(
                          leading: _avatar(record.credential, size: 42),
                          title: Text(record.credential.service),
                          subtitle: Text(record.credential.account),
                          trailing: const Icon(Icons.chevron_right, size: 18),
                          onTap: () => _openDetails(source, record),
                        ),
                      ),
                    ],
                  ],
                ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '离开保险箱或应用切入后台时自动上锁。',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetails(BuildContext context) {
    final theme = Theme.of(context);
    final record = _selected!;
    final credential = record.credential;
    return PopScope(
      canPop: !_deleting,
      child: PageWidth(
        child: Column(
          children: [
            AppBar(
              primary: false,
              title: const Text('凭据详情'),
              leading: IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: const BackButtonIcon(),
                onPressed: _deleting ? null : () => Navigator.pop(context),
              ),
              actions: [
                if (record.id != null)
                  Builder(
                    builder: (source) => TextButton(
                      onPressed: _deleting ? null : () => _edit(source),
                      child: const Text('编辑'),
                    ),
                  ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(child: _avatar(credential, size: 75, radius: 23)),
                  const SizedBox(height: 14),
                  Text(
                    credential.service,
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontSize: 30,
                      letterSpacing: -.8,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  SurfaceGroup(
                    children: [
                      ListTile(
                        title: const Text('账号'),
                        titleTextStyle: theme.textTheme.bodySmall,
                        subtitleTextStyle: theme.textTheme.bodyMedium,
                        subtitle: Text(credential.account),
                        trailing: Platform.isAndroid
                            ? IconButton(
                                tooltip: '复制账号',
                                icon: const Icon(Icons.copy_outlined),
                                onPressed: _deleting
                                    ? null
                                    : () => _copy(credential.account),
                              )
                            : null,
                      ),
                      const Divider(indent: 16, endIndent: 16),
                      ListTile(
                        title: const Text('密码'),
                        titleTextStyle: theme.textTheme.bodySmall,
                        subtitleTextStyle: theme.textTheme.bodyMedium,
                        subtitle: _revealed
                            ? TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: 1),
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 160),
                                builder: (context, opacity, child) =>
                                    Opacity(opacity: opacity, child: child),
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Text(credential.password, maxLines: 1),
                                ),
                              )
                            : const Text('••••••••••••', maxLines: 1),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PasswordVisibilityButton(
                              visible: _revealed,
                              onPressed: _deleting
                                  ? null
                                  : () {
                                      _revealed = !_revealed;
                                      _subpageRevision.value++;
                                    },
                            ),
                            if (Platform.isAndroid)
                              IconButton(
                                tooltip: '复制密码',
                                onPressed: _deleting
                                    ? null
                                    : () => _copy(credential.password),
                                icon: const Icon(Icons.copy_outlined),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '凭据受设备身份验证保护。',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (record.id != null)
                    SurfaceGroup(
                      children: [
                        ListTile(
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.delete_outline, size: 20),
                          ),
                          title: Text(
                            '删除凭据',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          onTap: _deleting ? null : () => _delete(record),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatar(
    Credential credential, {
    required double size,
    double? radius,
  }) {
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(radius ?? size * .28),
      ),
      child: Text(
        _initial(credential),
        style: theme.textTheme.titleLarge?.copyWith(fontSize: size * .41),
      ),
    );
  }
}

class _CredentialForm extends StatefulWidget {
  const _CredentialForm({required this.save, this.initial});

  final Future<void> Function(Credential) save;
  final Credential? initial;

  @override
  State<_CredentialForm> createState() => _CredentialFormState();
}

class _CredentialFormState extends State<_CredentialForm> {
  final _form = GlobalKey<FormState>();
  late final _service = TextEditingController(text: widget.initial?.service);
  late final _account = TextEditingController(text: widget.initial?.account);
  late final _password = RememberPasswordController(
    text: widget.initial?.password,
  );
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
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: PageWidth(
      child: Form(
        key: _form,
        child: Column(
          children: [
            AppBar(
              primary: false,
              automaticallyImplyLeading: false,
              leadingWidth: 70,
              leading: RememberPress.button(
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
              ),
              title: Text(widget.initial == null ? '添加凭据' : '编辑凭据'),
              actions: [
                RememberPress.button(
                  TextButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('保存凭据'),
                  ),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  SurfaceGroup(
                    children: [
                      _field('服务', _service, trim: true),
                      const Divider(indent: 16, endIndent: 16),
                      _field('账号', _account, trim: true),
                      const Divider(indent: 16, endIndent: 16),
                      RememberPasswordField(
                        label: '密码',
                        controller: _password,
                        enabled: !_saving,
                        validator: (value) =>
                            (value ?? '').isEmpty ? '请输入密码' : null,
                        useRegularKeyboard: Platform.isAndroid,
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '凭据由设备身份验证保护。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (_failed)
                    Semantics(
                      liveRegion: true,
                      child: const Text('保存凭据失败，请重试'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    bool trim = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: TextFormField(
      controller: controller,
      enabled: !_saving,
      decoration: InputDecoration(labelText: label),
      textInputAction: TextInputAction.next,
      validator: (value) {
        final text = value ?? '';
        return (trim ? text.trim() : text).isEmpty ? '请输入$label' : null;
      },
    ),
  );
}
