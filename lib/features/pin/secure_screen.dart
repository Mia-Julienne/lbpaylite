import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter/services.dart';

const secureScreenEnabled = bool.fromEnvironment(
  'SECURE_SCREEN',
  defaultValue: kReleaseMode,
);

void configureSecureScreen() {
  if (kIsWeb) return;
  unawaited(
    const MethodChannel('cm.loopingbinary.lbpay_lite/secure_screen')
        .invokeMethod<void>('setSecure', secureScreenEnabled)
        .catchError((Object _) {}),
  );
}
