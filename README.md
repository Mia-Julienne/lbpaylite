# LBPay Lite

An offline-first mobile wallet experience designed for low-cost Android phones and weak data connections.

## Squad

Liteapp

## Run the app

Install Flutter 3.29.3, then from the repository root run:

```sh
flutter pub get
flutter run -d web-server --web-port 8080 -t lib/main_web.dart
```

The app and Codemagic Android workflows use Flutter 3.29.3 (Dart 3.7.2).

Open <http://localhost:8080> for the browser preview. Run the test suite with:

```sh
flutter test
```

## Size log

| Date | ABI | Release APK size |
| --- | --- | --- |
| 2026-12-29 | armeabi-v7a | Pending GitHub Actions build |
| 2026-12-29 | arm64-v8a | Pending GitHub Actions build |

No APK size is available yet. Record the per-ABI sizes after the Codemagic Android release workflow completes.
