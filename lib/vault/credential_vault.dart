import 'dart:convert';

import 'package:flutter/services.dart';

typedef Credential = ({String service, String account, String password});

abstract interface class CredentialCiphertextStore {
  Future<List<Uint8List>> readCredentialCiphertexts();
  Future<void> addCredentialCiphertext(Uint8List ciphertext);
}

enum VaultIssue { noDeviceLock, cancelled, unavailable }

final class VaultException implements Exception {
  const VaultException(this.issue);

  final VaultIssue issue;
}

final class CredentialVault {
  const CredentialVault(this.store);

  static const channel = MethodChannel('io.github.ppxh123.remember/vault');
  final CredentialCiphertextStore store;

  Future<VaultSession> unlock({String reason = '验证身份以打开凭据保险箱'}) async {
    try {
      final id = await channel.invokeMethod<int>('unlock', reason);
      if (id != null) return VaultSession._(id, store);
    } on PlatformException catch (error) {
      throw VaultException(switch (error.code) {
        'no_device_lock' => VaultIssue.noDeviceLock,
        'cancelled' => VaultIssue.cancelled,
        _ => VaultIssue.unavailable,
      });
    }
    throw const VaultException(VaultIssue.unavailable);
  }
}

final class VaultSession {
  VaultSession._(this._id, this._store);

  final int _id;
  final CredentialCiphertextStore _store;
  bool _locked = false;

  Future<List<Credential>> read({Iterable<Uint8List>? ciphertexts}) async {
    final credentials = <Credential>[];
    for (final ciphertext
        in ciphertexts ?? await _store.readCredentialCiphertexts()) {
      // Platform channel buffers can be read-only. Only clear the local copy.
      final plaintext = Uint8List.fromList(
        await _transform('decrypt', ciphertext),
      );
      try {
        final fields = jsonDecode(utf8.decode(plaintext)) as List<Object?>;
        credentials.add((
          service: fields[0] as String,
          account: fields[1] as String,
          password: fields[2] as String,
        ));
      } finally {
        plaintext.fillRange(0, plaintext.length, 0);
      }
    }
    _requireUnlocked();
    return credentials;
  }

  Future<void> add(Credential credential) async {
    final ciphertext = await encrypt(credential);
    _requireUnlocked();
    await _store.addCredentialCiphertext(ciphertext);
  }

  Future<Uint8List> encrypt(Credential credential) async {
    final plaintext = Uint8List.fromList(
      utf8.encode(
        jsonEncode([
          credential.service,
          credential.account,
          credential.password,
        ]),
      ),
    );
    try {
      return await _transform('encrypt', plaintext);
    } finally {
      plaintext.fillRange(0, plaintext.length, 0);
    }
  }

  Future<Uint8List> _transform(String operation, Uint8List bytes) async {
    _requireUnlocked();
    final result = await CredentialVault.channel.invokeMethod<Uint8List>(
      operation,
      {'session': _id, 'bytes': bytes},
    );
    _requireUnlocked();
    return result ?? (throw const VaultException(VaultIssue.unavailable));
  }

  void _requireUnlocked() {
    if (_locked) throw const VaultException(VaultIssue.cancelled);
  }

  Future<void> lock() async {
    if (_locked) return;
    _locked = true;
    await CredentialVault.channel.invokeMethod<void>('lock', _id);
  }

  Future<void> confirmRedactedFrame() =>
      CredentialVault.channel.invokeMethod<void>('redacted', _id);
}
