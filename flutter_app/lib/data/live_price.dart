import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Streams live trade prices from the Coinbase Exchange public WebSocket
/// feed. If the product doesn't exist on Coinbase (or the socket drops)
/// nothing streams and polling remains the price source.
class LivePriceFeed {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnect;
  String? product;
  bool streaming = false;
  void Function(String product, double price)? onPrice;

  void subscribe(String newProduct) {
    if (newProduct == product && _channel != null) return;
    stop();
    product = newProduct;
    _connect();
  }

  void _connect() {
    final p = product;
    if (p == null) return;
    try {
      final channel = WebSocketChannel.connect(
        Uri.parse('wss://ws-feed.exchange.coinbase.com'),
      );
      _channel = channel;
      // A failed connect (offline, DNS) also completes `ready` with an
      // error; the stream's onError below does the retrying.
      channel.ready.catchError((Object e) {
        debugPrint('Coinbase feed could not connect: $e');
      });
      channel.sink.add(
        jsonEncode({
          'type': 'subscribe',
          'product_ids': [p],
          'channels': ['ticker'],
        }),
      );
      _sub = channel.stream.listen(
        (message) {
          try {
            final obj = jsonDecode(message as String) as Map<String, dynamic>;
            if (obj['type'] == 'ticker' && obj['product_id'] == product) {
              final price = double.tryParse('${obj['price']}');
              if (price == null) return;
              streaming = true;
              onPrice?.call(p, price);
            } else if (obj['type'] == 'error') {
              streaming = false;
            }
          } catch (_) {}
        },
        onError: (Object e) {
          debugPrint('Coinbase feed failure: $e');
          _dropAndRetry(p);
        },
        onDone: () => _dropAndRetry(p),
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('Coinbase feed failure: $e');
      _dropAndRetry(p);
    }
  }

  void _dropAndRetry(String p) {
    streaming = false;
    _sub?.cancel();
    _sub = null;
    _channel = null;
    _reconnect?.cancel();
    if (product != p) return;
    _reconnect = Timer(const Duration(seconds: 15), () {
      if (product == p && _channel == null) _connect();
    });
  }

  void stop() {
    streaming = false;
    _reconnect?.cancel();
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _channel = null;
    product = null;
  }
}
