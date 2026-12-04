import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/items/item_entries.dart';
import 'package:remember/items/item_expiry.dart';
import 'package:remember/items/item_expiry_dialog.dart';
import 'package:remember/items/item_photo_picker.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  if (const bool.fromEnvironment('REMEMBER_ITEM_PHOTO_ERRORS_ONLY')) {
    testWidgets('Android 照片拒绝、相机不可用与读取失败后可恢复', (tester) async {
      if (capture && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      final db = RememberDatabase(
        databaseName:
            'remember-qa-item-photo-errors-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final image = await _photo(Colors.green);
      var cameraRequests = 0;
      var galleryRequests = 0;
      await tester.pumpWidget(
        MainApp(
          dateEntries: db,
          items: db,
          timeZones: db,
          pickPhotos: (source) async {
            if (source == ItemPhotoSource.camera) {
              throw PlatformException(
                code: cameraRequests++ == 0
                    ? 'camera_access_denied'
                    : 'no_available_camera',
              );
            }
            if (galleryRequests++ == 0) {
              throw const FileSystemException('Fixture could not be read');
            }
            return [image];
          },
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(NavigationDestination, '物品'));
      await _tap(tester, find.byTooltip('添加物品'));
      const draft = '照片失败保留草稿';
      await tester.enterText(find.byType(TextFormField), draft);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final photo = find.byTooltip('移除照片 1');
      Future<void> pick(String choice) async {
        await _tap(tester, find.text('添加照片'));
        await _tap(
          tester,
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(choice),
          ),
        );
      }

      Future<void> check(String error) async {
        expect(find.text(error), findsOneWidget);
        expect(find.text(draft), findsOneWidget);
        expect(photo, findsNothing);
        expect(await db.readItems(), isEmpty);
      }

      await pick('拍照');
      await check('请允许相机权限后重试');
      if (capture && Platform.isAndroid) {
        final denied = find.text('请允许相机权限后重试');
        await tester.ensureVisible(denied);
        await tester.pumpAndSettle();
        await binding.takeScreenshot('I04-02-android-camera-permission-denied');
      }
      await pick('拍照');
      await check('相机不可用，可从相册选择照片');
      await pick('从相册选择');
      await check('无法读取照片，请重试');
      await pick('从相册选择');
      expect(photo, findsOneWidget);
      expect(find.text('无法读取照片，请重试'), findsNothing);
      await _tap(tester, find.text('保存物品'));
      final saved = (await db.readItems()).single;
      expect(saved.name, draft);
      expect((await db.readItemPhotos(saved.id)).single, image);
      debugPrint(
        'ITEM_PHOTO_ERRORS denial/unavailable/read failures retained draft; retry saved one photo',
      );
    });
    return;
  }
  const expiryOnly = bool.fromEnvironment('REMEMBER_ITEM_EXPIRY_PREVIEW_ONLY');
  if (!const bool.fromEnvironment('REMEMBER_ITEM_FORM_EDIT_ONLY')) {
    testWidgets('Android 到期预计实时更新，非法值和取消无提交', (tester) async {
      final now = DateTime.utc(2026, 12, 31);
      ExpiryEdit? result;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    result = await pickItemExpiry(context, today: now),
                child: const Text('打开到期设置'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('打开到期设置'));
      await _tap(tester, find.text('保质期推算'));
      final quantity = find.byType(TextFormField);
      final dropdown = find.byType(DropdownButtonFormField<ShelfLifeUnit>);
      final locale = MaterialLocalizations.of(tester.element(quantity));
      Finder preview(DateTime date) =>
          find.text('预计到期日 ${locale.formatFullDate(date)}');
      Future<void> change(String text) async {
        // Exercise the form's change event without an asynchronous IME handoff
        // from the dropdown route replacing the injected text.
        final field = tester.widget<TextField>(
          find.descendant(of: quantity, matching: find.byType(TextField)),
        );
        field.controller!.text = text;
        field.onChanged!(text);
        await tester.pumpAndSettle();
        expect(tester.widget<TextFormField>(quantity).controller?.text, text);
      }

      await change('2');
      expect(preview(DateTime.utc(2027, 1, 2)), findsOneWidget);
      await _tap(tester, dropdown);
      await _tap(tester, find.text('月').last);
      expect(preview(DateTime.utc(2027, 2, 28)), findsOneWidget);
      await _tap(tester, dropdown);
      await _tap(tester, find.text('年').last);
      expect(
        tester.state<FormFieldState<ShelfLifeUnit>>(dropdown).value,
        ShelfLifeUnit.years,
      );
      await change('1');
      expect(preview(DateTime.utc(2027, 12, 31)), findsOneWidget);
      await change('0');
      await _tap(tester, find.text('确认到期日'));
      expect(find.text('请输入正整数保质期'), findsOneWidget);
      expect(result, isNull);
      await change('9000');
      await _tap(tester, find.text('确认到期日'));
      expect(find.text('推算日期超出可录入范围'), findsOneWidget);
      expect(result, isNull);
      await change('2');
      await _tap(tester, find.text('取消'));
      expect(result, isNull);
      expect(find.byType(BottomSheet), findsNothing);
      debugPrint(
        'QA_I04_EXPIRY live preview: +2 days → 2027-01-02, +2 months → 2027-02-28, +1 year → 2027-12-31; zero/overflow/cancel did not submit',
      );
    });
  }
  if (expiryOnly) return;
  testWidgets('物品编辑照片横向滚动、购入日期以及失败恢复', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> shot(String name) async {
      if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
    }

    final db = RememberDatabase(
      databaseName:
          'remember-qa-item-form-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    addTearDown(db.close);
    final photos = [
      for (final color in [
        Colors.red,
        Colors.orange,
        Colors.green,
        Colors.blue,
        Colors.purple,
      ])
        await _photo(color),
    ];
    final now = DateTime.utc(2026, 1, 31);
    await db.addItem(
      ItemDraft(name: '物品编辑夹具', photos: photos.take(2).toList()),
    );
    final original = (await db.readItems()).single;
    final entries = _FailFirstUpdate(db);
    final photoRequests = <ItemPhotoSource>[];
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: entries,
        timeZones: db,
        now: () => now,
        pickPhotos: (source) async {
          photoRequests.add(source);
          return photos.skip(2).toList();
        },
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(NavigationDestination, '物品'));
    await _tap(tester, find.text(original.name));
    await _tap(tester, find.text('编辑'));
    expect(find.text('编辑物品'), findsOneWidget);
    final add = find.text('添加照片');
    final name = find.byType(TextFormField);
    final purchase = find.widgetWithText(ListTile, '购入日期');
    final expiry = find.widgetWithText(ListTile, '设置到期日');
    final save = find.widgetWithText(TextButton, '保存物品');
    final card = find.ancestor(
      of: add,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.foregroundPainter != null &&
            widget.child is Material,
      ),
    );
    expect(card, findsOneWidget);
    expect(tester.getTopLeft(add).dy, lessThan(tester.getTopLeft(name).dy));
    expect(
      tester.getTopLeft(purchase).dy,
      lessThan(tester.getTopLeft(expiry).dy),
    );
    expect(tester.widget<TextFormField>(name).controller?.text, original.name);
    await shot('I04-01-android-item-edit-initial');

    Finder sheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    await _tap(tester, add);
    await _tap(tester, sheet('取消'));
    expect(photoRequests, isEmpty);
    await _tap(tester, add);
    await _tap(tester, sheet('从相册选择'));
    expect(photoRequests, [ItemPhotoSource.gallery]);
    Finder thumbnail(int index) => find.byWidgetPredicate(
      (widget) => widget is Image && widget.semanticLabel == '照片 $index',
    );
    final horizontal = find.ancestor(
      of: thumbnail(1),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.right,
      ),
    );
    final strip = tester.state<ScrollableState>(horizontal).position;
    expect(strip.viewportDimension, greaterThan(96));
    expect(strip.maxScrollExtent, greaterThan(0));
    await tester.drag(horizontal, const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(strip.pixels, greaterThan(0));
    expect(thumbnail(5).hitTestable(), findsOneWidget);
    await shot('I04-03-android-item-photo-strip');
    strip.jumpTo(0);
    await tester.pumpAndSettle();
    final remove = find.byTooltip('移除照片 1');
    expect(tester.getSize(remove).shortestSide, greaterThanOrEqualTo(48));
    await _tap(tester, remove);
    expect(thumbnail(1), findsOneWidget);
    expect(thumbnail(5), findsNothing);
    expect(await db.readItemPhotos(original.id), photos.take(2).toList());

    String purchased() =>
        (tester.widget<ListTile>(purchase).subtitle as Text).data!;
    expect(purchased(), '未设置');
    await _tap(tester, purchase);
    await _tap(tester, sheet('取消'));
    expect(purchased(), '未设置');
    await _tap(tester, purchase);
    await _tap(tester, sheet('完成'));
    final date = MaterialLocalizations.of(
      tester.element(purchase),
    ).formatFullDate(now);
    expect(purchased(), date);
    await _tap(tester, find.byTooltip('清除购入日期'));
    expect(purchased(), '未设置');
    await _tap(tester, purchase);
    await _tap(tester, sheet('完成'));
    expect(purchased(), date);

    await tester.enterText(name, '   ');
    await _tap(tester, save);
    expect(find.text('请输入物品名称'), findsOneWidget);
    expect(entries.attempts, 0);
    await tester.enterText(name, '保留修改的草稿');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pump();
    expect(entries.attempts, 1);
    expect(tester.widget<TextButton>(save).onPressed, isNull);
    entries.releaseFailure.complete();
    expect(await _until(tester, find.text('保存失败，请重试')), isTrue);
    expect(tester.widget<TextFormField>(name).controller?.text, '保留修改的草稿');
    expect(purchased(), date);
    expect(thumbnail(1), findsOneWidget);
    expect((await db.readItems()).single.name, original.name);
    expect(await db.readItemPhotos(original.id), photos.take(2).toList());
    await tester.ensureVisible(find.text('保存失败，请重试'));
    await tester.pumpAndSettle();
    await shot('I04-04-android-item-edit-failed');

    await _tap(tester, save);
    expect(await _until(tester, find.text('物品详情')), isTrue);
    await tester.pumpAndSettle();
    expect(entries.attempts, 2);
    final saved = (await db.readItems()).single;
    expect(saved.name, '保留修改的草稿');
    expect(saved.purchasedOn, now);
    expect(await db.readItemPhotos(original.id), photos.skip(1).toList());

    await _tap(tester, find.text('编辑'));
    expect(tester.widget<TextFormField>(name).controller?.text, saved.name);
    await _tap(tester, find.byTooltip('移除照片 1'));
    await _tap(tester, find.byTooltip('清除购入日期'));
    await _tap(tester, find.text('取消'));
    expect(find.text('物品详情'), findsOneWidget);
    expect((await db.readItems()).single.purchasedOn, now);
    expect(await db.readItemPhotos(original.id), photos.skip(1).toList());
    debugPrint(
      'QA_I04 horizontal five-photo strip; cancel isolated; delayed write disabled submit; failure retained draft; retry committed four ordered photos and purchase date',
    );
  });
}

