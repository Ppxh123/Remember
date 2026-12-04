import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment(
    'REMEMBER_LUNAR_PHASE',
    defaultValue: 'save',
  );
  const requestedRun = String.fromEnvironment('REMEMBER_LUNAR_RUN');
  final runId = requestedRun.isEmpty
      ? DateTime.now().microsecondsSinceEpoch.toString()
      : requestedRun;
  final db = RememberDatabase(databaseName: 'remember-lunar-$runId.db');

  testWidgets('农历生日和纪念日跨进程保留原日期并按年换算', (tester) async {
    final today = switch (phase) {
      'save' => DateTime.utc(2023, 3, 31),
      'verify' => DateTime.utc(2024, 3, 19),
      _ => throw ArgumentError.value(phase),
    };

    await tester.pumpWidget(
      MainApp(dateEntries: db, items: db, timeZones: db, now: () => today),
    );
    await tester.pumpAndSettle();

    if (phase == 'save') {
      await _beginEntry(tester, '生日');
      await tester.enterText(find.byType(TextFormField), '闰月生日');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      await _beginEntry(tester, '纪念日');
      await tester.tap(find.text('农历日期'));
      await tester.pumpAndSettle();
      final month = tester.widget<CupertinoPicker>(
        find.byKey(const ValueKey('农历月份')),
      );
      month.scrollController!.jumpToItem(3);
      await tester.pumpAndSettle();
      final day = tester.widget<CupertinoPicker>(
        find.byKey(const ValueKey('农历日')),
      );
      day.scrollController!.jumpToItem(29);
      await tester.pumpAndSettle();
      final leapToggle = tester.widget<RememberSwitchTile>(
        find.widgetWithText(RememberSwitchTile, '闰月'),
      );
      expect(leapToggle.onChanged, isNull);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '农历纪念日');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
    } else {
      expect(
        requestedRun,
        isNotEmpty,
        reason: 'Use the run ID from the save phase',
      );
    }
    for (final (title, type, lunar, occurrence) in [
      (
        '闰月生日',
        '生日',
        '2023年闰二月初十',
        phase == 'save' ? '2023年3月31日星期五' : '2024年3月19日星期二',
      ),
      (
        '农历纪念日',
        '纪念日',
        '2023年四月三十',
        phase == 'save' ? '2023年6月17日星期六' : '2024年6月5日星期三',
      ),
    ]) {
      await tester.tap(find.widgetWithText(ListTile, title));
      await tester.pumpAndSettle();
      expect(find.text('$type · 农历'), findsNWidgets(2));
      expect(find.text(lunar), findsOneWidget);
      expect(find.text(occurrence), findsOneWidget);
      if (title == '闰月生日') {
        expect(find.text('今天', findRichText: true), findsWidgets);
      }
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
  });
}

Future<void> _beginEntry(WidgetTester tester, String type) async {
  await tester.tap(find.byTooltip('添加日期'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(type).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('历法'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('农历').last);
  await tester.pumpAndSettle();
}
