import 'dart:convert';

// crypto is already present through uuid in this project's dependency graph.
// ignore: depend_on_referenced_packages
import 'package:crypto/crypto.dart';

Future<List<int>> derive(String pin, List<int> salt, int iterations) async {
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
