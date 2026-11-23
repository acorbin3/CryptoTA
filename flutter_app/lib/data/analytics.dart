import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// Usage events and crash reports (Firebase Analytics + Crashlytics).
///
/// Everything here is a no-op until [init] succeeds, so the app (and its
/// tests) run the same with or without Firebase. Debug builds do not report
/// unless built with `--dart-define=ANALYTICS_DEBUG=true`.
///
/// Events carry what was chosen in the app (coin, period, indicator), never
/// anything about the person: no alert prices, no free text.
class Analytics {
  Analytics._();

  static const _debugOverride = bool.fromEnvironment('ANALYTICS_DEBUG');

  static FirebaseAnalytics? _analytics;
  static FirebaseCrashlytics? _crashlytics;

  static bool get enabled => _analytics != null;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final collect = !kDebugMode || _debugOverride;
      final analytics = FirebaseAnalytics.instance;
      final crashlytics = FirebaseCrashlytics.instance;
      await analytics.setAnalyticsCollectionEnabled(collect);
      await crashlytics.setCrashlyticsCollectionEnabled(collect);
      if (!collect) return;
      _analytics = analytics;
      _crashlytics = crashlytics;

      // Framework errors (layout overflow, build failures) are recorded but
      // the app carries on; uncaught async errors count as crashes.
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        previous?.call(details);
        crashlytics.recordFlutterError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };
    } catch (e) {
      debugPrint('Analytics disabled: $e');
    }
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
