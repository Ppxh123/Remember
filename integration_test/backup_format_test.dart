import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/backup/backup_format.dart';
import 'package:sodium_libs/sodium_libs_sumo.dart';

const fixture = {
  'dates': [
    {'id': 1, 'type': 'birthday', 'lunar_month': -4, 'lunar_day': 9},
  ],
  'items': [
    {'id': 2, 'name': 'SyntheticItem', 'shelf_life_unit': 'months'},
  ],
  'photos': [
    {'item_id': 2, 'photo_index': 0, 'length': 300000},
  ],
  'credentials': [
    {
      'service': 'SyntheticService',
      'account': 'SyntheticAccount',
      'password': 'SyntheticSecret',
    },
  ],
};
const passphrase = '离线备份口令-26';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('备份含原始农历与照片字节，拒绝错误口令、篡改和截断', (_) async {
    final directory = Directory.systemTemp.createTempSync(
      'remember-backup-test-',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/fixture.remember');
    final photo = Uint8List.fromList(
      List.generate(300000, (index) => index % 251),
    );
    await writeBackupFile(
      file: file,
      passphrase: passphrase,
      records: fixture,
      photos: Stream.fromIterable([
        Uint8List.sublistView(photo, 0, 256 * 1024),
        Uint8List.sublistView(photo, 256 * 1024),
      ]),
    );

    final encrypted = await file.readAsBytes();
    expect(utf8.decode(encrypted.sublist(0, 8)), 'REMEMBER');
    expect(encrypted[8], 1);
    expect(latin1.decode(encrypted), isNot(contains('SyntheticSecret')));
    final decoded = await decryptFixture(encrypted, passphrase);
    final recordLength = ByteData.sublistView(decoded).getUint32(0);
    final photoOffset = 4 + recordLength;
    expect(jsonDecode(utf8.decode(decoded.sublist(4, photoOffset))), fixture);
    expect(decoded.sublist(photoOffset), photo);

    await verifyBackupFile(
      file: file,
      passphrase: passphrase,
      read: (records, reader) async {
        expect(records, fixture);
        expect(await reader.read(photo.length), photo);
      },
    );
    Future<void> verify(String password) => verifyBackupFile(
      file: file,
      passphrase: password,
      read: (_, reader) async => reader.read(photo.length),
    );
    await expectLater(verify('另一个口令'), throwsFormatException);
    await file.writeAsBytes([...encrypted, 0]);
    await expectLater(verify(passphrase), throwsFormatException);
    await file.writeAsBytes(encrypted.sublist(0, encrypted.length - 20));
    await expectLater(verify(passphrase), throwsFormatException);
    final alteredBlock = Uint8List.fromList(encrypted);
    alteredBlock[90] ^= 1;
    await file.writeAsBytes(alteredBlock);
    await expectLater(verify(passphrase), throwsFormatException);
    await file.writeAsBytes(encrypted..[8] = 2);
    await expectLater(
      verify(passphrase),
      throwsA(isA<UnsupportedBackupVersion>()),
    );
    encrypted[8] = 1;

    await expectLater(decryptFixture(encrypted, '另一个口令'), throwsA(anything));
    final corrupted = Uint8List.fromList(encrypted);
    corrupted[corrupted.length - 3] ^= 1;
    await expectLater(decryptFixture(corrupted, passphrase), throwsA(anything));
    await expectLater(
      decryptFixture(
        Uint8List.sublistView(encrypted, 0, encrypted.length - 20),
        passphrase,
      ),
      throwsA(anything),
    );
  });
}

Future<Uint8List> decryptFixture(Uint8List bytes, String passphrase) async {
  final sodium = await SodiumSumoInit.init();
  final stream = sodium.crypto.secretStream;
  final key = sodium.crypto.pwhash(
    outLen: 32,
    password: Int8List.fromList(utf8.encode(passphrase)),
    salt: Uint8List.sublistView(bytes, 9, 25),
    opsLimit: 2,
    memLimit: 64 * 1024 * 1024,
    alg: CryptoPwhashAlgorithm.argon2id13,
  );
  try {
    final plaintext = BytesBuilder(copy: false);
    await for (final chunk in Stream<List<int>>.value(
      Uint8List.sublistView(bytes, 25),
    ).transform(stream.createPullChunked(key: key, chunkSize: 64 * 1024))) {
      plaintext.add(chunk);
    }
    return plaintext.takeBytes();
  } finally {
    key.dispose();
  }
}
