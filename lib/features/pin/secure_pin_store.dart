import 'dart:convert';
import 'dart:math';

// crypto is already present through uuid in this project's dependency graph.
// No additional Flutter package is needed for the local PIN verifier.
// ignore: depend_on_referenced_packages
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SecurePreferences {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecurePreferences implements SecurePreferences {
  const FlutterSecurePreferences(this.storage);

  final FlutterSecureStorage storage;

  @override
  Future<String?> read(String key) => storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

final securePreferencesProvider = Provider<SecurePreferences>(
  (ref) => FlutterSecurePreferences(const FlutterSecureStorage()),
);

final localPinStoreProvider = Provider<LocalPinStore>(
  (ref) => LocalPinStore(ref.watch(securePreferencesProvider)),
);

const _verifierKey = 'local_pin_verifier';

class LocalPinStore {
  const LocalPinStore(this.preferences);

  final SecurePreferences preferences;

  Future<bool> get hasPin async => await preferences.read(_verifierKey) != null;

  Future<void> savePin(String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw ArgumentError.value(pin.length, 'pin', 'PIN must be 4 digits.');
    }
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final derived = _pbkdf2(pin, salt, AppPinHash.iterations);
    final encoded = [
      'pbkdf2-sha256',
      '${AppPinHash.iterations}',
      base64UrlEncode(salt),
      base64UrlEncode(derived),
    ].join(r'$');
    await preferences.write(_verifierKey, encoded);
  }

  Future<bool> verify(String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) return false;
    final encoded = await preferences.read(_verifierKey);
    if (encoded == null) return false;
    final parts = encoded.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2-sha256') return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1 || iterations > 500000) {
      return false;
    }
    try {
      final salt = base64Url.decode(base64Url.normalize(parts[2]));
      final expected = base64Url.decode(base64Url.normalize(parts[3]));
      final actual = _pbkdf2(pin, salt, iterations);
      if (expected.length != actual.length) return false;
      var difference = 0;
      for (var index = 0; index < expected.length; index++) {
        difference |= expected[index] ^ actual[index];
      }
      return difference == 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> clear() => preferences.delete(_verifierKey);
}

abstract final class AppPinHash {
  static const iterations = 60000;
}

List<int> _pbkdf2(String pin, List<int> salt, int iterations) {
  final hmac = Hmac(sha256, utf8.encode(pin));
  final block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final output = List<int>.from(block);
  var current = block;
  for (var iteration = 1; iteration < iterations; iteration++) {
    current = hmac.convert(current).bytes;
    for (var byte = 0; byte < output.length; byte++) {
      output[byte] ^= current[byte];
    }
  }
  return output;
}
