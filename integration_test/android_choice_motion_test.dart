import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const reduced = bool.fromEnvironment('REMEMBER_CHOICE_REDUCED');

  testWidgets('Android 筛选颜色与外观勾选、取消和持久化', (tester) async {
    final speed = timeDilation;
    timeDilation = reduced ? 1 : 4;
    try {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      Future<void> shot(String name) async {
        if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
      }

      final db = RememberDatabase(
        databaseName:
            'remember-qa-choices-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      const surface = ValueKey('qa-choice-surface');
      await tester.pumpWidget(
        RepaintBoundary(
          key: surface,
          child: MainApp(
            dateEntries: db,
            items: db,
            timeZones: db,
            initialPreferences: const UiPreferences(
              appearance: ThemeMode.light,
            ),
            savePreferences: (prefs) => db.writeUiPreferences(prefs.values),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final chip = find.widgetWithText(ChoiceChip, '生日');
      final label = find.descendant(of: chip, matching: find.text('生日'));
      final colors = Theme.of(tester.element(label)).colorScheme;
      expect(MediaQuery.disableAnimationsOf(tester.element(label)), reduced);
      Color foreground() =>
          DefaultTextStyle.of(tester.element(label)).style.color!;
      Future<Color> background() async {
        final point = tester.getRect(chip).centerLeft + const Offset(9, 7);
        final render = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(surface),
        );
        final image = await render.toImage();
        try {
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final pixel = (point.dy.floor() * image.width + point.dx.floor()) * 4;
          return Color.fromARGB(
            bytes.getUint8(pixel + 3),
            bytes.getUint8(pixel),
            bytes.getUint8(pixel + 1),
            bytes.getUint8(pixel + 2),
          );
        } finally {
          image.dispose();
        }
      }

      final initial = foreground();
      expect(initial, colors.onSurfaceVariant);
      final initialPaint = reduced ? null : await background();
      await tester.tap(chip);
      await tester.pump();
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
      if (reduced) {
        expect(foreground(), colors.onPrimary);
      } else {
        await tester.pump(const Duration(milliseconds: 70));
        final mid = foreground();
        final midPaint = await background();
        expect(mid, isNot(anyOf(initial, colors.onPrimary)));
        expect(midPaint, isNot(anyOf(initialPaint, colors.primary)));
        await shot('M08-filter-chip-color-process');
        await _tap(tester, find.widgetWithText(ChoiceChip, '全部'));
        expect(foreground(), initial);
        expect(await background(), initialPaint);
        debugPrint(
          'QA_M08 foreground $initial → $mid → $initial; background $initialPaint → $midPaint → $initialPaint',
        );
      }

      await _tap(tester, find.widgetWithText(NavigationDestination, '设置'));
      final appearance = find.text('应用外观');
      await _tap(tester, appearance);
      final sheet = find.byType(BottomSheet);
      Finder row(String text) => find.descendant(
        of: sheet,
        matching: find.widgetWithText(ListTile, text),
      );
      final light = row('浅色');
      final dark = row('深色');
      for (final item in [row('跟随系统'), light, dark]) {
        expect(item, findsOneWidget);
      }
      double check(Finder choice) {
        final marker = find.descendant(
          of: choice,
          matching: find.byType(Opacity),
        );
        return marker.evaluate().isEmpty
            ? 0
            : tester.widget<Opacity>(marker).opacity;
      }

      expect(check(light), 1);
      expect(check(dark), 0);
      await shot('T01-02-android-appearance-light-checked');
      final cancel = find.descendant(of: sheet, matching: find.text('取消'));
      await _tap(tester, cancel);
      expect(await db.readUiPreferences(), isEmpty);
      expect(Theme.of(tester.element(appearance)).brightness, Brightness.light);
      await _tap(tester, appearance);
      await tester.tap(dark);
      await tester.pump();
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 72));
        final outgoing = check(light);
        final incoming = check(dark);
        expect(outgoing, allOf(greaterThan(0), lessThan(1)));
        expect(incoming, allOf(greaterThan(0), lessThan(1)));
        expect(outgoing + incoming, closeTo(1, .1));
        await shot('M08-appearance-check-process');
        debugPrint('QA_M08 outgoing check=$outgoing incoming check=$incoming');
      }
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(Theme.of(tester.element(appearance)).brightness, Brightness.dark);
      expect(
        UiPreferences.fromValues(await db.readUiPreferences()).appearance,
        ThemeMode.dark,
      );
      await _tap(tester, appearance);
      expect(check(dark), 1);
      expect(check(light), 0);
      await shot('T01-02-android-appearance-dark-checked');
      await _tap(tester, cancel);
      debugPrint(
        'QA_T01 three options; cancel did not write; dark took effect and persisted; reduced=$reduced',
      );
    } finally {
      timeDilation = speed;
    }
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
