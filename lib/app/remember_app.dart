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
import 'local_preferences.dart';
import 'remember_theme.dart';

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    required this.dateEntries,
    required this.items,
    required this.timeZones,
    this.reminders,
    this.vault,
    this.backupExporter,
    this.backupImporter,
    this.preferences,
    this.pickPhotos = pickItemPhotos,
    this.now = DateTime.now,
    this.deviceDayAt = device_clock.deviceDayAt,
    this.deviceTimeChanges = const Stream<void>.empty(),
  });

  final DateEntries dateEntries;
  final ItemEntries items;
  final Reminders? reminders;
  final CredentialVault? vault;
  final BackupExporter? backupExporter;
  final BackupImporter? backupImporter;
  final PickItemPhotos pickPhotos;
  final AppTimeZoneStore timeZones;
  final DeviceDayAt deviceDayAt;
  final Stream<void> deviceTimeChanges;
  final DateTime Function() now;
  final LocalPreferences? preferences;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  ThemeMode _mode = ThemeMode.system;
  int _warningDays = defaultExpiryWarning;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final mode = await widget.preferences?.readPreference(
        appearancePreference,
      );
      final warning = await widget.preferences?.readPreference(
        expiryWarningPreference,
      );
      if (!mounted) return;
      _mode =
          ThemeMode.values.where((value) => value.name == mode).firstOrNull ??
          ThemeMode.system;
      _warningDays =
          int.tryParse(warning ?? '')?.clamp(1, 365) ?? defaultExpiryWarning;
    } catch (_) {
      // Usable defaults allow access to records when preferences cannot load.
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _changeMode(ThemeMode mode) async {
    await widget.preferences?.writePreference(appearancePreference, mode.name);
    if (mounted) setState(() => _mode = mode);
  }

  Future<void> _changeWarning(int days) async {
    await widget.preferences?.writePreference(expiryWarningPreference, '$days');
    if (mounted) setState(() => _warningDays = days);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '莫忘',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: rememberTheme(Brightness.light),
    darkTheme: rememberTheme(Brightness.dark),
    themeMode: _mode,
    home: HomePage(
      entries: widget.dateEntries,
      items: widget.items,
      reminders: widget.reminders,
      vault: widget.vault,
      backupExporter: widget.backupExporter,
      backupImporter: widget.backupImporter,
      pickPhotos: widget.pickPhotos,
      calendarStore: widget.timeZones,
      now: widget.now,
      deviceDayAt: widget.deviceDayAt,
      deviceTimeChanges: widget.deviceTimeChanges,
      mode: _mode,
      warningDays: _warningDays,
      changeMode: _ready ? _changeMode : null,
      changeWarning: _ready ? _changeWarning : null,
    ),
  );
}
