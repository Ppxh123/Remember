import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const recordDateMutation = bool.fromEnvironment(
    'REMEMBER_DATE_MUTATION_RECORD',
  );
  binding.framePolicy = recordDateMutation
      ? LiveTestWidgetsFlutterBindingFramePolicy.fullyLive
      : LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const mutationOnly = bool.fromEnvironment(
    'REMEMBER_DATE_MUTATION_MOTION_ONLY',
  );
  const reducedOnly = bool.fromEnvironment(
    'REMEMBER_RESULT_REDUCED_MOTION_ONLY',
  );
  const skipFilter = bool.fromEnvironment(
    'REMEMBER_SKIP_VERIFIED_FILTER_MOTION',
  );
  final day = DateTime.utc(2026, 11, 30);

  Future<void> shot(String name) async {
    if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
  }

  Future<RememberDatabase> open(
    WidgetTester tester, {
    bool seeded = false,
  }) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    final db = RememberDatabase(
      databaseName:
          'remember-qa-result-motion-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    if (seeded) {
      await db.add(
        DateEntry(title: '期末考试', targetDate: DateTime.utc(2026, 12, 15)),
      );
      await db.add(
        DateEntry(
          title: '小林生日',
          type: DateEntryType.birthday,
          targetDate: DateTime.utc(2000, 12, 20),
        ),
      );
      for (var number = 20; number >= 1; number--) {
        await db.addItem(
          ItemDraft(
            name: '物品 $number',
            expiry: ItemExpiry.direct(day.add(const Duration(days: 8))),
          ),
        );
      }
    }
    await tester.pumpWidget(
      MainApp(dateEntries: db, items: db, timeZones: db, now: () => day),
    );
    await tester.pumpAndSettle();
    return db;
  }

  if (reducedOnly) {
    testWidgets('M08/M14 Android 减少动态时筛选和布局直接切换', (tester) async {
      final db = await open(tester, seeded: true);
      final birthday = find.widgetWithText(ChoiceChip, '生日');
      expect(MediaQuery.disableAnimationsOf(tester.element(birthday)), isTrue);
      await tester.tap(birthday);
      await tester.pump();
      expect(find.text('小林生日'), findsOneWidget);
      expect(_resultFade(find.text('小林生日')), findsNothing);
      await tester.tap(find.widgetWithText(NavigationDestination, '物品'));
      await tester.pumpAndSettle();
      final first = (await db.readItems()).first;
      await tester.tap(find.byTooltip('切换到列表'));
      await tester.pump();
      expect(find.byKey(ValueKey(('item-layout', first.id))), findsNothing);
      expect(find.byTooltip('切换到网格'), findsOneWidget);
      expect(find.text('未设置购入日期'), findsWidgets);
      await tester.tap(find.byTooltip('切换到网格'));
      await tester.pump();
      expect(find.byTooltip('切换到列表'), findsOneWidget);
      expect(find.text('未设置购入日期'), findsNothing);
      debugPrint(
        'QA_M08_M14_REDUCED platform flag=true; date filtering and both item layouts immediate',
      );
    });
    return;
  }

  testWidgets('M09 首次插入和删除最后一条日期保留过渡', (tester) async {
    final previousSpeed = timeDilation;
    timeDilation = recordDateMutation ? 1 : 4;
    try {
      final db = await open(tester);
      final empty = find.text('还没有日期条目');
      expect(empty, findsOneWidget);
      Future<void> pauseForRecording() async {
        if (recordDateMutation) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
        }
      }

      if (recordDateMutation) {
        debugPrint('QA_DATE_MUTATION_RECORD_READY speed=$timeDilation');
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      await shot('M09-date-first-before');
      await tester.tap(find.byTooltip('添加日期'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '首次新增的日期');
      await tester.pumpAndSettle();
      await pauseForRecording();
      final results = find.text('即将到来');
      await tester.tap(find.text('保存'));
      if (!recordDateMutation) {
        final inserting = await _sampleFade(tester, results);
        debugPrint('QA_M09 inserting=$inserting');
        await shot('M09-date-first-intermediate');
      }
      await tester.pumpAndSettle();
      expect(results, findsOneWidget);
      expect(empty, findsNothing);
      expect(await db.read(), hasLength(1));
      await shot('M09-date-first-end');
      await pauseForRecording();

      await tester.tap(find.text('首次新增的日期').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('删除日期'));
      await tester.tap(find.text('删除日期'));
      await tester.pumpAndSettle();
      await pauseForRecording();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('删除'),
        ),
      );
      if (!recordDateMutation) {
        final deleting = await _sampleFade(tester, empty);
        final featuredFade = _resultFade(find.text('最近的日期'))
            .evaluate()
            .map((element) => (element.widget as FadeTransition).opacity.value)
            .single;
        expect(featuredFade, allOf(greaterThan(0), lessThan(1)));
        debugPrint(
          'QA_M09 deleteOpacity=$deleting outgoingFeaturedOpacity=$featuredFade',
        );
        await shot('M09-date-last-intermediate');
      }
      await tester.pumpAndSettle();
      expect(empty, findsOneWidget);
      expect(results, findsNothing);
      expect(await db.read(), isEmpty);
      await shot('M09-date-last-end');
      debugPrint('QA_M09 SQLite date mutation 0→1→0; speed=$timeDilation');
    } finally {
      timeDilation = previousSpeed;
    }
  });

  if (!mutationOnly) {
    testWidgets('M08/M14 筛选过程、空态和长物品列表切换', (tester) async {
      final db = await open(tester, seeded: true);
      if (!skipFilter) {
        Finder chip(String label) => find.widgetWithText(ChoiceChip, label);
        bool selected(String label) =>
            tester.widget<ChoiceChip>(chip(label)).selected;

        await shot('M08-date-filter-initial');
        await tester.tap(chip('生日'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 70));
        final birthdays = find.text('小林生日');
        expect(selected('生日'), isTrue);
        final dateOpacity = _localOpacity(birthdays);
        expect(dateOpacity, allOf(greaterThan(0), lessThan(1)));
        await shot('M08-date-birthday-070ms');
        await tester.tap(chip('纪念日'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 64));
        expect(selected('纪念日'), isTrue);
        expect(
          _localOpacity(find.text('没有符合条件的日期')),
          allOf(greaterThan(0), lessThan(1)),
        );
        await shot('M09-date-empty-064ms');
        await tester.tap(chip('全部'));
        await tester.pumpAndSettle();
        expect(selected('全部'), isTrue);
        expect(birthdays, findsOneWidget);
        expect(find.text('没有符合条件的日期'), findsNothing);

        await tester.tap(find.widgetWithText(NavigationDestination, '物品'));
        await tester.pumpAndSettle();
        await tester.tap(chip('已过期'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        final fading = find.byType(SliverOpacity);
        final itemOpacity = tester.widget<SliverOpacity>(fading).opacity;
        expect(itemOpacity, allOf(greaterThan(.65), lessThan(1)));
        expect(selected('已过期'), isTrue);
        expect(find.text('没有符合条件的物品'), findsOneWidget);
        await shot('M08-item-expired-080ms');
        await tester.tap(chip('全部'));
        await tester.pumpAndSettle();
        expect(selected('全部'), isTrue);
        expect(find.text('没有符合条件的物品'), findsNothing);
        debugPrint(
          'QA_M08 dateOpacity=$dateOpacity itemOpacity=$itemOpacity rapid filter returned to all',
        );
      } else {
        await tester.tap(find.widgetWithText(NavigationDestination, '物品'));
        await tester.pumpAndSettle();
      }

      final previousSpeed = timeDilation;
      timeDilation = 4;
      try {
        final items = await db.readItems();
        final group = find.byKey(ValueKey(('item-layout', items.first.id)));
        double height() => tester.getSize(group).height;
        final gridHeight = height();
        await shot('M14-grid-initial');
        await tester.tap(find.byTooltip('切换到列表'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 110));
        final forward = height();
        await shot('M14-list-intermediate');
        await tester.pumpAndSettle();
        final listHeight = height();
        expect(forward, allOf(lessThan(gridHeight), greaterThan(listHeight)));
        await shot('M14-list-end');
        await tester.tap(find.byTooltip('切换到网格'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 92));
        final reverse = height();
        expect(reverse, allOf(lessThan(gridHeight), greaterThan(listHeight)));
        await shot('M14-grid-intermediate');
        await tester.tap(find.byTooltip('切换到列表'));
        await tester.pumpAndSettle();
        expect(height(), listHeight);
        expect(find.text('物品 1'), findsOneWidget);
        final scroll = find.byType(CustomScrollView).first;
        await tester.scrollUntilVisible(
          find.text('物品 20'),
          330,
          scrollable: find
              .descendant(
                of: scroll,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                ),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.text('物品 20').hitTestable(), findsOneWidget);
        expect(
          (await db.readItems()).map((item) => item.id),
          items.map((item) => item.id),
        );
        debugPrint(
          'QA_M14 grid=$gridHeight forward=$forward list=$listHeight reverse=$reverse interrupted=$listHeight; reached item 20',
        );
      } finally {
        timeDilation = previousSpeed;
      }
    });
  }
}

double _localOpacity(Finder content) => _resultFade(content)
    .evaluate()
    .map((element) => (element.widget as FadeTransition).opacity)
    .firstWhere((opacity) => opacity.status == AnimationStatus.forward)
    .value;

Future<double> _sampleFade(WidgetTester tester, Finder target) async {
  final fade = _resultFade(target);
  for (var frame = 0; frame < 180; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    for (final element in fade.evaluate()) {
      final opacity = (element.widget as FadeTransition).opacity;
      if (opacity.status == AnimationStatus.forward &&
          opacity.value > 0 &&
          opacity.value < 1) {
        return opacity.value;
      }
    }
  }
  fail(
    '没有捕捉到日期列表的局部淡变过程。结果=${target.evaluate().length}，表单=${find.text('新建日期').evaluate().length}',
  );
}

Finder _resultFade(Finder content) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) =>
        widget is AnimatedSwitcher &&
        widget.duration == const Duration(milliseconds: 220),
  ),
  matching: find.ancestor(of: content, matching: find.byType(FadeTransition)),
);
