abstract final class AppConfig {
  // Defaults track pubspec.yaml. Codemagic can override these at build time.
  static const version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );
  static const buildNumber = String.fromEnvironment(
    'APP_BUILD',
    defaultValue: '1',
  );
  static const supportWhatsApp = String.fromEnvironment('SUPPORT_WHATSAPP');
}
