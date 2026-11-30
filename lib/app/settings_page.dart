import 'package:flutter/material.dart';

import '../calendar/app_time_zone.dart';
import 'remember_theme.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    required this.mode,
    required this.warningDays,
    required this.zone,
    required this.onAppearance,
    required this.onWarning,
    required this.onZone,
    required this.onBackup,
    super.key,
  });

  final ThemeMode mode;
  final int warningDays;
  final AppTimeZone? zone;
  final VoidCallback onAppearance;
  final VoidCallback onWarning;
  final VoidCallback? onZone;
  final VoidCallback? onBackup;

  static String appearanceLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => '跟随系统',
    ThemeMode.light => '浅色',
    ThemeMode.dark => '深色',
  };

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: ListView(
        padding: pagePadding,
        children: [
          const PageHeading('设置', caption: Text('偏好与数据')),
          _group(context, '外观', [
            _row(
              '应用外观',
              Icons.light_mode_outlined,
              onAppearance,
              appearanceLabel(mode),
            ),
          ]),
          _group(context, '日期与物品', [
            _row('应用时区', Icons.language, onZone, zone?.label),
            _row('到期预警', Icons.schedule, onWarning, '$warningDays 天'),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Text(
              '预警仅影响物品状态标签，不改变单独设置的提醒时间。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          _group(context, '数据与安全', [
            _row('备份与恢复', Icons.settings_backup_restore, onBackup),
            _row(
              '设备身份保护',
              Icons.shield_outlined,
              () => _info(
                context,
                '设备身份保护',
                '保险箱使用系统生物识别或锁屏凭据验证身份。离开保险箱或切入后台时自动上锁。',
              ),
            ),
          ]),
          _group(context, '关于', [
            _row(
              '关于莫忘',
              Icons.info_outline,
              () =>
                  _info(context, '关于莫忘', '莫忘 · Remember\n离线记录重要日期、物品信息和账号凭据。'),
              '1.0',
            ),
            _row('启动画面预览', Icons.image_outlined, () {
              Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (context) => Scaffold(
                    appBar: AppBar(title: const Text('启动画面预览')),
                    body: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
                            width: 88,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '莫忘',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const Text('Remember'),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ]),
        ],
      ),
    ),
  );

  Widget _group(BuildContext context, String label, List<Widget> rows) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, row) in rows.indexed) ...[
                  if (index > 0) const Divider(height: 1, indent: 52),
                  row,
                ],
              ],
            ),
          ),
        ],
      );

  Widget _row(
    String label,
    IconData icon,
    VoidCallback? action, [
    String? value,
  ]) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 320 ||
          MediaQuery.textScalerOf(context).scale(15) > 19;
      final style = Theme.of(context).textTheme.bodySmall;
      return ListTile(
        leading: IconTile(icon, size: 34),
        title: Text(label),
        subtitle: value == null || !compact ? null : Text(value, style: style),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (value != null && !compact)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * .36,
                ),
                child: Text(value, textAlign: TextAlign.end, style: style),
              ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: action,
      );
    },
  );

  void _info(BuildContext context, String title, String content) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: ListView(
              padding: pagePadding,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Text(content),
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
