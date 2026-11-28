import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'api.dart';
import 'models.dart';

const alertTaskName = 'com.backflippedstudios.cryptota.price_alert_check';
const marketRefreshTaskName = 'com.backflippedstudios.cryptota.market_refresh';
const _alertsKey = 'price_alerts';

class PriceAlertStore {
  static Future<List<PriceAlert>> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final json = prefs.getString(_alertsKey);
    if (json == null) return [];
    return parseAlerts(json);
  }

  /// Reads saved alerts, skipping any entry that cannot be read. One damaged
  /// entry must not cost the user every other alert.
  static List<PriceAlert> parseAlerts(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      return [];
    }
    if (decoded is! List) return [];
    final out = <PriceAlert>[];
    for (final e in decoded) {
      try {
        final alert = PriceAlert.fromJson((e as Map).cast<String, dynamic>());
        if (alert.threshold.isFinite && alert.threshold > 0) out.add(alert);
      } catch (_) {}
    }
    return out;
  }

  static bool same(PriceAlert a, PriceAlert b) =>
      a.geckoId == b.geckoId &&
      a.above == b.above &&
      a.threshold == b.threshold;

  static Future<void> save(List<PriceAlert> alerts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _alertsKey,
      jsonEncode([for (final a in alerts) a.toJson()]),
    );
  }

  static Future<void> add(PriceAlert alert) async {
    final alerts = await load();
    if (alerts.any((a) => same(a, alert))) return; // already set
    alerts.add(alert);
    await save(alerts);
  }

  /// Removes the first saved alert equal to [alert], if it is still there
  /// (a background check may already have fired and removed it).
  static Future<void> remove(PriceAlert alert) async {
    final alerts = await load();
    final i = alerts.indexWhere((a) => same(a, alert));
    if (i < 0) return;
    alerts.removeAt(i);
    await save(alerts);
  }
}

final _notifications = FlutterLocalNotificationsPlugin();
var _notificationsReady = false;

Future<void> _initNotifications() async {
  if (_notificationsReady) return;
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );
  _notificationsReady = true;
}

/// Asks for permission to post notifications (shown when the first alert is
/// set). Returns false if the user declined.
Future<bool> requestNotificationPermission() async {
  try {
    await _initNotifications();
    final ios = _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? true;
    }
  } catch (e) {
    debugPrint('Notification permission failed: $e');
  }
  return true;
}

/// Whether notifications can be shown right now, without asking. True when
/// it cannot be determined.
Future<bool> notificationsAllowed() async {
  try {
    await _initNotifications();
    final ios = _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return (await ios.checkPermissions())?.isEnabled ?? true;
    }
    final android = _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.areNotificationsEnabled() ?? true;
    }
  } catch (e) {
    debugPrint('Notification check failed: $e');
  }
  return true;
}

/// Checks every saved alert against current prices. Triggered alerts fire a
/// notification and are removed (one-shot alerts). Returns false when prices
/// could not be fetched.
Future<bool> checkPriceAlerts() async {
  if (_checkingAlerts) return true;
  _checkingAlerts = true;
  try {
    return await _checkPriceAlerts();
  } finally {
    _checkingAlerts = false;
  }
}

var _checkingAlerts = false;

/// A dollar amount for a notification: cents for ordinary prices, more
/// decimals only for prices under a dollar. Feeds deliver prices such as
/// 358.5400085449219, which must not reach the user as they are.
String alertMoney(double v) {
  if (v.abs() >= 1) return v.toStringAsFixed(2);
  final s = v.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '');
  return s.endsWith('.') ? '${s}00' : s;
}

/// Title and body of the notification for [alert] firing at [price].
(String, String) alertNotificationText(PriceAlert alert, double price) => (
  '${alert.symbol} is ${alert.above ? 'above' : 'below'} '
      '${priceSign(alert.symbol)}${alertMoney(alert.threshold)}',
  '${alert.symbol} is now ${priceSign(alert.symbol)}${alertMoney(price)}',
);

/// Which of [alerts] have fired at [prices] (id -> usd price). An alert with
/// no usable price has not fired.
List<PriceAlert> triggeredAlerts(
  List<PriceAlert> alerts,
  Map<String, Map<String, double>> prices,
) {
  final out = <PriceAlert>[];
  for (final alert in alerts) {
    final price = prices[alert.geckoId]?['usd'];
    if (price == null || !price.isFinite || price <= 0) continue;
    if (alert.above ? price >= alert.threshold : price <= alert.threshold) {
      out.add(alert);
    }
  }
  return out;
}

Future<bool> _checkPriceAlerts() async {
  final alerts = await PriceAlertStore.load();
  if (alerts.isEmpty) return true;
  final ids = {for (final a in alerts) a.geckoId}.toList();
  final prices = await Api.instance.simplePrices(ids, 'usd');
  if (prices.isEmpty) return false;

  final fired = triggeredAlerts(alerts, prices);
  if (fired.isEmpty) return true;
  await _initNotifications();
  for (final alert in fired) {
    final (title, body) = alertNotificationText(
      alert,
      prices[alert.geckoId]!['usd']!,
    );
    await _notifications.show(
      // distinct per alert, so two alerts firing together both show
      id:
          2000 +
          (Object.hash(alert.geckoId, alert.above, alert.threshold) & 0xfffff),
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'price_alerts',
          'Price alerts',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
  // The user may have added or deleted alerts while prices were loading:
  // read the list again and take out only the ones that fired.
  final current = await PriceAlertStore.load();
  for (final alert in fired) {
    final i = current.indexWhere((a) => PriceAlertStore.same(a, alert));
    if (i >= 0) current.removeAt(i);
  }
  await PriceAlertStore.save(current);
  return true;
}

/// Entry point for background work (WorkManager on Android, BGTaskScheduler
/// on iOS).
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      if (task == marketRefreshTaskName) {
        if (await Api.instance.marketsCacheAgeMs() > 30 * 60 * 1000) {
          await Api.instance.fetchMarkets();
        }
        return true;
      }
      return await checkPriceAlerts();
    } catch (e) {
      debugPrint('Background task $task failed: $e');
      return false;
    }
  });
}

/// Schedules the periodic alert check (~15 min) and the coin list refresh
/// (every 3 h). iOS runs these when the system decides to, not on a fixed
/// clock.
Future<void> scheduleBackgroundWork() async {
  try {
    await Workmanager().initialize(backgroundDispatcher);
    await Workmanager().registerPeriodicTask(
      alertTaskName,
      alertTaskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
    await Workmanager().registerPeriodicTask(
      marketRefreshTaskName,
      marketRefreshTaskName,
      frequency: const Duration(hours: 3),
      initialDelay: const Duration(hours: 3),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (e) {
    debugPrint('Background scheduling failed: $e');
  }
}
