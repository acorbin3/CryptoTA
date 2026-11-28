import 'package:flutter_test/flutter_test.dart';
import 'package:cryptota/data/alerts.dart';
import 'package:cryptota/data/models.dart';
import 'package:cryptota/ui/alerts_ui.dart';

void main() {
  test('alert prices typed with a decimal comma are accepted', () {
    expect(parseAlertPrice('358,54'), 358.54);
    expect(parseAlertPrice('0,125'), 0.125);
    expect(parseAlertPrice('12,5'), 12.5);
    expect(parseAlertPrice(' 358.54 '), 358.54);
    expect(parseAlertPrice('\$1,234.50'), 1234.5);
    expect(parseAlertPrice('1,234'), 1234);
    expect(parseAlertPrice('1,234,567'), 1234567);
    expect(parseAlertPrice('12'), 12);
  });

  test('alert prices that are not prices are refused', () {
    for (final bad in [
      '',
      '   ',
      'abc',
      '-5',
      '0',
      '0,0',
      '1e5',
      '0x10',
      '1.2.3',
      '1,2,3',
      '12,34,56',
      '😀',
      '999999999999999',
      '.',
      ',',
      '1,234,56',
    ]) {
      expect(parseAlertPrice(bad), isNull, reason: '"$bad"');
    }
  });

  test('a notification shows money, not a raw float', () {
    const alert = PriceAlert('AAPL', 'AAPL', true, 358.5);
    final (title, body) = alertNotificationText(alert, 358.5400085449219);
    expect(title, 'AAPL is above \$358.50');
    expect(body, 'AAPL is now \$358.54');
    // an index is counted in points
    const index = PriceAlert('^GSPC', '^GSPC', false, 7000);
    expect(alertNotificationText(index, 6990.123).$1, '^GSPC is below 7000.00');
    expect(alertNotificationText(index, 6990.123).$2, '^GSPC is now 6990.12');
    expect(alertMoney(0.000123456789), '0.000123');
    expect(alertMoney(0.5), '0.5');
    expect(alertMoney(1234.5), '1234.50');
  });

  test('only alerts whose price was crossed fire', () {
    const up = PriceAlert('AAPL', 'AAPL', true, 100);
    const down = PriceAlert('AAPL', 'AAPL', false, 50);
    const other = PriceAlert('MSFT', 'MSFT', true, 10);
    const all = [up, down, other];
    expect(
      triggeredAlerts(all, {
        'AAPL': {'usd': 120},
      }),
      [up],
    );
    expect(
      triggeredAlerts(all, {
        'AAPL': {'usd': 40},
      }),
      [down],
    );
    expect(
      triggeredAlerts(all, {
        'AAPL': {'usd': 75},
      }),
      isEmpty,
    );
    // a missing, zero or broken price fires nothing
    expect(triggeredAlerts(all, {}), isEmpty);
    expect(
      triggeredAlerts(all, {
        'AAPL': {'usd': 0},
      }),
      isEmpty,
    );
    expect(
      triggeredAlerts(all, {
        'AAPL': {'usd': double.nan},
      }),
      isEmpty,
    );
    expect(
      triggeredAlerts(all, {
        'AAPL': {'eur': 500},
      }),
      isEmpty,
    );
  });

  test('one damaged saved alert does not lose the others', () {
    final alerts = PriceAlertStore.parseAlerts(
      '[{"symbol":"AAPL","geckoId":"AAPL","above":true,"threshold":100},'
      '{"symbol":"BAD"},'
      '"junk",'
      '{"symbol":"X","geckoId":"X","above":true,"threshold":-1},'
      '{"symbol":"MSFT","geckoId":"MSFT","above":false,"threshold":50.5}]',
    );
    expect([for (final a in alerts) a.symbol], ['AAPL', 'MSFT']);
    expect(PriceAlertStore.parseAlerts('not json'), isEmpty);
    expect(PriceAlertStore.parseAlerts('{"a":1}'), isEmpty);
  });
}
