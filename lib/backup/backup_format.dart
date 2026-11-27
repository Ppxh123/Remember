import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sodium_libs/sodium_libs_sumo.dart';

const _version = 1;
const _chunkSize = 64 * 1024;

Future<void> writeBackupFile({
  required File file,
  required String passphrase,
  required Map<String, Object?> records,
  required Stream<Uint8List> photos,
}) async {
  if (passphrase.trim().isEmpty) throw ArgumentError('Empty backup passphrase');
  final sodium = await SodiumSumoInit.init();
  final salt = sodium.randombytes.buf(16);
  final key = await _deriveKey(sodium, passphrase, salt);
  try {
    final output = await file.open(mode: FileMode.write);
    try {
      await output.writeFrom(ascii.encode('REMEMBER'));
      await output.writeByte(_version);
      await output.writeFrom(salt);
      final cipher = sodium.crypto.secretStream.createPushChunked(
        key: key,
        chunkSize: _chunkSize,
      );
      await for (final chunk in _plaintext(records, photos).transform(cipher)) {
        await output.writeFrom(chunk);
      }
      await output.flush();
    } finally {
      await output.close();
    }
  } finally {
    key.dispose();
  }
}

Future<SecureKey> _deriveKey(
  SodiumSumo sodium,
  String passphrase,
  Uint8List salt,
) => sodium.runIsolated((worker, _, _) {
  final password = Int8List.fromList(utf8.encode(passphrase));
  try {
    return worker.crypto.pwhash(
      outLen: 32,
      password: password,
      salt: salt,
      opsLimit: 2,
      memLimit: 64 * 1024 * 1024,
      alg: CryptoPwhashAlgorithm.argon2id13,
    );
  } finally {
    password.fillRange(0, password.length, 0);
  }
});

Stream<List<int>> _plaintext(
  Map<String, Object?> records,
  Stream<Uint8List> photos,
) async* {
  final json = utf8.encode(jsonEncode(records));
  if (json.length > 0xffffffff) {
    throw const FormatException('Backup metadata too large');
  }
  final length = ByteData(4)..setUint32(0, json.length);
  yield length.buffer.asUint8List();
  yield json;
  yield* photos;
}
