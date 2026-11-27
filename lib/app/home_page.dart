import 'dart:async';

import 'package:flutter/material.dart';

import '../backup/backup_exporter.dart';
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
import 'time_zone_dialog.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.entries,
    required this.items,
    required this.reminders,
    required this.vault,
    required this.backupExporter,
    required this.pickPhotos,
    required this.calendarStore,
    required this.now,
    required this.deviceDayAt,
    required this.deviceTimeChanges,
  });

  final DateEntries entries;
  final ItemEntries items;
  final Reminders? reminders;
  final CredentialVault? vault;
  final BackupExporter? backupExporter;
  final PickItemPhotos pickPhotos;
  final AppTimeZoneStore calendarStore;
  final DeviceDayAt deviceDayAt;
  final Stream<void> deviceTimeChanges;
  final DateTime Function() now;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;
  bool _choosingTimeZone = false;
  bool _openingBackup = false;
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
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (context) => BackupPage(exporter: exporter)),
      );
    } finally {
      if (mounted) setState(() => _openingBackup = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _calendar,
    builder: (context, _) => _buildHome(),
  );

  Widget _buildHome() {
    final current = _calendar.current;
    final pages = [
      if (current != null)
        DatePage(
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
          entries: widget.items,
          reminders: widget.reminders,
          today: current.today,
          pickPhotos: widget.pickPhotos,
        )
      else
        const SizedBox.shrink(),
      if (_index == 2 && !_choosingTimeZone && !_openingBackup)
        VaultPage(vault: widget.vault)
      else
        const SizedBox.shrink(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('莫忘'),
        actions: [
          if (widget.backupExporter case final exporter?)
            IconButton(
              tooltip: '导出加密备份',
              onPressed: _openingBackup ? null : () => _openBackup(exporter),
              icon: const Icon(Icons.save_alt_rounded),
            ),
          IconButton(
            tooltip: '设置',
            onPressed: _calendar.timeZone == null || _choosingTimeZone
                ? null
                : _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(index: _index, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            selectedIcon: Icon(Icons.calendar_today),
            label: '日期',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: '物品',
          ),
          NavigationDestination(
            icon: Icon(Icons.lock_outline_rounded),
            selectedIcon: Icon(Icons.lock_rounded),
            label: '凭据保险箱',
          ),
        ],
      ),
    );
  }
}
