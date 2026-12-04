import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/app/ui_preferences.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  if (const bool.fromEnvironment('REMEMBER_VAULT_UNLOCK_MOTION_ONLY')) {
    testWidgets('Android 解锁列表淡入、位移和中途立即上锁', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      var reply = Completer<int>();
      var requests = 0;
      final bridge = _VaultBridge(() {
        requests++;
        return reply.future;
      });
      const title = '保险箱动画夹具';
      await _openVault(
        tester,
        bridge,
        seed: (db) async {
          await db.insertVaultRecord(
            bridge.store(
              Uint8List.fromList(
                utf8.encode(jsonEncode([title, 'qa-fixture', 'qa-fictional'])),
              ),
            ),
          );
        },
      );
      await _tab(tester, '保险箱');
      expect(requests, 1);
      expect(find.text('正在验证'), findsOneWidget);
      expect(find.text(title, skipOffstage: false), findsNothing);
      if (capture && Platform.isAndroid) {
        await binding.takeScreenshot('M17-vault-auth-waiting');
      }

      final row = find.widgetWithText(ListTile, title);
      final listTween = find
          .ancestor(
            of: row,
            matching: find.byType(TweenAnimationBuilder<double>),
          )
          .first;
      final transform = find.descendant(
        of: listTween,
        matching: find.byWidgetPredicate(
          (w) => w is Transform && w.child is PageWidth,
        ),
      );
      final listOpacity = find
          .ancestor(of: transform, matching: find.byType(Opacity))
          .first;
      double alpha() => tester.widget<Opacity>(listOpacity).opacity;
      double offset() =>
          tester.widget<Transform>(transform).transform.getTranslation().y;
      Future<void> waitForList() async {
        for (var i = 0; i < 50 && row.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(row, findsOneWidget);
      }

      final speed = timeDilation;
      timeDilation = 8;
      try {
        final timer = Stopwatch()..start();
        reply.complete(1);
        await waitForList();
        expect(
          tester.widget<TweenAnimationBuilder<double>>(listTween).duration,
          const Duration(milliseconds: 240),
        );
        expect(alpha(), inInclusiveRange(.45, .75));
        final first = alpha();
        await tester.pump(const Duration(milliseconds: 95));
        for (var i = 0; i < 6 && alpha() < .65; i++) {
          await tester.pump(const Duration(milliseconds: 95));
        }
        final middle = alpha();
        final movement = offset();
        expect(middle, inExclusiveRange(first, .98));
        expect(movement, inExclusiveRange(0, 7));
        debugPrint(
          'VAULT_UNLOCK first=$first middle=$middle offset=$movement at ${timer.elapsedMilliseconds}ms',
        );
        if (capture && Platform.isAndroid) {
          await binding.takeScreenshot('M17-vault-unlock-mid');
        }
        await tester.tap(find.byTooltip('立即上锁').hitTestable());
        await tester.pump();
        expect(find.text('保险箱已锁定'), findsOneWidget);
        expect(row, findsNothing);
        expect(bridge.closed, contains(1));
        if (capture && Platform.isAndroid) {
          await binding.takeScreenshot('M17-vault-interrupted-locked');
        }
      } finally {
        timeDilation = speed;
      }

      reply = Completer<int>()..complete(2);
      await _press(tester, find.text('验证身份'));
      await waitForList();
      await tester.pumpAndSettle();
      expect(requests, 2);
      expect(alpha(), 1);
      expect(offset(), 0);
      if (capture && Platform.isAndroid) {
        await binding.takeScreenshot('M17-vault-unlock-settled');
      }
      debugPrint(
        'VAULT_UNLOCK interrupted frame relocked; second auth settled opacity=1 offset=0',
      );
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_VAULT_LAYOUT_ONLY')) {
    testWidgets('Android 保险箱锁定和凭据详情布局', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final bridge = _VaultBridge(() async => 1);
      const service = 'GitHub';
      const account = 'demo@example.invalid';
      const secret = 'qa-fictional-layout';
      await _openVault(
        tester,
        bridge,
        appearance: ThemeMode.light,
        autoUnlock: false,
        seed: (db) async {
          await db.insertVaultRecord(
            bridge.store(
              Uint8List.fromList(
                utf8.encode(jsonEncode([service, account, secret])),
              ),
            ),
          );
        },
      );
      await _tab(tester, '保险箱');
      final locked = find.text('保险箱已锁定');
      final panel = find.ancestor(
        of: locked,
        matching: find.byWidgetPredicate(
          (w) => w is ConstrainedBox && w.constraints.minHeight == 430,
        ),
      );
      expect(tester.getSize(panel).height, greaterThanOrEqualTo(430));
      Finder square(Finder child, double size) => find.ancestor(
        of: child,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.constraints ==
                  BoxConstraints.tightFor(width: size, height: size),
        ),
      );
      final symbol = square(find.byIcon(Icons.lock_outline), 106);
      final unlock = find.text('验证身份');
      final centerX = tester.getCenter(panel).dx;
      expect(tester.getCenter(symbol).dx, closeTo(centerX, .5));
      expect(tester.getCenter(locked).dx, closeTo(centerX, .5));
      final unlockButton = find.ancestor(
        of: unlock,
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      );
      expect(tester.getCenter(unlockButton).dx, closeTo(centerX, .5));
      expect(find.byTooltip('添加凭据'), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      if (capture && Platform.isAndroid) {
        await binding.takeScreenshot('V01-01-android-vault-lock-panel');
      }

      await _press(tester, unlock);
      await _wait(tester, () => find.text(service).evaluate().isNotEmpty);
      await _press(tester, find.widgetWithText(ListTile, service));
      final avatar = square(find.text('G'), 75);
      final decoration =
          tester.widget<Container>(avatar).decoration! as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(23));
      final serviceName = find.text(service);
      expect(tester.getCenter(serviceName).dx, closeTo(centerX, .5));
      expect(tester.widget<Text>(serviceName).style?.fontSize, 30);
      final accountRow = find.widgetWithText(ListTile, account);
      final passwordRow = find.widgetWithText(ListTile, '密码');
      final group = find.ancestor(
        of: accountRow,
        matching: find.byType(SurfaceGroup),
      );
      expect(find.descendant(of: group, matching: passwordRow), findsOneWidget);
      expect(find.text('••••••••••••'), findsOneWidget);
      expect(find.text(secret, skipOffstage: false), findsNothing);
      final delete = find.widgetWithText(ListTile, '删除凭据');
      expect(find.descendant(of: group, matching: delete), findsNothing);
      expect(square(find.byIcon(Icons.delete_outline), 40), findsOneWidget);
      if (capture && Platform.isAndroid) {
        await binding.takeScreenshot('V04-01-android-credential-detail-layout');
      }
      debugPrint(
        'VAULT_LAYOUT panel=430 lock=106; avatar=75/radius23; centered title=30; masked grouped credential',
      );
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_VAULT_REDUCED_ONLY')) {
    testWidgets('Android 减少动态时保险箱取消与完成返回', (tester) async {
      final bridge = _VaultBridge(() async => 1);
      const service = 'QA reduced-motion account';
      await _openVault(
        tester,
        bridge,
        seed: (db) async {
          await db.insertVaultRecord(
            bridge.store(
              Uint8List.fromList(
                utf8.encode(jsonEncode([service, 'fixture', 'qa-fictional'])),
              ),
            ),
          );
        },
      );
      await _tab(tester, '保险箱');
      await _wait(tester, () => find.text(service).evaluate().isNotEmpty);
      await _press(tester, find.text(service));
      await _press(tester, find.text('编辑'));
      await tester.enterText(
        find.byType(TextFormField).first,
        'QA reduced draft',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final form = find.text('编辑凭据');
      final context = tester.element(form);
      final navigator = Navigator.of(context);
      expect(MediaQuery.disableAnimationsOf(context), isTrue);
      final motion = find.ancestor(
        of: form,
        matching: find.byKey(const ValueKey('remember-route-motion')),
      );
      void expectStill() {
        final transform = tester.widget<Transform>(motion);
        expect(transform.transform.getTranslation().y, 0);
        expect((transform.child! as Opacity).opacity, 1);
      }

      // The host sends one Android edge swipe with a reversal, as in the
      // native normal-motion probe.
      debugPrint('VAULT_REDUCED_SWIPE_READY');
      final timer = Stopwatch()..start();
      var sawGesture = false;
      while (timer.elapsed < const Duration(seconds: 25)) {
        await tester.pump(const Duration(milliseconds: 32));
        expectStill();
        final active = navigator.userGestureInProgress;
        if (sawGesture && !active) break;
        sawGesture |= active;
      }
      expect(sawGesture, isTrue);
      expect(navigator.userGestureInProgress, isFalse);
      expect(find.text('QA reduced draft'), findsOneWidget);
      debugPrint(
        'VAULT_REDUCED native cancel: offset=0, opacity=1, draft retained',
      );

      expect(await _backEvent(tester, 'startBackGesture', .01), true);
      await _backEvent(tester, 'updateBackGestureProgress', .7);
      await tester.pump();
      expectStill();
      await _backEvent(tester, 'commitBackGesture');
      await tester.pump();
      expect(find.text('凭据详情'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(form, findsNothing);
      expect(find.text(service), findsOneWidget);
      expect(find.text('QA reduced draft'), findsNothing);
      expect(navigator.userGestureInProgress, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(navigator.canPop(), isFalse);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      debugPrint(
        'VAULT_REDUCED commit reached detail; system back restored vault tab',
      );
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_VAULT_PREDICTIVE_ONLY')) {
    testWidgets('保险箱返回跟手，取消保留草稿，锁定清除历史页', (tester) async {
      final bridge = _VaultBridge(() async => 1);
      await _openVault(tester, bridge);
      await _tab(tester, '保险箱');
      await _wait(tester, () => find.text('还没有账号凭据').evaluate().isNotEmpty);
      await _press(tester, find.byTooltip('添加凭据'));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'QA fictional service');
      await tester.enterText(fields.at(1), 'qa@example.invalid');
      await tester.enterText(fields.at(2), 'qa-fictional-password');
      await _press(tester, find.text('保存凭据'));
      await _wait(
        tester,
        () => find.text('QA fictional service').evaluate().isNotEmpty,
      );
      await _press(tester, find.text('QA fictional service'));
      await _press(tester, find.text('编辑'));

      await tester.enterText(fields.at(0), 'QA unsaved draft');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final form = find.text('编辑凭据');
      final navigator = Navigator.of(tester.element(form));
      final motion = find.ancestor(
        of: form,
        matching: find.byKey(const ValueKey('remember-route-motion')),
      );
      double offset() =>
          tester.widget<Transform>(motion).transform.getTranslation().y;
      expect(offset(), 0);
      if (const bool.fromEnvironment('REMEMBER_VAULT_NATIVE_SWIPE')) {
        debugPrint('VAULT_NATIVE_SWIPE_READY');
        final timer = Stopwatch()..start();
        var maximumOffset = 0.0;
        while (timer.elapsed < const Duration(seconds: 25)) {
          await tester.pump(const Duration(milliseconds: 32));
          expect(form, findsOneWidget);
          final current = offset();
          if (current > maximumOffset) maximumOffset = current;
          if (maximumOffset > .25 &&
              current == 0 &&
              !navigator.userGestureInProgress) {
            break;
          }
        }
        expect(maximumOffset, greaterThan(.25));
        expect(offset(), 0);
        expect(navigator.userGestureInProgress, false);
        expect(find.text('QA unsaved draft'), findsOneWidget);
        debugPrint(
          'VAULT_NATIVE_SWIPE_CANCEL maxOffset=$maximumOffset; draft retained',
        );
      }

      expect(await _backEvent(tester, 'startBackGesture', .01), true);
      await _backEvent(tester, 'updateBackGestureProgress', .55);
      await tester.pump();
      final dragged = offset();
      expect(dragged, closeTo(3.85, .03));
      await _backEvent(tester, 'updateBackGestureProgress', .20);
      await tester.pump();
      expect(offset(), closeTo(1.4, .03));
      await _backEvent(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(offset(), 0);
      expect(navigator.userGestureInProgress, false);
      expect(find.text('QA unsaved draft'), findsOneWidget);

      expect(await _backEvent(tester, 'startBackGesture', .01), true);
      await _backEvent(tester, 'updateBackGestureProgress', .7);
      await tester.pump();
      final beforeCommit = offset();
      await _backEvent(tester, 'commitBackGesture');
      await tester.pump();
      expect(offset(), greaterThanOrEqualTo(beforeCommit - .02));
      await tester.pumpAndSettle();
      final detail = find.text('凭据详情');
      expect(detail, findsOneWidget);
      expect(find.text('QA fictional service'), findsOneWidget);
      expect(find.text('QA unsaved draft'), findsNothing);
      expect(find.text('qa-fictional-password'), findsNothing);
      expect(navigator.userGestureInProgress, false);
      expect(await _backEvent(tester, 'startBackGesture', .01), true);
      await _backEvent(tester, 'updateBackGestureProgress', .5);
      await tester.pump();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      await _backEvent(tester, 'cancelBackGesture');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('保险箱已锁定'), findsOneWidget);
      expect(navigator.canPop(), false);
      expect(navigator.userGestureInProgress, false);
      expect(
        find.text('QA fictional service', skipOffstage: false),
        findsNothing,
      );
      expect(bridge.closed, contains(1));
      expect(tester.takeException(), isNull);
      debugPrint(
        'VAULT_PREDICTIVE edit drag=$dragged -> 1.4 -> 0; draft retained; commit and lock passed',
      );
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_VAULT_EDGE_ONLY')) {
    testWidgets(
      'Android 长密码放大字体、滚动与返回后遮蔽',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        if (capture && Platform.isAndroid) {
          await binding.convertFlutterSurfaceToImage();
        }
        final bridge = _VaultBridge(() async => 1);
        const name = '长密码夹具';
        final secret = List.filled(12, 'qa-FICTION-0123456789').join('-');
        await _openVault(
          tester,
          bridge,
          seed: (db) async {
            await db.insertVaultRecord(
              bridge.store(
                Uint8List.fromList(
                  utf8.encode(jsonEncode([name, 'fixture-only', secret])),
                ),
              ),
            );
          },
        );
        await _tab(tester, '保险箱');
        await _wait(
          tester,
          () => find.widgetWithText(ListTile, name).evaluate().isNotEmpty,
        );
        await _press(tester, find.widgetWithText(ListTile, name));
        final row = find.widgetWithText(ListTile, '密码');
        final size = tester.getSize(row);
        expect(find.text(secret, skipOffstage: false), findsNothing);
        await tester.tap(find.byTooltip('显示密码'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        final scroll = find.descendant(
          of: row,
          matching: find.byType(SingleChildScrollView),
        );
        final scroller = find.descendant(
          of: scroll,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scroller).position;
        expect(position.maxScrollExtent, greaterThan(1000));
        expect(tester.getSize(row), size);
        await tester.pumpAndSettle();
        await tester.drag(scroll, const Offset(-130, 0));
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(20));
        expect(tester.getSize(row), size);
        if (capture && Platform.isAndroid) {
          await binding.takeScreenshot('V04-02-long-fixture-large-font');
        }
        await _press(
          tester,
          find.byTooltip(
            MaterialLocalizations.of(
              tester.element(find.text('凭据详情')),
            ).backButtonTooltip,
          ),
        );
        expect(find.text(secret, skipOffstage: false), findsNothing);
        await _press(tester, find.widgetWithText(ListTile, name));
        expect(find.text('••••••••••••'), findsOneWidget);
        expect(find.text(secret, skipOffstage: false), findsNothing);
        expect(tester.takeException(), isNull);
        debugPrint(
          'QA_VAULT_LONG: 2x text, horizontal scroll, stable row and redisplay masked',
        );
      },
      skip: const bool.fromEnvironment('REMEMBER_VAULT_STALE_ONLY'),
    );

    testWidgets('Android 认证跨过后台后迟到仍锁定', (tester) async {
      final pending = Completer<int>();
      var requests = 0;
      final bridge = _VaultBridge(() {
        requests++;
        return pending.future;
      });
      await _openVault(tester, bridge);
      await _tab(tester, '保险箱');
      await _wait(tester, () => requests == 1);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      pending.complete(1);
      await tester.pumpAndSettle();
      expect(find.text('保险箱已锁定'), findsOneWidget);
      expect(find.text('还没有账号凭据'), findsNothing);
      expect(bridge.closed, contains(1));
      debugPrint(
        'QA_VAULT_STALE: reply delivered after resume closed session without decrypting',
      );
    });
    testWidgets('Android 旧版系统凭据页面可返回成功', (tester) async {
      final pending = Completer<int>();
      var requests = 0;
      final bridge = _VaultBridge(() {
        requests++;
        return pending.future;
      }, legacyActivity: true);
      await _openVault(tester, bridge);
      await _tab(tester, '保险箱');
      await _wait(tester, () => requests == 1);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      pending.complete(1);
      await _wait(tester, () => find.text('还没有账号凭据').evaluate().isNotEmpty);
      expect(bridge.closed, isEmpty);
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_VAULT_VISUAL_ONLY')) {
    testWidgets('Android 深色保险箱补充页面截图', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      Future<void> shot(String name) async {
        if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
      }

      var attempts = 0;
      final bridge = _VaultBridge(() async => ++attempts);
      final db = await _openVault(tester, bridge);
      await _tab(tester, '保险箱');
      await _wait(tester, () => find.text('还没有账号凭据').evaluate().isNotEmpty);
      await shot('P50-android-dark-empty-vault');
      await _press(tester, find.byTooltip('添加凭据'));
      await shot('P33-android-dark-credential-create');
      await _press(tester, find.text('取消'));
      await _press(tester, find.byTooltip('立即上锁'));
      await db.insertVaultRecord(
        bridge.store(
          Uint8List.fromList(
            utf8.encode(jsonEncode(['绘本书店', 'qa-account', 'qa-fictional'])),
          ),
        ),
      );
      await _press(tester, find.text('验证身份'));
      await _wait(tester, () => find.text('绘本书店').evaluate().isNotEmpty);
      await shot('P30-android-dark-vault');
      await _press(tester, find.text('绘本书店'));
      await shot('P31-android-dark-credential-detail');
      await _press(tester, find.text('编辑'));
      await shot('P32-android-dark-credential-edit');
      await _press(tester, find.text('取消'));
      await _press(tester, find.text('删除凭据'));
      await shot('V04-05-android-dark-delete-confirm');
      await _press(tester, find.text('取消'));
    });
    return;
  }

  testWidgets(
    'Android 保险箱取消认证、深色搜索及独立库 CRUD',
    (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      Future<void> shot(String name) async {
        if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
      }

      var attempts = 0;
      var rejectSave = true;
      final bridge = _VaultBridge(() async {
        attempts++;
        if (attempts == 1) throw PlatformException(code: 'cancelled');
        return attempts;
      }, rejectSave: () => rejectSave);
      final db = await _openVault(tester, bridge);
      await _tab(tester, '保险箱');
      await _wait(tester, () => attempts == 1);
      await tester.pump(const Duration(milliseconds: 650));
      expect(attempts, 1);
      expect(find.text('保险箱已锁定'), findsOneWidget);
      await _press(tester, find.text('验证身份'));
      await _wait(tester, () => find.text('还没有账号凭据').evaluate().isNotEmpty);
      expect(
        Theme.of(tester.element(find.text('还没有账号凭据'))).brightness,
        Brightness.dark,
      );
      await shot('P50-android-dark-empty-vault');
      expect(attempts, 2);

      await _press(tester, find.byTooltip('添加凭据'));
      await shot('P33-android-dark-credential-create');
      await _press(tester, find.text('保存凭据'));
      for (final label in ['服务', '账号', '密码']) {
        expect(find.text('请输入$label'), findsOneWidget);
      }
      final fields = find.byType(TextFormField);
      expect(
        tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isTrue,
      );
      await tester.enterText(fields.at(0), '绘本书店');
      await tester.enterText(fields.at(1), 'qa-account');
      const secret = 'qa-only-fictional-password';
      await tester.enterText(fields.at(2), secret);
      await _press(tester, find.text('保存凭据'));
      expect(find.text('保存凭据失败，请重试'), findsOneWidget);
      expect(await db.readVaultRecords(), isEmpty);
      expect(
        tester.widget<TextFormField>(fields.at(0)).controller!.text,
        '绘本书店',
      );
      rejectSave = false;
      await _press(tester, find.text('保存凭据'));
      await _wait(tester, () => find.text('绘本书店').evaluate().isNotEmpty);
      expect((await db.readVaultRecords()).single.ciphertext, hasLength(2));
      await shot('P30-android-dark-vault');

      final search = find.byType(TextField);
      await tester.enterText(search, secret);
      await tester.pumpAndSettle();
      expect(find.text('没有符合条件的凭据'), findsOneWidget);
      expect(find.widgetWithText(ListTile, '绘本书店'), findsNothing);
      for (final query in ['qa-account', '绘本']) {
        await tester.enterText(search, query);
        await tester.pumpAndSettle();
        expect(find.widgetWithText(ListTile, '绘本书店'), findsOneWidget);
      }
      await tester.enterText(search, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _press(tester, find.widgetWithText(ListTile, '绘本书店'));
      await shot('P31-android-dark-credential-detail');
      expect(find.text(secret), findsNothing);
      await _press(tester, find.byTooltip('显示密码'));
      expect(find.text(secret), findsOneWidget);
      await _press(tester, find.text('编辑'));
      expect(find.byType(TextFormField), findsNWidgets(3));
      expect(
        tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isTrue,
      );
      await shot('P32-android-dark-credential-edit');
      await tester.enterText(fields.first, '取消的改动');
      await _press(tester, find.text('取消'));
      expect(find.text(secret), findsNothing);
      expect(find.text('绘本书店'), findsOneWidget);
      await _press(tester, find.text('编辑'));
      await tester.enterText(fields.first, '更新的绘本书店');
      await _press(tester, find.text('保存凭据'));
      await _wait(tester, () => find.text('更新的绘本书店').evaluate().isNotEmpty);
      expect(
        (await db.readVaultRecords()).single.ciphertext,
        orderedEquals([0xA5, 2]),
      );
      await _press(tester, find.text('删除凭据'));
      await shot('V04-05-android-dark-delete-confirm');
      await _press(tester, find.text('取消'));
      expect(await db.readVaultRecords(), hasLength(1));
      await _press(tester, find.text('删除凭据'));
      await _press(tester, find.text('删除'));
      await _wait(tester, () => find.text('还没有账号凭据').evaluate().isNotEmpty);
      expect(await db.readVaultRecords(), isEmpty);
      await _press(tester, find.byTooltip('立即上锁'));
      expect(find.text('保险箱已锁定'), findsOneWidget);
      expect(bridge.closed, contains(2));
    },
    skip: const bool.fromEnvironment('REMEMBER_VAULT_LIFECYCLE_ONLY'),
  );

  testWidgets('Android 保险箱关闭后拒绝迟到认证并销毁后台草稿', (tester) async {
    final firstReply = Completer<int>();
    final backgroundReply = Completer<int>();
    var attempts = 0;
    final bridge = _VaultBridge(() async {
      attempts++;
      if (attempts == 1) return firstReply.future;
      if (attempts == 2) return backgroundReply.future;
      return attempts;
    });
    await _openVault(tester, bridge);
    await _tab(tester, '保险箱');
    await _wait(tester, () => attempts == 1);
    await _tab(tester, '日期');
    firstReply.complete(1);
    await _wait(tester, () => bridge.closed.contains(1));
    expect(find.text('还没有账号凭据'), findsNothing);

    await _tab(tester, '保险箱');
    await _wait(tester, () => attempts == 2);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    backgroundReply.complete(2);
    await tester.runAsync(() async {
      for (var step = 0; step < 40 && !bridge.closed.contains(2); step++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    });
    expect(bridge.closed, contains(2));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('保险箱已锁定'), findsOneWidget);
    await _press(tester, find.text('验证身份'));
    await _wait(tester, () => find.text('还没有账号凭据').evaluate().isNotEmpty);
    await _press(tester, find.byTooltip('添加凭据'));
    const draft = 'qa-fictional-unsaved-draft';
    await tester.enterText(find.byType(TextFormField).last, draft);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.text('保险箱已锁定'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text(draft, skipOffstage: false), findsNothing);
    expect(bridge.closed, contains(3));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}

Future<Object?> _backEvent(
  WidgetTester tester,
  String method, [
  double? progress,
]) async {
  const codec = StandardMethodCodec();
  final result = Completer<ByteData?>();
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.backGesture.name,
    codec.encodeMethodCall(
      MethodCall(
        method,
        progress == null
            ? null
            : {
                'touchOffset': [2 + 300 * progress, 350],
                'progress': progress,
                'swipeEdge': 0,
              },
      ),
    ),
    result.complete,
  );
  final reply = await result.future;
  return reply == null ? null : codec.decodeEnvelope(reply);
}

Future<RememberDatabase> _openVault(
  WidgetTester tester,
  _VaultBridge bridge, {
  Future<void> Function(RememberDatabase)? seed,
  ThemeMode appearance = ThemeMode.dark,
  bool autoUnlock = true,
}) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(CredentialVault.channel, bridge.handle);
  addTearDown(
    () => messenger.setMockMethodCallHandler(CredentialVault.channel, null),
  );
  final db = RememberDatabase(
    databaseName:
        'remember-qa-vault-${DateTime.now().microsecondsSinceEpoch}.db',
  );
  await seed?.call(db);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(
    MainApp(
      dateEntries: db,
      items: db,
      timeZones: db,
      vault: CredentialVault(db),
      autoUnlockVault: autoUnlock,
      initialPreferences: UiPreferences(appearance: appearance),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

class _VaultBridge {
  _VaultBridge(this.unlock, {this.rejectSave, this.legacyActivity = false});
  final Future<int> Function() unlock;
  final bool Function()? rejectSave;
  final bool legacyActivity;
  final closed = <int>[];
  final _plaintextByToken = <int, Uint8List>{};

  Uint8List store(Uint8List plaintext) {
    final token = _plaintextByToken.length + 1;
    _plaintextByToken[token] = Uint8List.fromList(plaintext);
    return Uint8List.fromList([0xA5, token]);
  }

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'usesLegacyCredentialActivity':
        return legacyActivity;
      case 'unlock':
        return unlock();
      case 'lock':
        closed.add(call.arguments as int);
        return null;
      case 'redacted':
        return null;
      case 'encrypt':
        if (rejectSave?.call() == true) {
          throw PlatformException(code: 'unavailable');
        }
        return store((call.arguments as Map)['bytes'] as Uint8List);
      case 'decrypt':
        final token = ((call.arguments as Map)['bytes'] as Uint8List)[1];
        return _plaintextByToken[token];
      default:
        throw MissingPluginException(call.method);
    }
  }
}

Future<void> _tab(WidgetTester tester, String text) =>
    _press(tester, find.widgetWithText(NavigationDestination, text));

Future<void> _press(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _wait(WidgetTester tester, bool Function() ready) async {
  for (var n = 0; n < 40 && !ready(); n++) {
    await tester.pump(const Duration(milliseconds: 75));
  }
  expect(ready(), isTrue);
  await tester.pumpAndSettle();
}
