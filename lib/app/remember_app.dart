import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../backup/backup_exporter.dart';
import '../backup/backup_importer.dart';
import '../calendar/app_time_zone.dart';
import '../calendar/device_clock.dart' as device_clock;
import '../dates/date_entries.dart';
import '../items/item_entries.dart';
import '../items/item_photo_picker.dart';
import '../reminders/reminders.dart';
import '../vault/credential_vault.dart';
import 'home_page.dart';
import 'remember_ui.dart';
import 'ui_preferences.dart';

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    required this.dateEntries,
    required this.items,
    required this.timeZones,
    this.initialPreferences = const UiPreferences(),
    this.savePreferences,
    this.reminders,
    this.vault,
    this.autoUnlockVault = false,
    this.backupExporter,
    this.backupImporter,
    this.pickPhotos = pickItemPhotos,
    this.now = DateTime.now,
    this.deviceDayAt = device_clock.deviceDayAt,
    this.deviceTimeChanges = const Stream<void>.empty(),
  });

  final DateEntries dateEntries;
  final ItemEntries items;
  final Reminders? reminders;
  final CredentialVault? vault;
  final bool autoUnlockVault;
  final BackupExporter? backupExporter;
  final BackupImporter? backupImporter;
  final PickItemPhotos pickPhotos;
  final AppTimeZoneStore timeZones;
  final DeviceDayAt deviceDayAt;
  final Stream<void> deviceTimeChanges;
  final DateTime Function() now;

  final UiPreferences initialPreferences;
  final Future<void> Function(UiPreferences)? savePreferences;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  late UiPreferences _preferences = widget.initialPreferences;
  bool _savingPreferences = false;

  Future<void> _choosePreferences(UiPreferences selected) async {
    if (_savingPreferences) return;
    _savingPreferences = true;
    try {
      await widget.savePreferences?.call(selected);
      if (mounted) setState(() => _preferences = selected);
    } finally {
      _savingPreferences = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ??
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;
    return MaterialApp(
      title: '莫忘',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: rememberTheme(Brightness.light),
      darkTheme: rememberTheme(Brightness.dark),
      themeMode: _preferences.appearance,
      themeAnimationDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 250),
      home: HomePage(
        preferences: _preferences,
        onPreferencesChanged: _choosePreferences,
        entries: widget.dateEntries,
        items: widget.items,
        reminders: widget.reminders,
        vault: widget.vault,
        autoUnlockVault: widget.autoUnlockVault,
        backupExporter: widget.backupExporter,
        backupImporter: widget.backupImporter,
        pickPhotos: widget.pickPhotos,
        calendarStore: widget.timeZones,
        now: widget.now,
        deviceDayAt: widget.deviceDayAt,
        deviceTimeChanges: widget.deviceTimeChanges,
      ),
    );
  }
}
