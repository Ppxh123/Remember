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
import 'settings_page.dart' show RememberLaunchMark;
import 'ui_preferences.dart';

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    required this.dateEntries,
    required this.items,
    required this.timeZones,
    this.initialPreferences = const UiPreferences(),
    this.loadPreferences,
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
  final Future<UiPreferences> Function()? loadPreferences;
  final Future<void> Function(UiPreferences)? savePreferences;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  late UiPreferences _preferences = widget.initialPreferences;

  late UiPreferences _persisted = widget.initialPreferences;
  late bool _preferencesReady = widget.loadPreferences == null;
  late bool _launchAnimationDone = widget.loadPreferences == null;
  Future<void> _preferenceWrites = Future.value();
  int _preferenceRevision = 0;
  final _lightTheme = rememberTheme(Brightness.light);
  final _darkTheme = rememberTheme(Brightness.dark);

  @override
  void initState() {
    super.initState();
    final load = widget.loadPreferences;
    if (load != null) _loadPreferences(load);
  }

  Future<void> _loadPreferences(Future<UiPreferences> Function() load) async {
    final preferences = await load();
    if (!mounted) return;
    setState(() {
      _preferences = _persisted = preferences;
      _preferencesReady = true;
    });
  }

  Future<void> _choosePreferences(UiPreferences selected) async {
    final revision = ++_preferenceRevision;
    setState(() => _preferences = selected);
    final previousWrite = _preferenceWrites;
    final write = previousWrite.then((_) async {
      await widget.savePreferences?.call(selected);
      _persisted = selected;
    });
    _preferenceWrites = write.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    try {
      await write;
    } catch (_) {
      if (mounted && revision == _preferenceRevision) {
        setState(() => _preferences = _persisted);
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '莫忘',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: _preferences.appearance,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => Actions(
        actions: {
          EditableTextTapOutsideIntent:
              CallbackAction<EditableTextTapOutsideIntent>(
                onInvoke: (intent) => intent.focusNode.unfocus(),
              ),
        },
        child: child!,
      ),
      home: !_preferencesReady || !_launchAnimationDone
          ? Scaffold(
              body: RememberLaunchMark(
                onEnd: () {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_launchAnimationDone) {
                      setState(() => _launchAnimationDone = true);
                    }
                  });
                },
              ),
            )
          : HomePage(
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
