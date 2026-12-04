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
import 'package:remember/dates/date_entries.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/storage/remember_database.dart';
import 'package:remember/vault/credential_vault.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const subset = String.fromEnvironment('REMEMBER_SHELL_FEEDBACK');

  Future<void> beginCapture() async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
  }

  Future<void> shot(String name) async {
    if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
  }

  RememberDatabase fixture() {
    final db = RememberDatabase(
      databaseName:
          'remember-qa-shell-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    return db;
  }

  if (subset == 'reduced') {
    testWidgets('M04 Android 减少动态时紧凑标题立即切换', (tester) async {
      final db = fixture();
      for (var index = 0; index < 12; index++) {
        await db.addItem(ItemDraft(name: '物品夹具 $index'));
      }
      await tester.pumpWidget(
        MainApp(dateEntries: db, items: db, timeZones: db),
      );
      await tester.pumpAndSettle();
      await _tap(tester, _tab('物品'));
      final compact = find.byType(CompactPage);
      expect(MediaQuery.disableAnimationsOf(tester.element(compact)), isTrue);
      final panel = find.descendant(
        of: compact,
        matching: find.widgetWithText(AnimatedOpacity, '物品'),
      );
      expect(tester.widget<AnimatedOpacity>(panel).duration, Duration.zero);
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: compact,
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Scrollable &&
                        widget.axisDirection == AxisDirection.down,
                  ),
                )
                .first,
          )
          .position;
      final child = find.descendant(
        of: panel,
        matching: find.byType(FadeTransition),
      );
      position.jumpTo(76);
      await tester.pump();
      await tester.pump();
      expect(tester.widget<FadeTransition>(child).opacity.value, 1);
      position.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(tester.widget<FadeTransition>(child).opacity.value, 0);
      debugPrint('QA_M04_REDUCED Android flag=true duration=0 alpha 1→0');
    });
    return;
  }

  if (subset != 'compact' && subset != 'vault-settings') {
    testWidgets('M10 设置写入失败显示在安全区，提示退出后可重试', (tester) async {
      await beginCapture();
      final speed = timeDilation;
      timeDilation = 3;
      try {
        final db = fixture();
        var attempts = 0;
        await tester.pumpWidget(
          MainApp(
            dateEntries: db,
            items: db,
            timeZones: db,
            initialPreferences: const UiPreferences(
              appearance: ThemeMode.light,
            ),
            savePreferences: (value) async {
              attempts++;
              if (attempts == 1) {
                throw StateError('QA rejected only first write');
              }
              await db.writeUiPreferences(value.values);
            },
          ),
        );
        await tester.pumpAndSettle();
        await _tap(tester, _tab('设置'));
        await _tap(tester, find.text('应用外观'));
        final toast = find.byKey(const ValueKey('remember-toast-opacity'));
        final message = find.text('保存应用偏好失败，请重试');
        double opacity() => tester.widget<Opacity>(toast).opacity;
        double offset() => (tester.widget<Opacity>(toast).child! as Transform)
            .transform
            .getTranslation()
            .y;
        expect(toast, findsNothing);
        await shot('M10-settings-error-before');
        await tester.tap(find.text('深色'));
        expect(
          await _until(
            tester,
            () => toast.evaluate().isNotEmpty && opacity() > 0 && opacity() < 1,
          ),
          isTrue,
        );
        final incoming = opacity();
        final incomingOffset = offset();
        expect(incomingOffset, closeTo(12 * (1 - incoming), .01));
        await shot('M10-settings-error-entering');
        await tester.pumpAndSettle();
        expect(opacity(), 1);
        expect(offset(), 0);
        expect(message, findsOneWidget);
        expect(
          tester.getBottomRight(message).dy,
          lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
        );
        expect(
          find.ancestor(
            of: message,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.liveRegion == true,
            ),
          ),
          findsOneWidget,
        );
        expect((await db.readUiPreferences()).isEmpty, isTrue);
        expect(
          Theme.of(tester.element(find.text('应用外观'))).brightness,
          Brightness.light,
        );
        await shot('M10-settings-error-visible');
        expect(
          await _until(
            tester,
            () => toast.evaluate().isNotEmpty && opacity() > 0 && opacity() < 1,
            frames: 100,
            step: 34,
          ),
          isTrue,
        );
        final outgoing = opacity();
        await tester.pumpAndSettle();
        expect(message, findsNothing);
        await shot('M10-settings-error-cleared');
        await _tap(tester, find.text('应用外观'));
        await _tap(tester, find.text('深色'));
        expect(
          await _until(
            tester,
            () =>
                Theme.of(tester.element(find.text('应用外观'))).brightness ==
                Brightness.dark,
          ),
          isTrue,
        );
        expect(attempts, 2);
        expect(
          UiPreferences.fromValues(await db.readUiPreferences()).appearance,
          ThemeMode.dark,
        );
        expect(message, findsNothing);
        debugPrint(
          'QA_M10 incoming=$incoming dy=$incomingOffset outgoing=$outgoing; no overlay after dismissal; retry persisted',
        );
      } finally {
        timeDilation = speed;
      }
    });
  }

  if (subset != 'toast') {
    testWidgets('M04 Android 四页紧凑标题、返回顶部、紧凑新增入口', (tester) async {
      await beginCapture();
      final speed = timeDilation;
      timeDilation = 3;
      try {
        final db = fixture();
        final now = DateTime.utc(2026, 11, 30);
        for (var index = 1; index <= 20; index++) {
          await db.add(
            DateEntry(
              title: '日期夹具 $index',
              targetDate: now.add(Duration(days: index)),
            ),
          );
          await db.addItem(ItemDraft(name: '物品夹具 $index'));
          await db.insertVaultRecord(Uint8List.fromList([index]));
        }
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          CredentialVault.channel,
          (call) async => switch (call.method) {
            'usesLegacyCredentialActivity' => false,
            'unlock' => 1,
            'lock' || 'redacted' => null,
            'decrypt' => Uint8List.fromList(
              utf8.encode(
                jsonEncode([
                  '凭据夹具 ${(call.arguments as Map)['bytes'][0]}',
                  'demo@example.com',
                  'fixture-only',
                ]),
              ),
            ),
            _ => throw MissingPluginException(call.method),
          },
        );
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(CredentialVault.channel, null),
        );
        await tester.pumpWidget(
          MainApp(
            dateEntries: db,
            items: db,
            timeZones: db,
            now: () => now,
            vault: CredentialVault(db),
            autoUnlockVault: true,
          ),
        );
        await tester.pumpAndSettle();

        for (final (label, id, addLabel, form)
            in <(String, String, String?, String?)>[
              ('日期', 'date', '新建日期', '新建日期'),
              ('物品', 'item', '新建物品', '新建物品'),
              ('保险箱', 'vault', '新建凭据', '添加凭据'),
              ('设置', 'settings', null, null),
            ]) {
          if (subset == 'vault-settings' && (id == 'date' || id == 'item')) {
            continue;
          }
          await _tap(tester, _tab(label));
          final compact = find.byType(CompactPage);
          expect(
            await _until(tester, () => compact.evaluate().isNotEmpty),
            isTrue,
          );
          final scrollable = find
              .descendant(
                of: compact,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                ),
              )
              .first;
          final state = tester.state<ScrollableState>(scrollable);
          final position = state.position;
          final panel = find.descendant(
            of: compact,
            matching: find.widgetWithText(AnimatedOpacity, label),
          );
          final fade = find.descendant(
            of: panel,
            matching: find.byType(FadeTransition),
          );
          double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
          expect(opacity(), 0);
          expect(position.maxScrollExtent, greaterThan(76), reason: label);
          position.jumpTo(74);
          await tester.pumpAndSettle();
          expect(opacity(), 0);
          position.jumpTo(76);
          expect(
            await _until(tester, () => opacity() > 0 && opacity() < 1),
            isTrue,
          );
          final entering = opacity();
          await shot('M04-$id-entering');
          await tester.pumpAndSettle();
          expect(opacity(), 1);
          final title = find.descendant(of: panel, matching: find.text(label));
          expect(
            tester.getCenter(title).dx,
            closeTo(tester.getCenter(panel).dx, 1),
          );
          await shot('M04-$id-scrolled');
          if (addLabel != null) {
            final add = find.byTooltip(addLabel);
            expect(add.hitTestable(), findsOneWidget);
            if (id != 'vault') {
              await _tap(tester, add);
              expect(find.text(form!), findsOneWidget);
              await _tap(tester, find.text('取消'));
            }
          }
          position.jumpTo(0);
          expect(
            await _until(tester, () => opacity() > 0 && opacity() < 1),
            isTrue,
          );
          final exiting = opacity();
          await tester.pumpAndSettle();
          expect(opacity(), 0);
          if (addLabel != null) {
            expect(find.byTooltip(addLabel).hitTestable(), findsNothing);
          }
          await shot('M04-$id-returned');
          debugPrint(
            'QA_M04 $id offsets=74/76/0 dp; alpha in=$entering out=$exiting; centered title',
          );
          if (id == 'date') {
            await tester.fling(scrollable, const Offset(0, -350), 1600);
            await tester.pumpAndSettle();
            expect(position.pixels, greaterThan(76));
            expect(opacity(), 1);
            debugPrint('QA_M04 date fling reached ${position.pixels} dp');
          } else if (id == 'vault') {
            position.jumpTo(76);
            await tester.pumpAndSettle();
            await _tap(tester, find.byTooltip(addLabel!));
            expect(find.text(form!), findsOneWidget);
            await _tap(tester, find.text('取消'));
          } else if (id == 'settings' && subset == 'vault-settings') {
            position.jumpTo(position.maxScrollExtent);
            await tester.pumpAndSettle();
            final last = find.text('启动画面预览');
            final nav = find.byType(NavigationBar);
            expect(last.hitTestable(), findsOneWidget);
            expect(
              tester.getBottomRight(last).dy,
              lessThan(tester.getTopLeft(nav).dy),
            );
            await shot('S01-04-settings-last-row-short-viewport');
            await _tap(tester, _tab('物品'));
            expect(find.text('物品夹具 20'), findsOneWidget);
            expect(last, findsNothing);
            await _tap(tester, _tab('设置'));
            await _tap(tester, last);
            expect(find.text('Remember'), findsOneWidget);
            debugPrint(
              'QA_S01_04 last settings row above navigation and clickable; tab tap did not activate the row',
            );
          }
        }
      } finally {
        timeDilation = speed;
      }
    });
  }
}

Finder _tab(String label) => find.widgetWithText(NavigationDestination, label);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<bool> _until(
  WidgetTester tester,
  bool Function() predicate, {
  int frames = 45,
  int step = 16,
}) async {
  for (var frame = 0; frame < frames; frame++) {
    if (predicate()) return true;
    await tester.pump(Duration(milliseconds: step));
  }
  return predicate();
}
