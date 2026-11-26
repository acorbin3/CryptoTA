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
    try {
      return [
        for (final e in jsonDecode(json) as List)
          PriceAlert.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<PriceAlert> alerts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _alertsKey,
      jsonEncode([for (final a in alerts) a.toJson()]),
    );
  }

  static Future<void> add(PriceAlert alert) async {
    final alerts = await load();
    alerts.add(alert);
    await save(alerts);
  }

  /// Removes the first saved alert equal to [alert], if it is still there
  /// (a background check may already have fired and removed it).
  static Future<void> remove(PriceAlert alert) async {
    final alerts = await load();
    final i = alerts.indexWhere(
      (a) =>
          a.geckoId == alert.geckoId &&
          a.above == alert.above &&
          a.threshold == alert.threshold,
    );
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
  final alerts = await PriceAlertStore.load();
  if (alerts.isEmpty) return true;
  final ids = {for (final a in alerts) a.geckoId}.toList();
  final prices = await Api.instance.simplePrices(ids, 'usd');
  if (prices.isEmpty) return false;

  await _initNotifications();
  final remaining = <PriceAlert>[];
  for (var i = 0; i < alerts.length; i++) {
    final alert = alerts[i];
    final price = prices[alert.geckoId]?['usd'];
    if (price == null) {
      remaining.add(alert);
      continue;
    }
    final triggered = alert.above
        ? price >= alert.threshold
        : price <= alert.threshold;
    if (!triggered) {
      remaining.add(alert);
      continue;
    }
    final direction = alert.above ? 'above' : 'below';
    await _notifications.show(
      id: 2000 + i,
      title: '${alert.symbol} is $direction \$${alert.threshold}',
      body: '${alert.symbol} is now \$$price',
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
  await PriceAlertStore.save(remaining);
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
