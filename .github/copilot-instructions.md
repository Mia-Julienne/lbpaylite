# LBPay Lite project rules

1. LBPay Lite is an Android-only, offline-first app for cheap 1 GB phones on weak data. Release APK must stay under 10 MB per ABI. Cold start under 3 seconds.
2. Folder layout: `lib/core` (theme, tokens, formatters), `lib/data/local` (sqflite), `lib/data/remote` (API client), `lib/data/sync` (outbox + sync engine), `lib/data/repositories`, `lib/features/balance`, `lib/features/history`, `lib/features/pay_link`, `lib/features/pin`, `lib/widgets` (shared), `lib/app.dart`, `lib/main.dart`.
3. Every screen reads only from the local database through repositories and Riverpod providers. Screens never call the network directly.
4. Every list screen supports four states: ready, offline, empty, error. Offline with saved data shows the saved data plus the Offline pill; the offline panel is for when nothing has been saved yet.
5. Money is stored as integer XAF (never `double`). Timestamps are stored as UTC ISO strings.
6. No bundled fonts (use default Roboto), no network images, no animation libraries, no Google Fonts package. Icons only from `lucide_icons_flutter`.
7. All colors, text styles, and spacing come from `lib/core/tokens.dart` and `theme.dart`. No hard-coded values in widgets.
8. Every tappable element is at least 48x48 dp and has a Semantics label. Support font scaling up to 130%.
9. No secrets in the repo. API base URL and keys come from `--dart-define`.
10. After each task, run `flutter analyze` and fix every warning.

## Local task rules

- The Flutter project already exists; never run `flutter create`.
- Do not build APKs on the Windows machine. Run `flutter analyze` and `flutter test` locally; treat GitHub Actions as the Android build.
- Add no package unless the user explicitly requests it.
- Complete one prompt at a time, ensure analyze and tests pass, commit, then stop and tell the user what to check in the browser at `http://localhost:8080` before starting another prompt.
