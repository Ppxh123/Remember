import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_motion.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/app/settings_page.dart';
import 'package:remember/dates/date_page.dart';
import 'package:remember/items/items_page.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  const reduced = bool.fromEnvironment('REMEMBER_NAVIGATION_REDUCED');
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  testWidgets('导航滑块、四项几何、打断重定向和页面动画', (tester) async {
    final speed = timeDilation;
    timeDilation = reduced ? 1 : 4;
    try {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      Future<void> shot(String name) async {
        if (!capture || !Platform.isAndroid) return;
        if (!reduced) {
          await binding.takeScreenshot(name);
        } else if (name == 'M02-nav-contract-date') {
          await binding.takeScreenshot('S01-03-android-three-button-inset');
        }
      }

      final db = RememberDatabase(
        databaseName:
            'remember-qa-navigation-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      await tester.pumpWidget(
        MainApp(dateEntries: db, items: db, timeZones: db),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(NavigationBar);
      expect(MediaQuery.disableAnimationsOf(tester.element(bar)), reduced);
      final keys = ['日期', '物品', '保险箱', '设置'];
      Finder tab(int index) =>
          find.widgetWithText(NavigationDestination, keys[index]);
      final pill = find.byKey(const ValueKey('remember-navigation-pill'));
      final align = find.byKey(const ValueKey('remember-navigation-alignment'));
      double x() => tester.getCenter(pill).dx;
      final centers = List.generate(4, (i) => tester.getCenter(tab(i)).dx);
      final width = tester.getSize(tab(0)).width;
      expect(tester.getSize(pill).width, closeTo(width, .1));
      expect(
        tester.getTopLeft(pill).dx -
            tester.getTopLeft(find.byType(RememberNavigation)).dx,
        closeTo(19, .5),
      );
      final bottomGap =
          tester.view.physicalSize.height / tester.view.devicePixelRatio -
          tester.getBottomRight(bar).dy;
      final bottomInset =
          tester.view.viewPadding.bottom / tester.view.devicePixelRatio;
      expect(bottomGap, greaterThanOrEqualTo(bottomInset + 4.9));
      debugPrint('QA_NAV inset=$bottomInset dp; bottom gap=$bottomGap dp');
      for (var index = 0; index < 4; index++) {
        final destination = tab(index);
        expect(tester.getSize(destination).width, closeTo(width, .1));
        final label = find.descendant(
          of: destination,
          matching: find.text(keys[index]),
        );
        final icon = find.descendant(
          of: destination,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.size == const Size.square(23),
          ),
        );
        expect(tester.getCenter(icon).dy, lessThan(tester.getCenter(label).dy));
      }
      expect(x(), closeTo(centers[0], .2));
      expect(tester.widget<NavigationBar>(bar).indicatorColor, isNull);
      final navTheme = find
          .ancestor(of: bar, matching: find.byType(NavigationBarTheme))
          .first;
      expect(
        tester.widget<NavigationBarTheme>(navTheme).data.indicatorColor,
        Colors.transparent,
      );
      expect(
        tester.widget<AnimatedAlign>(align).curve,
        rememberNavigationCurve,
      );
      expect(
        tester.widget<AnimatedAlign>(align).duration,
        reduced ? Duration.zero : const Duration(milliseconds: 300),
      );
      await shot('M02-nav-contract-date');

      Finder tabEntrance(Type type) => find
          .ancestor(
            of: find.byType(type, skipOffstage: false),
            matching: find.byWidgetPredicate(
              (widget) => widget is Opacity && widget.child is Transform,
              skipOffstage: false,
            ),
          )
          .first;
      (double, double) entrance(Finder finder) {
        final opacity = tester.widget<Opacity>(finder);
        return (
          opacity.opacity,
          (opacity.child! as Transform).transform.getTranslation().y,
        );
      }

      final settingEntry = tabEntrance(SettingsPage);
      expect(entrance(settingEntry), reduced ? (1.0, 0.0) : (.45, 7.0));
      await tester.tap(tab(3));
      await tester.pump();
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 90));
        final inFlight = x();
        final mid = entrance(settingEntry);
        expect(inFlight, allOf(greaterThan(centers[0]), lessThan(centers[3])));
        expect(mid.$1, allOf(greaterThan(.45), lessThan(1)));
        expect(mid.$2, allOf(greaterThan(0), lessThan(7)));
        await shot('M01-M02-nav-contract-process');
        await tester.tap(tab(1));
        await tester.pump();
        expect(x(), greaterThan(centers[0]));
        await tester.pumpAndSettle();
        expect(x(), closeTo(centers[1], .2));
        debugPrint(
          'QA_NAV retarget: ${centers[0]} → $inFlight → ${x()}; settings opacity/dy=$mid',
        );
      } else {
        expect(x(), closeTo(centers[3], .2));
        expect(entrance(settingEntry), (1.0, 0.0));
        await _tap(tester, tab(1));
      }
      expect(entrance(tabEntrance(ItemsPage)), (1.0, 0.0));
      await shot('M02-nav-contract-item');
      await _tap(tester, tab(2));
      expect(x(), closeTo(centers[2], .2));
      await shot('M02-nav-contract-vault');
      await _tap(tester, tab(3));
      expect(x(), closeTo(centers[3], .2));
      await shot('M02-nav-contract-settings');
      await _tap(tester, tab(0));
      await _tap(tester, tab(0));
      expect(entrance(tabEntrance(DatePage)), (1.0, 0.0));
      await _tap(tester, find.byTooltip('搜索日期'));
      await tester.enterText(find.byType(TextField), '仅测试入场状态');
      await tester.pump();
      expect(entrance(tabEntrance(DatePage)), (1.0, 0.0));
      await _tap(tester, find.byTooltip('关闭搜索'));

      await tester.tap(find.byTooltip('添加日期'));
      await tester.pump();
      final title = find.text('新建日期', skipOffstage: false);
      final route = find.ancestor(
        of: title,
        matching: find.byKey(
          const ValueKey('remember-route-motion'),
          skipOffstage: false,
        ),
      );
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 100));
        final offset = tester
            .widget<Transform>(route)
            .transform
            .getTranslation()
            .y;
        expect(offset, allOf(greaterThan(0), lessThan(7)));
        await shot('M01-date-form-entering');
      }
      await tester.pumpAndSettle();
      expect(tester.widget<Transform>(route).transform.getTranslation().y, 0);
      final appBar = find.byType(AppBar);
      expect(
        tester.getCenter(title).dx,
        closeTo(tester.getCenter(appBar).dx, 1),
      );
      expect(find.text('取消').hitTestable(), findsOneWidget);
      expect(find.text('保存').hitTestable(), findsOneWidget);
      expect(bar.hitTestable(), findsNothing);
      if (!reduced) {
        await tester.tap(find.text('取消'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 125));
        final reversing = tester
            .widget<Transform>(route)
            .transform
            .getTranslation()
            .y;
        expect(reversing, allOf(greaterThan(0), lessThan(7)));
        debugPrint(
          'QA_NAV subpage return dy=$reversing; centered title, no interactive tabs',
        );
        await shot('M01-date-form-returning');
      } else {
        await tester.tap(find.text('取消'));
      }
      await tester.pumpAndSettle();
      expect(title, findsNothing);
      expect(tester.widget<NavigationBar>(bar).selectedIndex, 0);
      debugPrint(
        'QA_NAV four tabs at $centers, width=$width; search/current tab did not replay; reduced=$reduced',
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
