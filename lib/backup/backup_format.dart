import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sodium_libs/sodium_libs_sumo.dart';

const _version = 1;
const _chunkSize = 64 * 1024;
const _magic = 'REMEMBER';
const _prefixLength = 25;

final class UnsupportedBackupVersion implements Exception {
  const UnsupportedBackupVersion();
}

Future<T> verifyBackupFile<T>({
  required File file,
  required String passphrase,
  required Future<T> Function(Map<String, Object?> records, BackupBytes reader)
  read,
}) async {
  final input = await file.open();
  final Uint8List prefix;
  try {
    prefix = await input.read(_prefixLength);
  } finally {
    await input.close();
  }
  if (prefix.length != _prefixLength ||
      latin1.decode(prefix.sublist(0, 8)) != _magic) {
    throw const FormatException('Invalid backup header');
  }
  if (prefix[8] != _version) throw const UnsupportedBackupVersion();
  final sodium = await SodiumSumoInit.init();
  final key = await _deriveKey(sodium, passphrase, prefix.sublist(9));
  final reader = BackupBytes._(
    file
        .openRead(_prefixLength)
        .transform(
          sodium.crypto.secretStream.createPullChunked(
            key: key,
            chunkSize: _chunkSize,
          ),
        ),
  );
  try {
    final length = ByteData.sublistView(await reader.read(4)).getUint32(0);
    if (length > await file.length()) {
      throw const FormatException('Invalid backup metadata length');
    }
    final metadata = await reader.read(length);
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(metadata));
    } finally {
      metadata.fillRange(0, metadata.length, 0);
    }
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Expected backup metadata');
    }
    final result = await read(decoded, reader);
    await reader._verifyEnd();
    return result;
  } finally {
    try {
      await reader._chunks.cancel();
    } finally {
      key.dispose();
    }
  }
}

final class BackupBytes {
  BackupBytes._(Stream<List<int>> bytes) : _chunks = StreamIterator(bytes);

  final StreamIterator<List<int>> _chunks;
  List<int> _current = const [];
  int _offset = 0;

  Future<Uint8List> read(int length) async {
    final output = BytesBuilder();
    while (output.length < length) {
      if (!await _hasBytes()) {
        throw const FormatException('Incomplete backup payload');
      }
      final remaining = length - output.length;
      final end = (_offset + remaining).clamp(_offset, _current.length);
      output.add(_current.sublist(_offset, end));
      _offset = end;
    }
    return output.takeBytes();
  }

  Future<void> _verifyEnd() async {
    if (await _hasBytes()) {
      throw const FormatException('Unexpected backup payload');
    }
  }

  Future<bool> _hasBytes() async {
    while (_offset == _current.length) {
      final bool next;
      try {
        next = await _chunks.moveNext();
      } on FileSystemException {
        rethrow;
      } catch (_) {
        throw const FormatException('Backup authentication failed');
      }
      if (!next) return false;
      _current = _chunks.current;
      _offset = 0;
    }
    return true;
  }
}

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
      await output.writeFrom(ascii.encode(_magic));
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
