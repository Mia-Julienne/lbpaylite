import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('globalThis.crypto.subtle')
external _CryptoSubtle get _cryptoSubtle;

@JS()
extension type _CryptoSubtle(JSObject _) implements JSObject {
  external JSPromise<JSAny?> importKey(
    JSString format,
    JSAny keyData,
    JSAny algorithm,
    JSBoolean extractable,
    JSArray<JSString> keyUsages,
  );

  external JSPromise<JSAny?> deriveBits(
    JSAny algorithm,
    JSAny baseKey,
    int length,
  );
}

Future<List<int>> derive(String pin, List<int> salt, int iterations) async {
  final key = await _cryptoSubtle
      .importKey(
        'raw'.toJS,
        Uint8List.fromList(utf8.encode(pin)).toJS,
        'PBKDF2'.toJS,
        false.toJS,
        <JSString>['deriveBits'.toJS].toJS,
      )
      .toDart;
  if (key == null) throw StateError('Web Crypto did not create a PIN key.');

  final bits = await _cryptoSubtle
      .deriveBits(
        <String, Object>{
          'name': 'PBKDF2',
          'salt': Uint8List.fromList(salt),
          'iterations': iterations,
          'hash': 'SHA-256',
        }.jsify()!,
        key,
        256,
      )
      .toDart;
  if (bits == null || !bits.isA<JSArrayBuffer>()) {
    throw StateError('Web Crypto did not derive a PIN verifier.');
  }
  return (bits as JSArrayBuffer).toDart.asUint8List();
}
