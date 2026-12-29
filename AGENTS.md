# Project instructions

## Product and architecture rules

1. LBPay Lite is an Android-only, offline-first app for cheap 1 GB phones on weak data. Keep each release APK under 10 MB per ABI and cold start under 3 seconds.
2. Use this folder layout: `lib/core` (theme, tokens, formatters), `lib/data/local` (sqflite), `lib/data/remote` (API client), `lib/data/sync` (outbox and sync engine), `lib/data/repositories`, `lib/features/balance`, `lib/features/history`, `lib/features/pay_link`, `lib/features/pin`, `lib/widgets` (shared), `lib/app.dart`, and `lib/main.dart`.
3. Every screen reads only from the local database through repositories and Riverpod providers. Screens never call the network directly.
4. Every list screen supports ready, offline, empty, and error states. Offline with saved data shows the saved data plus an Offline pill; show the offline panel only when nothing has been saved yet.
5. Store money as integer XAF, never `double`. Store timestamps as UTC ISO strings.
6. Do not bundle fonts; use default Roboto. Do not use network images, animation libraries, or Google Fonts. Use icons only from `lucide_icons_flutter`.
7. Source all colors, text styles, and spacing from `lib/core/tokens.dart` and `lib/core/theme.dart`. Do not hard-code these values in widgets.
8. Make every tappable element at least 48x48 dp and give it a Semantics label. Support font scaling up to 130%.
9. Keep secrets out of the repo. Supply the API base URL and keys through `--dart-define`.
10. After each task, run `flutter analyze` and fix every warning.

## Project workflow rules

- The Flutter project already exists. Never run `flutter create` again.
- Never build an APK on this Windows machine; it has no Android SDK. Run only `flutter analyze` and `flutter test` locally, and use Codemagic as the only remote build and release service.
- Do not use GitHub Actions, Copilot, or Codespaces for project builds or implementation guidance. Keep existing GitHub workflow files unless the user asks to remove them.
- Do one prompt at a time. Finish each prompt with `flutter analyze` and `flutter test` green, commit the work, then stop and tell the user what to check at `http://localhost:8080` before taking the next prompt.
- Do not add packages beyond those explicitly requested by the user.
