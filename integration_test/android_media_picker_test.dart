import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/dates/date_share_page.dart';
import 'package:remember/items/item_photo_picker.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  if (const bool.fromEnvironment('REMEMBER_NATIVE_SHARE_PRUNE_ONLY')) {
    testWidgets('Android 分享时清理过期 PNG 并保留近期文件', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Android 分享缓存验收'))),
      );
      final directory = Directory(
        '${Directory.systemTemp.parent.path}/cache/date_shares',
      );
      await directory.create(recursive: true);
      final nonce = DateTime.now().microsecondsSinceEpoch;
      final expired = File('${directory.path}/Remember-qa-expired-$nonce.png');
      final recent = File('${directory.path}/Remember-qa-recent-$nonce.png');
      await expired.writeAsBytes([1, 2, 3]);
      await expired.setLastModified(
        DateTime.now().subtract(const Duration(days: 2)),
      );
      await recent.writeAsBytes([4, 5, 6]);
      addTearDown(() async {
        if (await expired.exists()) await expired.delete();
        if (await recent.exists()) await recent.delete();
      });
      final before = await directory.list().map((file) => file.path).toSet();
      await _openShareFixture();
      expect(await expired.exists(), isFalse);
      expect(await recent.readAsBytes(), [4, 5, 6]);
      final after = await directory.list().map((file) => file.path).toSet();
      final prepared = File(after.difference(before).single);
      final codec = await ui.instantiateImageCodec(
        await prepared.readAsBytes(),
      );
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (64, 64));
      image.dispose();
      codec.dispose();
      debugPrint(
        'QA_SHARE_PRUNE: native sharing removed expired fixture, retained recent fixture and produced a valid PNG',
      );
    });
    return;
  }

  if (const bool.fromEnvironment('REMEMBER_NATIVE_SHARE_RECEIVER')) {
    testWidgets('Android 分享接收端和原生异常', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Android 分享接收端验收'))),
      );
      await expectLater(
        DateSharePage.channel.invokeMethod<void>('share', Uint8List(0)),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'image_unavailable',
          ),
        ),
      );
      debugPrint('REMEMBER_SHARE_INVALID_PAYLOAD_REJECTED');
      await _openShareFixture();
      await tester.pump(const Duration(seconds: 30));
    });
    return;
  }

  testWidgets(
    'Android 相册多选、拍照及系统分享',
    skip: !const bool.fromEnvironment('REMEMBER_NATIVE_MEDIA_PICKER'),
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Android 原生媒体验收'))),
      );

      debugPrint('REMEMBER_MEDIA_GALLERY_CANCEL');
      expect(await pickItemPhotos(ItemPhotoSource.gallery), isEmpty);
      debugPrint('REMEMBER_MEDIA_GALLERY_MULTISELECT');
      final selected = await pickItemPhotos(ItemPhotoSource.gallery);
      expect(selected, hasLength(2));
      for (final bytes in selected) {
        final image = await ui.instantiateImageCodec(bytes);
        image.dispose();
      }
      debugPrint('REMEMBER_MEDIA_CAMERA_CANCEL');
      expect(await pickItemPhotos(ItemPhotoSource.camera), isEmpty);
      debugPrint('REMEMBER_MEDIA_CAMERA_CAPTURE');
      final captured = await pickItemPhotos(ItemPhotoSource.camera);
      expect(captured, hasLength(1));
      final codec = await ui.instantiateImageCodec(captured.single);
      codec.dispose();

      await _openShareFixture();
      await tester.pump(const Duration(seconds: 25));
    },
  );
}

Future<void> _openShareFixture() async {
  debugPrint('REMEMBER_MEDIA_SHARE_OPEN');
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xff6a82a2), BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(64, 64);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  expect(png, isNotNull);
  await DateSharePage.channel.invokeMethod<void>(
    'share',
    png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
  );
  debugPrint('REMEMBER_MEDIA_SHARE_LAUNCHED');
}
