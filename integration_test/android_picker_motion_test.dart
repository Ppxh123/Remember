import 'dart:io';

import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/dates/date_picker_sheet.dart';
import 'package:remember/reminders/reminder_dialog.dart';
import 'package:remember/reminders/reminders.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const subset = String.fromEnvironment('REMEMBER_PICKER_MOTION');

  Future<void> beginCapture() async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
  }

  Future<void> shot(String name) async {
    if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
  }

  if (subset == 'reduced') {
    testWidgets('减少动态时月历直接换页且提醒滚轮仍可用', (tester) async {
      final now = DateTime.utc(2024, 2, 29);
      await _open(tester, (context) async {
        await pickGregorianDate(context, initialDate: now, today: now);
      });
      final header = find.byKey(const ValueKey('remember-calendar-month'));
      final context = tester.element(header);
      expect(MediaQuery.disableAnimationsOf(context), isTrue);
      final locale = MaterialLocalizations.of(context);
      await tester.tap(find.byTooltip(locale.nextMonthTooltip));
      await tester.pump();
      final march = find.byKey(ValueKey(DateTime(2024, 3)));
      expect(march, findsOneWidget);
      expect(find.byKey(ValueKey(DateTime(2024, 2))), findsNothing);
      expect(
        find.ancestor(of: march, matching: find.byType(SlideTransition)),
        findsNothing,
      );
      await _tap(tester, _inSheet('取消'));

      ReminderEdit? saved;
      await _open(tester, (context) async {
        saved = await chooseReminder(context, const ReminderOptions());
      });
      await _tap(tester, find.widgetWithText(ListTile, '提醒时间'));
      final wheel = find
          .descendant(
            of: find.byType(CupertinoDatePicker),
            matching: find.byType(CupertinoPicker),
          )
          .last;
      final controller = tester
          .widget<CupertinoPicker>(wheel)
          .scrollController!;
      await tester.drag(wheel, const Offset(0, -90));
      await tester.pumpAndSettle();
      final minute = controller.selectedItem % 60;
      expect(minute, isNot(0));
      await _tap(tester, _inSheet('完成'));
      await _tap(tester, _inSheet('完成'));
      expect(saved?.options?.minute, minute);
      debugPrint(
        'QA_PICKER_REDUCED Android flag=true; calendar immediate, reminder wheel minute=$minute',
      );
    });
    return;
  }

  if (subset != 'calendar') {
    testWidgets('M12 提醒时间滚轮吸附、保持弹层、取消及回写', (tester) async {
      await beginCapture();
      const initial = ReminderOptions(leadDays: 3);
      ReminderEdit? submitted;
      await _open(tester, (context) async {
        submitted = await chooseReminder(context, initial);
      });
      final time = find.widgetWithText(ListTile, '提醒时间');
      String displayed() =>
          (tester.widget<ListTile>(time).trailing! as Text).data!;
      final originalText = displayed();
      await _tap(tester, time);
      final picker = find.byType(CupertinoDatePicker);
      final wheels = find.descendant(
        of: picker,
        matching: find.byType(CupertinoPicker),
      );
      expect(wheels, findsNWidgets(2));
      final hourWheel = wheels.at(0);
      final minuteWheel = wheels.at(1);
      FixedExtentScrollController controller(Finder wheel) =>
          tester.widget<CupertinoPicker>(wheel).scrollController!;
      double extent(Finder wheel) =>
          tester.widget<CupertinoPicker>(wheel).itemExtent;
      expect(extent(hourWheel), 44);
      expect(controller(hourWheel).selectedItem % 24, 9);
      expect(controller(minuteWheel).selectedItem % 60, 0);
      await shot('M12-reminder-time-initial');

      final originalY = tester.getTopLeft(_sheet()).dy;
      final start = controller(hourWheel).offset;
      final gesture = await tester.startGesture(tester.getCenter(hourWheel));
      await gesture.moveBy(const Offset(0, -24));
      await tester.pump(const Duration(milliseconds: 70));
      await gesture.moveBy(const Offset(0, -34));
      await tester.pump(const Duration(milliseconds: 70));
      final moving = controller(hourWheel).offset;
      expect(moving, greaterThan(start));
      expect(tester.getTopLeft(_sheet()).dy, closeTo(originalY, .5));
      await shot('M12-reminder-time-drag');
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller(hourWheel).selectedItem % 24, isNot(9));
      await tester.fling(minuteWheel, const Offset(0, -225), 1250);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(_sheet()).dy, closeTo(originalY, .5));
      final hour = controller(hourWheel).selectedItem;
      final minute = controller(minuteWheel).selectedItem;
      expect(minute % 60, isNot(0));
      expect(
        controller(hourWheel).offset,
        closeTo(hour * extent(hourWheel), .5),
      );
      expect(
        controller(minuteWheel).offset,
        closeTo(minute * extent(minuteWheel), .5),
      );
      await shot('M12-reminder-time-snapped');

      await _tap(tester, _inSheet('取消'));
      expect(displayed(), originalText);
      expect(submitted, isNull);
      await _tap(tester, time);
      expect(controller(hourWheel).selectedItem % 24, 9);
      await tester.drag(minuteWheel, const Offset(0, -95));
      await tester.pumpAndSettle();
      final savedHour = controller(hourWheel).selectedItem % 24;
      final savedMinute = controller(minuteWheel).selectedItem % 60;
      expect(savedMinute, isNot(0));
      await _tap(tester, _inSheet('完成'));
      final formatted = TimeOfDay(
        hour: savedHour,
        minute: savedMinute,
      ).format(tester.element(time));
      expect(displayed(), formatted);
      expect(submitted, isNull);
      await _tap(tester, _inSheet('完成'));
      expect(submitted?.options?.leadDays, 3);
      expect(submitted?.options?.hour, savedHour);
      expect(submitted?.options?.minute, savedMinute);
      debugPrint(
        'QA_M12 hour offset $start → $moving; snapped ${hour % 24}:${minute % 60}, panel dy=$originalY; cancel retained 09:00, committed $formatted',
      );
    });
  }

  if (subset != 'time') {
    testWidgets('M11 公历七列、跨月中间位移和起拖取消', (tester) async {
      await beginCapture();
      final speed = timeDilation;
      timeDilation = 4;
      try {
        final leapDay = DateTime.utc(2024, 2, 29);
        DateTime? selected;
        await _open(tester, (context) async {
          selected = await pickGregorianDate(
            context,
            initialDate: leapDay,
            today: leapDay,
          );
        });
        final header = find.byKey(const ValueKey('remember-calendar-month'));
        final locale = MaterialLocalizations.of(tester.element(header));
        final feb = DateTime(2024, 2);
        final march = DateTime(2024, 3);
        Finder grid(DateTime month) => find.byKey(ValueKey(month));
        String? monthText() => tester.widget<Text>(header).data;
        expect(monthText(), locale.formatMonthYear(feb));
        final rows = tester.widget<Column>(grid(feb)).children.cast<Row>();
        expect(rows, hasLength(6));
        expect(rows.every((row) => row.children.length == 7), isTrue);
        final firstColumn =
            (feb.weekday % 7 - locale.firstDayOfWeekIndex + 7) % 7;
        final firstDay =
            (rows.first.children[firstColumn] as Expanded).child as Semantics;
        expect(firstDay.properties.label, locale.formatFullDate(feb));
        expect(
          find.descendant(of: grid(feb), matching: find.text('29')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: grid(feb), matching: find.text('30')),
          findsNothing,
        );
        await shot('M11-calendar-leap-february');

        final gesture = await tester.startGesture(tester.getCenter(grid(feb)));
        await gesture.moveBy(const Offset(-100, 0));
        await tester.pump(const Duration(milliseconds: 90));
        expect(monthText(), locale.formatMonthYear(feb));
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(monthText(), locale.formatMonthYear(feb));
        expect(grid(march), findsNothing);
        await shot('M11-calendar-after-gesture-cancel');

        await tester.tap(find.byTooltip(locale.nextMonthTooltip));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 70));
        final transition = find
            .ancestor(of: grid(march), matching: find.byType(SlideTransition))
            .first;
        final slide = tester
            .widget<SlideTransition>(transition)
            .position
            .value
            .dx;
        expect(slide, allOf(greaterThan(0), lessThan(.11)));
        await shot('M11-calendar-march-mid');
        await tester.pumpAndSettle();
        expect(grid(feb), findsNothing);
        expect(
          find.descendant(of: grid(march), matching: find.text('31')),
          findsOneWidget,
        );
        await _tap(tester, find.byTooltip(locale.previousMonthTooltip));
        expect(monthText(), locale.formatMonthYear(feb));
        await _tap(tester, _inSheet('完成'));
        expect(selected, leapDay);
        debugPrint(
          'QA_M11 weeks=6 columns=7 first day column=$firstColumn; leap February 29 only; cancelled drag stayed February; March intermediate dx=$slide; reverse preserved 2024-02-29',
        );
      } finally {
        timeDilation = speed;
      }
    });
  }
}

Finder _sheet() => find.byType(BottomSheet).last;
Finder _inSheet(String text) =>
    find.descendant(of: _sheet(), matching: find.text(text));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  Future<void> Function(BuildContext) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => open(context),
            child: const Text('打开'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.text('打开'));
}
