import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/app_time_zone.dart';
import 'remember_ui.dart';
import 'ui_preferences.dart';

const _brandingChannel = MethodChannel('io.github.ppxh123.remember/app_info');
const _brandIcon = 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.preferences,
    required this.onPreferencesChanged,
    required this.timeZone,
    required this.onTimeZone,
    this.onBackup,
  });

  final UiPreferences preferences;
  final ValueChanged<UiPreferences> onPreferencesChanged;
  final AppTimeZone? timeZone;
  final VoidCallback? onTimeZone;
  final ValueChanged<BuildContext>? onBackup;

  static const _appearanceLabels = {
    ThemeMode.system: '跟随系统',
    ThemeMode.light: '浅色',
    ThemeMode.dark: '深色',
  };

  Future<void> _chooseAppearance(BuildContext context) async {
    final selected = await showChoices(
      context,
      title: '应用外观',
      options: _appearanceLabels,
      selected: preferences.appearance,
      waitForClosing: true,
    );
    if (selected != null && context.mounted) {
      onPreferencesChanged(preferences.copyWith(appearance: selected));
    }
  }

  Future<void> _chooseWarning(BuildContext context) async {
    final selected = await showRememberSheet<int>(
      context,
      wrapContent: false,
      builder: (_) =>
          _ExpiryWarningSheet(initial: preferences.expiryWarningDays),
    );
    if (selected != null && context.mounted) {
      onPreferencesChanged(preferences.copyWith(expiryWarningDays: selected));
    }
  }

  @override
  Widget build(BuildContext context) => PageWidth(
    child: CompactPage(
      title: '设置',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const PageHeader(title: '设置', caption: '偏好与数据'),
          const _SectionLabel('外观'),
          SurfaceGroup(
            children: [
              _SettingsRow(
                icon: Icons.contrast_outlined,
                title: '应用外观',
                value: Text(_appearanceLabels[preferences.appearance]!),
                onTap: _chooseAppearance,
              ),
            ],
          ),
          const _SectionLabel('日期与物品'),
          SurfaceGroup(
            children: [
              _SettingsRow(
                icon: Icons.public,
                title: '应用时区',
                value: timeZone == null ? null : Text(timeZone!.label),
                onTap: onTimeZone == null ? null : (_) => onTimeZone!(),
              ),
              const Divider(indent: 60, endIndent: 16),
              _SettingsRow(
                icon: Icons.notifications_none,
                title: '到期预警',
                value: Text('${preferences.expiryWarningDays} 天'),
                onTap: _chooseWarning,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              '预警仅影响物品状态标签，不改变单独设置的提醒时间。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const _SectionLabel('数据与安全'),
          SurfaceGroup(
            children: [
              if (onBackup != null) ...[
                _SettingsRow(
                  icon: Icons.save_alt,
                  title: '备份与恢复',
                  onTap: onBackup,
                ),
                const Divider(indent: 60, endIndent: 16),
              ],
              _SettingsRow(
                icon: Icons.verified_user_outlined,
                title: '设备身份保护',
                onTap: (source) => _openInformation(
                  source,
                  title: '设备身份保护',
                  icon: Icons.verified_user_outlined,
                  heading: '私人记录，设备保护',
                  description:
                      '凭据保险箱使用系统生物识别或锁屏密码验证身份。离开保险箱或将应用切入后台时，保险箱会自动上锁。若设备没有设置锁屏密码，请先在系统设置中启用。',
                ),
              ),
            ],
          ),
          const _SectionLabel('关于'),
          SurfaceGroup(
            children: [
              _SettingsRow(
                icon: Icons.info_outline,
                title: '关于莫忘',
                value: const _AppVersion(showPrefix: false),
                onTap: (source) => _openInformation(
                  source,
                  title: '关于莫忘',
                  icon: Icons.event_note_outlined,
                  brand: true,
                  heading: '莫忘',
                  description: '离线记录重要日期、物品和账号凭据。',
                ),
              ),
              const Divider(indent: 60, endIndent: 16),
              _SettingsRow(
                icon: Icons.image_outlined,
                title: '启动画面预览',
                onTap: (source) => Navigator.of(source).push<void>(
                  RememberZoomRoute(
                    source,
                    builder: (_) => const _LaunchPreview(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  void _openInformation(
    BuildContext source, {
    required String title,
    required IconData icon,
    required String heading,
    required String description,
    bool brand = false,
  }) => Navigator.of(source).push<void>(
    RememberZoomRoute(
      source,
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          top: false,
          child: PageWidth(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (brand)
                  SurfaceGroup(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 26),
                        child: Center(
                          child: Column(
                            children: [
                              Text(
                                heading,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              const Text('Remember'),
                              const _AppVersion(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                else ...[
                  const SizedBox(height: 32),
                  Center(
                    child: SurfaceGroup(
                      children: [
                        SizedBox.square(
                          dimension: 86,
                          child: Icon(icon, size: 40),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    heading,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
                const SizedBox(height: 12),
                Text(description, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _BrandIcon extends StatelessWidget {
  const _BrandIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .24),
    child: Image.asset(
      _brandIcon,
      width: size,
      height: size,
      excludeFromSemantics: true,
    ),
  );
}

class _AppVersion extends StatefulWidget {
  const _AppVersion({this.showPrefix = true});

  final bool showPrefix;

  @override
  State<_AppVersion> createState() => _AppVersionState();
}

class _AppVersionState extends State<_AppVersion> {
  late final _version = _brandingChannel
      .invokeMethod<String>('versionName')
      .onError<MissingPluginException>((_, _) => null)
      .onError<PlatformException>((_, _) => null);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _version,
    builder: (context, snapshot) => switch (snapshot.data) {
      final version? => Text(
        widget.showPrefix ? '版本 $version' : version,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      _ => const SizedBox.shrink(),
    },
  );
}

class RememberLaunchMark extends StatelessWidget {
  const RememberLaunchMark({super.key, this.onEnd});

  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TweenAnimationBuilder<double>(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      tween: Tween(begin: 0, end: 1),
      curve: const Cubic(.2, .78, .25, 1),
      onEnd: onEnd,
      builder: (context, value, child) => Opacity(
        opacity: .72 + value * .28,
        child: Transform.scale(scale: .94 + value * .06, child: child),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _BrandIcon(size: 108),
            const SizedBox(height: 20),
            Text('莫忘', style: theme.textTheme.headlineLarge),
            const SizedBox(height: 4),
            Text('Remember', style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _LaunchPreview extends StatelessWidget {
  const _LaunchPreview();

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('启动画面预览')),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: TweenAnimationBuilder<double>(
              duration: duration,
              curve: const Cubic(.2, .78, .25, 1),
              tween: Tween(begin: 0, end: 1),
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.scale(scale: .96 + value * .04, child: child),
              ),
              child: Column(
                children: [
                  const _BrandIcon(size: 108),
                  const SizedBox(height: 20),
                  Text('莫忘', style: theme.textTheme.headlineLarge),
                  const SizedBox(height: 4),
                  Text('Remember', style: theme.textTheme.bodySmall),
                  const SizedBox(height: 20),
                  RememberPress.button(
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('返回设置'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Semantics(
      header: true,
      child: Text(label, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.value,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final Widget? value;
  final ValueChanged<BuildContext>? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RememberPress(
      enabled: onTap != null,
      child: ListTile(
        minTileHeight: 57,
        leading: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 18),
        ),
        title: Text(title),
        trailing: onTap == null
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (value case final accessory?)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * .26,
                      ),
                      child: DefaultTextStyle.merge(
                        style: theme.textTheme.bodySmall,
                        textAlign: TextAlign.end,
                        child: accessory,
                      ),
                    ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
        onTap: onTap == null ? null : () => onTap!(context),
      ),
    );
  }
}

class _ExpiryWarningSheet extends StatefulWidget {
  const _ExpiryWarningSheet({required this.initial});
  final int initial;

  @override
  State<_ExpiryWarningSheet> createState() => _ExpiryWarningSheetState();
}

class _ExpiryWarningSheetState extends State<_ExpiryWarningSheet> {
  final _key = GlobalKey<FormState>();
  late final _days = TextEditingController(text: widget.initial.toString());

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  void _finish() {
    if (_key.currentState!.validate()) {
      Navigator.pop(context, int.parse(_days.text));
    }
  }

  @override
  Widget build(BuildContext context) => PageWidth(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: Form(
          key: _key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(title: '到期预警', onDone: _finish),
              const SizedBox(height: 16),
              TextFormField(
                controller: _days,
                decoration: const InputDecoration(
                  labelText: '提前天数',
                  suffixText: '天',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (value) {
                  final days = int.tryParse(value ?? '');
                  return days == null || days < 1 || days > 365
                      ? '请输入 1–365 之间的天数'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              Text(
                '预警只影响状态标签与筛选，不改变提醒时间。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
