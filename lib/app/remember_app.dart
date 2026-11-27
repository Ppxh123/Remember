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

class MainApp extends StatelessWidget {
  const MainApp({
    super.key,
    required this.dateEntries,
    required this.items,
    required this.timeZones,
    this.reminders,
    this.vault,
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
  final BackupExporter? backupExporter;
  final BackupImporter? backupImporter;
  final PickItemPhotos pickPhotos;
  final AppTimeZoneStore timeZones;
  final DeviceDayAt deviceDayAt;
  final Stream<void> deviceTimeChanges;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(seedColor: const Color(0xFFE87632))
        .copyWith(
          primary: const Color(0xFF9A3D17),
          primaryContainer: const Color(0xFFFFE1C8),
          onPrimaryContainer: const Color(0xFF47200E),
          surface: const Color(0xFFFFF8F0),
        );

    return MaterialApp(
      title: '莫忘',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: colors,
        scaffoldBackgroundColor: colors.surface,
        appBarTheme: AppBarTheme(
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: const TextStyle(
            color: Color(0xFF35241C),
            fontSize: 25,
            fontWeight: FontWeight.w700,
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFFFFF1E5),
          indicatorColor: colors.primaryContainer,
        ),
      ),
      home: HomePage(
        entries: dateEntries,
        items: items,
        reminders: reminders,
        vault: vault,
        backupExporter: backupExporter,
        backupImporter: backupImporter,
        pickPhotos: pickPhotos,
        calendarStore: timeZones,
        now: now,
        deviceDayAt: deviceDayAt,
        deviceTimeChanges: deviceTimeChanges,
      ),
    );
  }
}
