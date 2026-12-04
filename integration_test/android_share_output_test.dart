import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/dates/date_share_page.dart';
import 'package:remember/dates/lunar_date.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const selectionOnly = bool.fromEnvironment('REMEMBER_SHARE_SELECTION_ONLY');
  if (const bool.fromEnvironment('REMEMBER_SHARE_EXPORT_ERRORS_ONLY')) {
    testWidgets('Android 分享取消、保存拒绝和失败提示均可恢复', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      var error = 'cancelled';
      final operations = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(DateSharePage.channel, (call) async {
        operations.add(call.method);
        throw PlatformException(code: error);
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(DateSharePage.channel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: rememberTheme(Brightness.light),
          home: DateSharePage(
            entry: DateEntry(
              title: '分享错误反馈夹具',
              targetDate: DateTime.utc(2026, 12, 8),
            ),
            today: DateTime.utc(2026, 12, 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> invoke(String action) async {
        final expected = operations.length + 1;
        await tester.tap(find.text(action));
        for (var i = 0; i < 70; i++) {
          if (operations.length == expected &&
              find.text('保存图片').evaluate().isNotEmpty) {
            break;
          }
          await tester.pump(const Duration(milliseconds: 45));
        }
        expect(operations, hasLength(expected));
        expect(find.text('图片已保存到相册'), findsNothing);
        final save = find.widgetWithText(FilledButton, '保存图片');
        expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      }

      await invoke('分享');
      expect(find.text('图片操作失败，请重试'), findsNothing);
      error = 'permission_denied';
      await invoke('保存图片');
      expect(find.text('没有相册写入权限，图片未保存'), findsOneWidget);
      if (capture && Platform.isAndroid) {
        await tester.pump(const Duration(milliseconds: 275));
        await tester.pumpAndSettle();
        await binding.takeScreenshot('X01-06-android-save-permission-denied');
      }
      dismissRememberToast(tester.element(find.text('分享卡片')));
      error = 'save_failed';
      await invoke('保存图片');
      expect(find.text('图片操作失败，请重试'), findsOneWidget);
      expect(operations, ['share', 'save', 'save']);
      debugPrint(
        'QA_SHARE_ERRORS: cancellation silent, denied and failure truthful, actions recover',
      );
    });
    return;
  }
  testWidgets(
    'Android 照片背景和长标题使用与预览一致的导出构图',
    skip: !const bool.fromEnvironment('REMEMBER_SHARE_NATIVE_PICKER'),
    (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      Future<void> shot(String name) async {
        if (capture && Platform.isAndroid) {
          await binding
              .takeScreenshot(name)
              .timeout(const Duration(seconds: 12));
        }
      }

      final lunar = LunarDate(year: 2020, month: 1, day: 15);
      final title = List.filled(4, '分享卡片长标题包含足够多的中文并保留末尾标记').join();
      final exports = <Uint8List>[];
      Completer<void>? hold;
      final channel = DateSharePage.channel;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'save');
        exports.add(call.arguments as Uint8List);
        await hold?.future;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        MaterialApp(
          theme: rememberTheme(Brightness.light),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: DateSharePage(
            entry: DateEntry.lunar(
              title: title,
              type: DateEntryType.birthday,
              originalDate: lunar,
            ),
            today: DateTime.utc(2026, 4, 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find
          .descendant(
            of: find.byType(FittedBox),
            matching: find.byType(RepaintBoundary),
          )
          .first;
      Finder filledBackground() => find.descendant(
        of: preview,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).image != null,
        ),
      );
      BoxDecoration backgroundColor() {
        final found = find.descendant(
          of: preview,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.key is ValueKey<(Color, Uint8List?)>,
          ),
        );
        return (tester.widget<DecoratedBox>(found).decoration as BoxDecoration);
      }

      void expectSelected(String label, bool selected) {
        final action = find.byWidgetPredicate(
          (widget) => widget is CircleAction && widget.label == label,
        );
        expect(tester.widget<CircleAction>(action).primary, selected);
        final semantics = find
            .ancestor(
              of: action,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Semantics && widget.properties.selected != null,
              ),
            )
            .first;
        expect(
          tester.widget<Semantics>(semantics).properties.selected,
          selected,
        );
      }

      for (final (label, color) in [
        ('白色', Colors.white),
        ('银灰', const Color(0xffc7c7cc)),
        ('炭黑', const Color(0xff27272a)),
        ('雾灰', const Color(0xffe6e6e8)),
      ]) {
        await _tap(tester, find.byTooltip(label));
        expect(backgroundColor().color, color);
        expect(
          find.descendant(
            of: find.byTooltip(label),
            matching: find.byIcon(Icons.check),
          ),
          findsOneWidget,
        );
      }
      await _tap(tester, find.byTooltip('自定义颜色'));
      final sliders = find.byType(Slider);
      expect(sliders, findsNWidgets(3));
      await tester.tapAt(
        tester.getTopLeft(sliders.first) + const Offset(42, 20),
      );
      await tester.pumpAndSettle();
      final expectedRed = tester.widget<Slider>(sliders.first).value;
      await _tap(tester, find.text('完成'));
      expect(backgroundColor().color!.r, closeTo(expectedRed, .004));
      expect(backgroundColor().color, isNot(const Color(0xffe6e6e8)));
      if (selectionOnly) {
        expectSelected('自定义颜色', true);
        expectSelected('选择背景图片', false);
        await shot('M21-custom-color-selected');
      }

      final previousSpeed = timeDilation;
      if (selectionOnly) timeDilation = 5;
      try {
        debugPrint('QA_SHARE_PHOTO_WAITING_FOR_PICKER');
        await tester.ensureVisible(find.byTooltip('选择背景图片'));
        await tester.tap(find.byTooltip('选择背景图片'));
        for (var i = 0; i < 360 && filledBackground().evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(filledBackground(), findsOneWidget);
        if (selectionOnly) {
          final fade = find
              .ancestor(
                of: filledBackground(),
                matching: find.byType(FadeTransition),
              )
              .first;
          double progress() =>
              tester.widget<FadeTransition>(fade).opacity.value;
          for (var i = 0; i < 5 && progress() == 0; i++) {
            await tester.pump(const Duration(milliseconds: 35));
          }
          final intermediate = progress();
          expect(intermediate, allOf(greaterThan(0), lessThan(1)));
          await shot('M21-photo-background-middle');
          await tester.pumpAndSettle();
          expectSelected('自定义颜色', false);
          expectSelected('选择背景图片', true);
          await shot('P09-android-photo-background-selected');
          final toolbar = find.text('保存图片');
          final originalY = tester.getCenter(toolbar).dy;
          final size = find.byType(RememberAnimatedSize).first;
          final square = tester.getSize(size).height;
          final story = find.text('9:16');
          await tester.ensureVisible(story);
          await tester.tap(story);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 160));
          final middleHeight = tester.getSize(size).height;
          expect(tester.getCenter(toolbar).dy, closeTo(originalY, .25));
          await shot('M21-photo-ratio-middle');
          await tester.pumpAndSettle();
          expect(
            middleHeight,
            allOf(greaterThan(square), lessThan(tester.getSize(size).height)),
          );
          expect(tester.getCenter(toolbar).dy, closeTo(originalY, .25));
          await _tap(tester, find.text('重置'));
          expectSelected('选择背景图片', false);
          expectSelected('自定义颜色', false);
          expect(backgroundColor().color, const Color(0xffe6e6e8));
          expect(tester.getSize(size).height, closeTo(square, .25));
          debugPrint(
            'QA_SHARE_PICKER_TRANSITIONS: photo opacity=$intermediate ratio height=$middleHeight',
          );
          return;
        }
      } finally {
        timeDilation = previousSpeed;
      }
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(tester.element(preview), alignment: 0);
      await tester.pumpAndSettle();
      await shot('X01-04-android-lunar-photo-square');

      final save = find.text('保存图片');
      for (final (ratio, height) in [
        ('1:1', 1080),
        ('4:5', 1350),
        ('9:16', 1920),
      ]) {
        await _tap(tester, find.text(ratio));
        final titleWidget = find.text(title);
        expect(titleWidget, findsOneWidget);
        final rich = find.descendant(
          of: titleWidget,
          matching: find.byType(RichText),
        );
        expect(
          tester.renderObject<RenderParagraph>(rich).didExceedMaxLines,
          isFalse,
        );
        expect(
          tester.getRect(preview).contains(tester.getRect(titleWidget).center),
          isTrue,
        );
        expect(find.text(lunar.label), findsOneWidget);
        final boundary = tester.renderObject<RenderRepaintBoundary>(preview);
        final rendered = await boundary.toImage(pixelRatio: 3);
        final bytes = await rendered.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(bytes, isNotNull);
        final expected = bytes!.buffer.asUint8List();
        rendered.dispose();
        final count = exports.length;
        if (height == 1080) hold = Completer<void>();
        await tester.tap(save);
        for (var i = 0; i < 70 && exports.length == count; i++) {
          await tester.pump(const Duration(milliseconds: 45));
        }
        expect(exports, hasLength(count + 1));
        if (height == 1080) {
          final busy = find.widgetWithText(FilledButton, '处理中…');
          expect(busy, findsOneWidget);
          expect(tester.widget<FilledButton>(busy).onPressed, isNull);
          expect(
            tester
                .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, '分享'),
                )
                .onPressed,
            isNull,
          );
          await tester.tap(busy, warnIfMissed: false);
          await tester.pump();
          expect(exports, hasLength(count + 1));
          hold!.complete();
          hold = null;
        }
        final encoded = exports.last;
        final codec = await ui.instantiateImageCodec(encoded);
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (1080, height));
        final exported = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(
          listEquals(expected, exported!.buffer.asUint8List()),
          isTrue,
          reason:
              'settled preview and export must have identical pixels at $ratio',
        );
        final photoPixel = 4 * (1080 * (height ~/ 2) + 15);
        expect(
          expected[photoPixel + 2],
          greaterThan(expected[photoPixel + 0] + 45),
        );
        image.dispose();
        codec.dispose();
        await tester.pumpAndSettle();
        dismissRememberToast(tester.element(find.text('分享卡片')));
        await tester.pumpAndSettle();
        if (height == 1920) {
          final file = File(
            '${Directory.systemTemp.path}/remember-qa-lunar-photo-1080x1920.png',
          );
          await file.writeAsBytes(encoded, flush: true);
          debugPrint('QA_SHARE_EXPORTED ${file.path}');
        }
      }
      await _tap(tester, find.text('重置'));
      expect(filledBackground(), findsNothing);
      expect(backgroundColor().color, const Color(0xffe6e6e8));
      expect(
        tester.renderObject<RenderRepaintBoundary>(preview).size,
        const Size(360, 360),
      );
      expect(find.text('记住每一个值得记住的日子'), findsOneWidget);
      debugPrint(
        'QA_SHARE_PHOTO: native image, long title and lunar detail; three exact pixel matches and busy guard',
      );
    },
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
