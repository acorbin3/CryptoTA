import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../chart/painters.dart';
import '../data/alerts.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import 'dialogs.dart';

/// Alert prices above this are typing mistakes, not targets.
const maxAlertPrice = 1e12;

const notificationsOffText =
    'notifications are turned off for Crypto-TA. '
    'Turn them on in Settings to be notified.';

/// A price as editable text: no thousands separators, no padding zeros,
/// and enough decimals that a tiny price does not become "0".
String plainPrice(double v) {
  var s = formatPrice(v).replaceAll(',', '');
  if (s.contains('.') && !s.contains('e')) {
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return s;
}

/// The price a person typed, or null if it is not a usable alert price.
///
/// Much of the world writes decimals with a comma, and the number keypad
/// there has no full stop at all: "358,54" must work. A comma is read as a
/// thousands separator only where it can be nothing else ("1,234.50",
/// "1,234,567", "1,234").
double? parseAlertPrice(String input) {
  var s = input.replaceAll(RegExp(r'[\s$]'), '');
  if (s.isEmpty || !RegExp(r'^[0-9.,]+$').hasMatch(s)) return null;
  final commas = ','.allMatches(s).length;
  if (commas > 0) {
    final thousands = RegExp(r'^[1-9][0-9]{0,2}(,[0-9]{3})+(\.[0-9]*)?$');
    if (s.contains('.') || commas > 1) {
      if (!thousands.hasMatch(s)) return null;
      s = s.replaceAll(',', '');
    } else if (thousands.hasMatch(s)) {
      s = s.replaceAll(',', '');
    } else {
      s = s.replaceFirst(',', '.');
    }
  }
  final v = double.tryParse(s);
  if (v == null || !v.isFinite || v <= 0 || v > maxAlertPrice) return null;
  return v;
}

/// Opens this app's page in the Settings app (iOS).
Future<void> openNotificationSettings() async {
  try {
    await launchUrl(Uri.parse('app-settings:'));
  } catch (e) {
    debugPrint('Could not open Settings: $e');
  }
}

/// Asks for a USD price and saves an alert for it. [usdPrice] is the coin's
/// current price when known; it pre-fills the field.
Future<void> showAlertDialog(
  BuildContext context, {
  required String symbol,
  required String geckoId,
  double? usdPrice,
}) async {
  final state = AppState.instance;
  final controller = TextEditingController(
    text: usdPrice == null ? '' : plainPrice(usdPrice),
  );
  final messenger = ScaffoldMessenger.of(context);

  String? error;
  void Function(void Function())? refresh;

  Future<void> save(BuildContext dialogContext, bool above) async {
    final threshold = parseAlertPrice(controller.text);
    if (threshold == null) {
      // stay open: closing would throw away what was typed
      refresh?.call(() => error = 'Enter a valid price');
      return;
    }
    if (!closeDialog(dialogContext)) return;
    final allowed = await state.addAlert(
      PriceAlert(symbol, geckoId, above, threshold),
    );
    final what =
        '$symbol ${above ? 'above' : 'below'} ${priceSign(symbol)}${plainPrice(threshold)}';
    if (allowed) {
      messenger.showSnackBar(SnackBar(content: Text('Alert set: $what')));
      return;
    }
    // Saved, but it cannot notify: say so instead of claiming it is set.
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        persist: false,
        content: Text('Alert saved for $what, but $notificationsOffText'),
        action: Platform.isIOS
            ? SnackBarAction(
                label: 'Settings',
                onPressed: openNotificationSettings,
              )
            : null,
      ),
    );
  }

  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Price alert for $symbol'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            usdPrice == null
                ? 'Notify me when $symbol goes above or below:'
                : 'Notify me when $symbol '
                      '(now ${priceSign(symbol)}${formatPrice(usdPrice)}) goes above or below:',
          ),
          const SizedBox(height: 8),
          StatefulBuilder(
            builder: (context, setState) {
              refresh = setState;
              return Semantics(
                identifier: 'et_alert_price',
                child: TextField(
                  controller: controller,
                  autofocus: usdPrice == null,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) {
                    if (error != null) setState(() => error = null);
                  },
                  decoration: InputDecoration(
                    prefixText: symbol.startsWith('^') ? null : '\$ ',
                    errorText: error,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => closeDialog(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => save(context, false),
          child: const Text('Below'),
        ),
        TextButton(
          onPressed: () => save(context, true),
          child: const Text('Above'),
        ),
      ],
    ),
  );
}

/// The saved alerts, each with a button to delete it. With [newFor], the
/// list also offers a new alert for that coin.
Future<void> showAlertsList(
  BuildContext context, {
  ({String symbol, String geckoId, double? usdPrice})? newFor,
}) async {
  final state = AppState.instance;
  await state.refreshAlerts();
  if (!context.mounted) return;
  final pageContext = context;
  final allowed = notificationsAllowed();
  await showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: state,
      builder: (context, _) => AlertDialog(
        title: const Text('Price alerts'),
        contentPadding: const EdgeInsets.only(top: 8),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              FutureBuilder<bool>(
                future: allowed,
                builder: (context, snapshot) =>
                    snapshot.data == false && state.alerts.isNotEmpty
                    ? const _NotificationsOffNote()
                    : const SizedBox.shrink(),
              ),
              if (state.alerts.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
                  child: Text(
                    'No price alerts yet. An alert sends a notification '
                    'once a coin crosses the price you choose.',
                  ),
                ),
              for (final alert in state.alerts)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 24, right: 8),
                  leading: Icon(
                    alert.above ? Icons.trending_up : Icons.trending_down,
                    color: alert.above ? upColor : downColor,
                    size: 20,
                  ),
                  minLeadingWidth: 20,
                  title: Text(
                    '${alert.symbol} ${alert.above ? 'above' : 'below'} '
                    '${priceSign(alert.symbol)}${plainPrice(alert.threshold)}',
                    style: const TextStyle(fontSize: 15),
                  ),
                  trailing: IconButton(
                    tooltip: 'Delete alert',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => state.removeAlert(alert),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (newFor != null)
            TextButton(
              onPressed: () {
                if (!closeDialog(context)) return;
                showAlertDialog(
                  pageContext,
                  symbol: newFor.symbol,
                  geckoId: newFor.geckoId,
                  usdPrice: newFor.usdPrice,
                );
              },
              child: Text('New alert for ${newFor.symbol}'),
            ),
          TextButton(
            onPressed: () => closeDialog(context),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

class _NotificationsOffNote extends StatelessWidget {
  const _NotificationsOffNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'These alerts cannot notify you: $notificationsOffText',
              style: TextStyle(color: Colors.amber, fontSize: 13),
            ),
          ),
          if (Platform.isIOS)
            const TextButton(
              onPressed: openNotificationSettings,
              child: Text('Settings'),
            ),
        ],
      ),
    );
  }
}
