/// Keep in sync with `version:` in pubspec.yaml (the part before the +).
const String kAppVersion = '1.1.0';

/// Safe fallbacks used when Remote Config is unreachable.
const String kDefaultAiModel = 'gemini-3.5-flash-lite';
const String kDefaultAiProvider = 'firebase';

/// Injected at build time (GitHub Secrets -> --dart-define). Empty = logging off.
const String kSheetWebhookUrl = String.fromEnvironment('SHEET_WEBHOOK_URL', defaultValue: '');
const String kSheetSecret = String.fromEnvironment('SHEET_SECRET', defaultValue: '');

/// Use the App Check debug provider in a release APK (for testing only).
const bool kAppCheckDebug = bool.fromEnvironment('APPCHECK_DEBUG', defaultValue: false);
