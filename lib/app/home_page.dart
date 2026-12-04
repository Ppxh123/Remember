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
import 'time_zone_dialog.dart';
import 'remember_ui.dart';
import 'remember_motion.dart';
import 'settings_page.dart';
import 'ui_preferences.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.entries,
    required this.items,
    required this.reminders,
    required this.vault,
    required this.autoUnlockVault,
    required this.backupExporter,
    this.backupImporter,
    required this.pickPhotos,
    required this.calendarStore,
    required this.now,
    required this.preferences,
    required this.onPreferencesChanged,
    required this.deviceDayAt,
    required this.deviceTimeChanges,
  });

  final UiPreferences preferences;
  final Future<void> Function(UiPreferences) onPreferencesChanged;
  final DateEntries entries;
  final ItemEntries items;
  final Reminders? reminders;
  final CredentialVault? vault;
  final bool autoUnlockVault;
  final BackupExporter? backupExporter;
  final BackupImporter? backupImporter;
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
        showRememberToast(context, '保存时区失败，请重试');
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
        setState(() => _dataRevision++);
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
          showRememberToast(context, message);
        }
      }
    } finally {
      if (mounted) setState(() => _openingBackup = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _calendar,
    builder: (context, _) => _buildHome(),
  );

  Future<void> _changePreferences(UiPreferences selected) async {
    try {
      await widget.onPreferencesChanged(selected);
    } catch (_) {
      if (mounted) showRememberToast(context, '保存应用偏好失败，请重试');
    }
  }

  Widget _buildHome() {
    final current = _calendar.current;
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
          warningDays: widget.preferences.expiryWarningDays,
          grid: widget.preferences.itemGrid,
          onGridChanged: (grid) =>
              _changePreferences(widget.preferences.copyWith(itemGrid: grid)),
        )
      else
        const SizedBox.shrink(),
      if (_index == 2)
        VaultPage(vault: widget.vault, autoUnlock: widget.autoUnlockVault)
      else
        const SizedBox.shrink(),
      SettingsPage(
        preferences: widget.preferences,
        onPreferencesChanged: _changePreferences,
        timeZone: _calendar.timeZone,
        onTimeZone: _calendar.timeZone == null || _choosingTimeZone
            ? null
            : _openSettings,
        onBackup: switch (widget.backupExporter) {
          final exporter? when !_openingBackup => () => _openBackup(exporter),
          _ => null,
        },
      ),
    ];

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 270);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _index,
            children: [
              for (final (index, page) in pages.indexed)
                TweenAnimationBuilder<double>(
                  duration: duration,
                  curve: rememberMotionCurve,
                  tween: Tween(end: _index == index ? 1 : 0),
                  child: page,
                  builder: (context, value, child) => Opacity(
                    opacity: reduceMotion ? 1 : .45 + value * .55,
                    child: Transform.translate(
                      offset: Offset(0, reduceMotion ? 0 : (1 - value) * 7),
                      child: child,
                    ),
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: _routeNavigation(reduceMotion),
      ),
    );
  }

  Widget _routeNavigation(bool reduceMotion) {
    final transition =
        ModalRoute.of(context)?.secondaryAnimation ?? kAlwaysDismissedAnimation;
    return AnimatedBuilder(
      animation: transition,
      child: RememberNavigation(
        index: _index,
        onSelected: (index) {
          if (_index == index) return;
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _index = index);
        },
      ),
      builder: (context, child) {
        final value = transition.value.clamp(0.0, 1.0);
        final hidden =
            value > 0 || transition.status != AnimationStatus.dismissed;
        final position = rememberNavigationCurve.transform(value);
        final fade = const Interval(
          0,
          2 / 3,
          curve: Curves.easeOut,
        ).transform(value);
        // Keep the home viewport stable while an opaque page covers it.
        return IgnorePointer(
          ignoring: hidden,
          child: ExcludeSemantics(
            excluding: hidden,
            child: Opacity(
              key: const ValueKey('remember-navigation-visibility'),
              opacity: reduceMotion ? (hidden ? 0 : 1) : 1 - fade,
              child: Transform.translate(
                offset: Offset(0, reduceMotion ? 0 : 95 * position),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
