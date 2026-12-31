import 'dart:io' show Platform;

/// Build-time and runtime environment switches for the Settle app.
class AppEnv {
  static const bool demoBuild = bool.fromEnvironment('DEMO', defaultValue: false);
  static const String _apiBaseOverride =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  /// True while running under `flutter test`.
  static bool get isTest {
    try {
      return Platform.environment['FLUTTER_TEST'] == 'true' ||
          Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  /// Tests and DEMO builds keep the bundled design sample data.
  static bool get isDemoOrTest => demoBuild || isTest;

  /// Test-only override so integration tests can exercise real backend paths.
  static bool? forceBackend;

  /// The backend is only called in a real (non-test, non-demo) run.
  static bool get backendEnabled =>
      forceBackend ?? (!demoBuild && !isTest);

  /// API base URL. Override with `--dart-define=API_BASE_URL=http://host:8001/api/v1`.
  static String get apiBaseUrl {
    if (_apiBaseOverride.isNotEmpty) return _apiBaseOverride;
    try {
      if (Platform.isAndroid) return 'http://10.0.2.2:8001/api/v1';
    } catch (_) {}
    return 'http://127.0.0.1:8001/api/v1';
  }
}
