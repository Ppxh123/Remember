import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../backup/backup_exporter.dart';
import '../backup/backup_importer.dart';
import '../backup/backup_page.dart';
import '../calendar/app_time_zone.dart';
import '../dates/date_entries.dart';
import '../dates/date_page.dart';
import '../items/item_entries.dart';
import '../items/item_photo_picker.dart';
import '../items/items_page.dart';
import '../reminders/reminders.dart';
import '../vault/credential_vault.dart';
import '../vault/vault_page.dart';
import 'app_calendar.dart';
import 'remember_theme.dart';
import 'settings_page.dart';
import 'time_zone_dialog.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.entries,
    required this.items,
    required this.reminders,
    required this.vault,
    required this.backupExporter,
    this.backupImporter,
    required this.pickPhotos,
    required this.calendarStore,
    required this.now,
    required this.deviceDayAt,
    required this.deviceTimeChanges,
    required this.mode,
    required this.warningDays,
    this.changeMode,
    this.changeWarning,
  });

  final DateEntries entries;
  final ItemEntries items;
  final Reminders? reminders;
  final CredentialVault? vault;
  final BackupExporter? backupExporter;
  final BackupImporter? backupImporter;
  final PickItemPhotos pickPhotos;
  final AppTimeZoneStore calendarStore;
  final DeviceDayAt deviceDayAt;
  final Stream<void> deviceTimeChanges;
  final DateTime Function() now;
  final ThemeMode mode;
  final int warningDays;
  final Future<void> Function(ThemeMode)? changeMode;
  final Future<void> Function(int)? changeWarning;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;
  bool _choosingTimeZone = false;
  bool _openingBackup = false;
  int _dataRevision = 0;
  late final AppCalendar _calendar;
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<void> _clockChanges;

  @override
  void initState() {
    super.initState();
    _calendar = AppCalendar(
      store: widget.calendarStore,
      now: widget.now,
      deviceDayAt: widget.deviceDayAt,
    );
    _lifecycle = AppLifecycleListener(onResume: _calendar.refresh);
    _clockChanges = widget.deviceTimeChanges.listen((_) => _calendar.refresh());
    _calendar.addListener(_synchronizeReminders);
    unawaited(_calendar.load());
  }

  void _synchronizeReminders() {
    final zone = _calendar.current?.timeZone;
    final reminders = widget.reminders;
    if (zone == null || reminders == null) return;
    unawaited(
      reminders.synchronize().catchError((Object error) {
        debugPrint('Unable to synchronize reminders: $error');
      }),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_clockChanges.cancel());
    _calendar.dispose();
    super.dispose();
  }

  Future<void> _openSettings() async {
    final current = _calendar.timeZone;
    if (current == null || _choosingTimeZone) return;

    setState(() => _choosingTimeZone = true);
    try {
      final chosen = await showTimeZoneDialog(context, current);
      if (mounted && chosen != null && chosen != current) {
        await _calendar.choose(chosen);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('保存时区失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => _choosingTimeZone = false);
    }
  }

  Future<void> _openBackup(BackupExporter exporter) async {
    if (_openingBackup) return;
    setState(() => _openingBackup = true);
    try {
      final restored = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => BackupHomePage(
            exporter: exporter,
            importer: widget.backupImporter,
          ),
        ),
      );
      if (mounted && restored == true) {
        setState(() {
          _dataRevision++;
          _index = 0;
        });
        await _calendar.load();
        var message = '备份已恢复';
        try {
          final allowed = await widget.reminders?.restoreNotifications();
          if (allowed == false) {
            message = '备份已恢复。要接收提醒，请在系统设置中允许莫忘发送通知。';
          }
        } catch (_) {
          message = '备份已恢复。提醒安排失败，请重新打开莫忘重试。';
        }
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(message)));
        }
      }
    } finally {
      if (mounted) setState(() => _openingBackup = false);
    }
  }

  Future<void> _choosePreference<T>(
    String title,
    Iterable<T> choices,
    T selected,
    String Function(T) label,
    Future<void> Function(T)? save,
  ) async {
    if (save == null) return;
    final value = await showDialog<T>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final choice in choices)
            ListTile(
              title: Text(label(choice)),
              trailing: choice == selected ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(context).pop(choice),
            ),
        ],
      ),
    );
    if (value == null || value == selected || !mounted) return;
    try {
      await save(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('保存设置失败，请重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _calendar,
    builder: (context, _) => _buildHome(),
  );

  Widget _buildHome() {
    final current = _calendar.current;
    final exporter = widget.backupExporter;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final pages = [
      if (current != null)
        DatePage(
          key: ValueKey(('dates', _dataRevision)),
          entries: widget.entries,
          reminders: widget.reminders,
          today: current.today,
          timeZone: current.timeZone,
        )
      else if (_calendar.failed)
        Center(
          child: TextButton(
            onPressed: _calendar.load,
            child: const Text('读取应用时区失败，重试'),
          ),
        )
      else
        const Center(child: CircularProgressIndicator()),
      if (current != null)
        ItemsPage(
          key: ValueKey(('items', _dataRevision)),
          entries: widget.items,
          reminders: widget.reminders,
          today: current.today,
          pickPhotos: widget.pickPhotos,
          warningDays: widget.warningDays,
        )
      else
        const SizedBox.shrink(),
      if (_index == 2 && !_choosingTimeZone && !_openingBackup)
        VaultPage(vault: widget.vault)
      else
        const SizedBox.shrink(),
      SettingsPage(
        mode: widget.mode,
        warningDays: widget.warningDays,
        zone: _calendar.timeZone,
        onAppearance: () => _choosePreference(
          '应用外观',
          ThemeMode.values,
          widget.mode,
          SettingsPage.appearanceLabel,
          widget.changeMode,
        ),
        onWarning: () => _choosePreference(
          '到期预警',
          [1, 3, 7, 14, 30, 60, 90],
          widget.warningDays,
          (days) => '$days 天',
          widget.changeWarning,
        ),
        onZone: _calendar.timeZone == null || _choosingTimeZone
            ? null
            : _openSettings,
        onBackup: exporter == null || _openingBackup
            ? null
            : () => _openBackup(exporter),
      ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: rememberSystemOverlay(Theme.of(context).brightness),
      child: Scaffold(
        body: SafeArea(
          bottom: keyboardVisible,
          child: IndexedStack(index: _index, children: pages),
        ),
        bottomNavigationBar: keyboardVisible
            ? null
            : GlassNavigation(
                index: _index,
                onSelect: (index) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() => _index = index);
                },
              ),
      ),
    );
  }
}