Future<Uint8List> _photo(Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawPaint(Paint()..color = color);
  final picture = recorder.endRecording();
  final image = await picture.toImage(32, 32);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(finder);
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<bool> _until(WidgetTester tester, Finder finder) async {
  for (var frame = 0; frame < 40 && finder.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return finder.evaluate().isNotEmpty;
}

class _FailFirstUpdate implements ManagedItemEntries {
  _FailFirstUpdate(this.db);

  final RememberDatabase db;
  final releaseFailure = Completer<void>();
  int attempts = 0;

  @override
  Future<void> updateItem(int id, ItemDraft item) async {
    attempts++;
    if (attempts == 1) {
      await releaseFailure.future;
      throw StateError('QA: first update rejected');
    }
    await db.updateItem(id, item);
  }

  @override
  Future<void> addItem(ItemDraft item) => db.addItem(item);
  @override
  Future<void> deleteItem(int id) => db.deleteItem(id);
  @override
  Future<Uint8List?> readItemCover(int id) => db.readItemCover(id);
  @override
  Future<List<Uint8List>> readItemPhotos(int itemId) =>
      db.readItemPhotos(itemId);
  @override
  Future<List<ItemEntry>> readItems() => db.readItems();
  @override
  Future<void> updateItemExpiry(int itemId, ItemExpiry? expiry) =>
      db.updateItemExpiry(itemId, expiry);
}
