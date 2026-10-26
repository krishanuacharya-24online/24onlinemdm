import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class IdentityStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SecureIdentityStore implements IdentityStore {
  final FlutterSecureStorage storage;
  const SecureIdentityStore([this.storage = const FlutterSecureStorage()]);
  @override
  Future<String?> read() => storage.read(key: 'devicetrust.identity.v1');
  @override
  Future<void> write(String value) =>
      storage.write(key: 'devicetrust.identity.v1', value: value);
  @override
  Future<void> clear() => storage.delete(key: 'devicetrust.identity.v1');
}

class DeviceIdentity {
  final SimpleKeyPair key;
  final String spki, fingerprint;
  DeviceIdentity(this.key, this.spki, this.fingerprint);
  static Future<DeviceIdentity> generate() async =>
      fromKey(await Ed25519().newKeyPair());
  static Future<DeviceIdentity> fromSeed(String seed) async =>
      fromKey(await Ed25519().newKeyPairFromSeed(base64Decode(seed)));
  static Future<DeviceIdentity> fromKey(SimpleKeyPair key) async {
    final public = await key.extractPublicKey();
    final bytes = [
      ...[
        0x30,
        0x2a,
        0x30,
        0x05,
        0x06,
        0x03,
        0x2b,
        0x65,
        0x70,
        0x03,
        0x21,
        0x00,
      ],
      ...public.bytes,
    ];
    final hash = await Sha256().hash(bytes);
    return DeviceIdentity(
      key,
      base64Encode(bytes),
      hash.bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join(),
    );
  }

  Future<String> seed() async =>
      base64Encode(await key.extractPrivateKeyBytes());
  Future<String> sign(String message) async => base64Encode(
    (await Ed25519().sign(utf8.encode(message), keyPair: key)).bytes,
  );
}
