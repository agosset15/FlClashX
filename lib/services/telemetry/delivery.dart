import 'dart:async';
import 'dart:convert';
import 'dart:io';

// A new client per batch also applies routing changes between dispatches.
class StrictTransport extends HttpOverrides {
  String Function(Uri)? route;
  final _active = <HttpClient>{};
  void abort() {
    for (final client in _active) {
      client.close(force: true);
    }
    _active.clear();
  }

  Future<bool> post(Uri uri, String body, Map<String, String> headers) async {
    if (uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        _active.length >= 4) {
      return false;
    }
    final client = super.createHttpClient(
      SecurityContext(withTrustedRoots: true),
    );
    _active.add(client);
    try {
      final proxy = route?.call(uri);
      if (proxy != null && proxy != 'DIRECT') client.findProxy = (_) => proxy;
      Future<bool> send() async {
        final request = await client.postUrl(uri);
        if (!_active.contains(client)) return false;
        request.followRedirects = false;
        headers.forEach(request.headers.set);
        request.add(utf8.encode(body));
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode < 500 && response.statusCode != 429;
      }

      return await send().timeout(const Duration(seconds: 10));
    } catch (_) {
      return false;
    } finally {
      _active.remove(client);
      client.close(force: true);
    }
  }
}

class _Pending {
  _Pending(this.body) : created = DateTime.now();
  final String body;
  final DateTime created;
  int attempts = 0;
}

class DeliveryQueue {
  DeliveryQueue(
    this.deliver, {
    this.delay = const Duration(seconds: 10),
    this.batchSize = 25,
  });
  final Future<bool> Function(List<String>) deliver;
  final Duration delay;
  final int batchSize;
  final _pending = <_Pending>[];
  Timer? _timer;
  bool _sending = false;
  int get length => _pending.length;
  void add(String body) {
    if (body.length > 65536) return;
    if (length >= 100) _pending.removeAt(0);
    _pending.add(_Pending(body));
    _schedule(delay);
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    _pending.clear();
  }

  void _schedule(Duration wait) {
    if (!_sending && _pending.isNotEmpty) _timer ??= Timer(wait, flush);
  }

  Future<void> flush() async {
    if (_sending) return;
    _timer?.cancel();
    _timer = null;
    _pending.removeWhere(
      (e) =>
          DateTime.now().difference(e.created) >= const Duration(minutes: 15),
    );
    final batch = _pending.take(batchSize).toList();
    if (batch.isEmpty) return;
    _sending = true;
    var sent = false;
    try {
      sent = await deliver([for (final e in batch) e.body]);
    } catch (_) {
    } finally {
      for (final e in batch) {
        if (sent || ++e.attempts >= 4) _pending.remove(e);
      }
      _sending = false;
      _schedule(sent ? delay : Duration(seconds: 10 << batch.first.attempts));
    }
  }
}
