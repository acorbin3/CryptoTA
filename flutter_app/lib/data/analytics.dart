import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_options.dart';

/// Usage events and crash reports (Firebase Analytics + Crashlytics).
///
/// Everything here is a no-op until [init] succeeds, so the app (and its
/// tests) run the same with or without Firebase. Debug builds do not report
/// unless built with `--dart-define=ANALYTICS_DEBUG=true`, and nothing is
/// reported once the user turns "Share usage statistics" off.
///
/// Events carry what was chosen in the app (coin, period, indicator), never
/// anything about the person: no alert prices, no free text.
class Analytics {
  Analytics._();

  static const _debugOverride = bool.fromEnvironment('ANALYTICS_DEBUG');

  /// Preference key for the user's choice in the More menu.
  static const _prefKey = 'share_usage_statistics';

  // Set once Firebase has started, whether or not reporting is on.
  static FirebaseAnalytics? _firebaseAnalytics;
  static FirebaseCrashlytics? _firebaseCrashlytics;

  // Non-null only while reporting is on.
  static FirebaseAnalytics? _analytics;
  static FirebaseCrashlytics? _crashlytics;

  /// False in builds that never report (debug builds, or Firebase missing).
  static bool _canCollect = false;

  /// The user's choice: usage statistics and crash reports are sent unless
  /// they turn this off.
  static bool userEnabled = true;

  static bool get enabled => _analytics != null;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      userEnabled = prefs.getBool(_prefKey) ?? true;
    } catch (e) {
      debugPrint('Analytics preference unreadable: $e');
    }
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      _firebaseAnalytics = FirebaseAnalytics.instance;
      _firebaseCrashlytics = FirebaseCrashlytics.instance;
      _canCollect = !kDebugMode || _debugOverride;
      await _apply();

      // Framework errors (layout overflow, build failures) are recorded but
      // the app carries on; uncaught async errors count as crashes. Both go
      // nowhere while reporting is off.
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        previous?.call(details);
        _crashlytics?.recordFlutterError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        _crashlytics?.recordError(error, stack, fatal: true);
        return true;
      };
    } catch (e) {
      debugPrint('Analytics disabled: $e');
    }
  }

  /// Turns usage statistics and crash reports on or off and remembers it.
  static Future<void> setUserEnabled(bool value) async {
    userEnabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, value);
      await _apply();
    } catch (e) {
      debugPrint('Analytics preference not applied: $e');
    }
  }

  static Future<void> _apply() async {
    final analytics = _firebaseAnalytics;
    final crashlytics = _firebaseCrashlytics;
    if (analytics == null || crashlytics == null) return;
    final collect = _canCollect && userEnabled;
    _analytics = collect ? analytics : null;
    _crashlytics = collect ? crashlytics : null;
    await analytics.setAnalyticsCollectionEnabled(collect);
    await crashlytics.setCrashlyticsCollectionEnabled(collect);
    // Reports already saved on the device must not go out after an opt-out.
    if (!collect) await crashlytics.deleteUnsentReports();
  }

  /// Logs [name] with string/number [params]. Never throws.
  static void log(String name, [Map<String, Object>? params]) {
    final analytics = _analytics;
    if (analytics == null) return;
    analytics.logEvent(name: name, parameters: params).catchError((Object e) {
      debugPrint('Analytics event $name failed: $e');
    });
  }

  static void screen(String name) {
    final analytics = _analytics;
    if (analytics == null) return;
    analytics.logScreenView(screenName: name).catchError((Object e) {
      debugPrint('Analytics screen $name failed: $e');
    });
  }

  /// Reports a handled problem worth knowing about.
  static void error(Object error, StackTrace? stack, {String? reason}) {
    _crashlytics?.recordError(error, stack, reason: reason);
  }
}
