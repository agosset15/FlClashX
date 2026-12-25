import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import 'cabinet.dart';

/// Intergram's text-only Socket.IO namespace over Engine.IO v4 long polling.
/// The cabinet proxy accepts polling but rejects direct WebSocket upgrades.
/// Keep one outstanding GET and serialize POSTs, including heartbeat replies.
class IntergramConnection {
  IntergramConnection(this.origin, this.onMessage, this.onDisconnect);

  final String origin;
  final void Function(Json) onMessage;
  final void Function() onDisconnect;
  final _client = kagoClient();
  final _acks = <int, Completer<Json>>{};
  Future<void> _writes = Future.value();
  int _nextId = 0;
  String? _session;
  bool _closed = false;

  Future<String> _request([String? packet]) async {
    final response = await _client.request<String>(
      '$origin/intergram/socket.io/',
      data: packet,
      queryParameters: {
        'EIO': 4,
        'transport': 'polling',
        if (_session != null) 'sid': _session,
        't': DateTime.now().microsecondsSinceEpoch,
      },
      options: Options(
        method: packet == null ? 'GET' : 'POST',
        responseType: ResponseType.plain,
        contentType: 'text/plain;charset=UTF-8',
        headers: {'Origin': origin, 'Cache-Control': 'no-store'},
        followRedirects: false,
        receiveTimeout: Duration(
          seconds: packet == null && _session != null ? 45 : 12,
        ),
      ),
    );
    final body = response.data;
    if (body == null || body.isEmpty || (packet != null && body != 'ok')) {
      throw CabinetError.unavailable;
    }
    return body;
  }

  Future<void> open() async {
    final handshake = await _request();
    if (!handshake.startsWith('0')) throw CabinetError.unavailable;
    _session = (jsonDecode(handshake.substring(1)) as Json)['sid'] as String;
    await _request('40');
    final packets = (await _request()).split('\x1e');
    if (!packets.first.startsWith('40')) throw CabinetError.unavailable;
    for (final packet in packets.skip(1)) {
      _receive(packet);
    }
    unawaited(_poll());
  }

  Future<void> _poll() async {
    try {
      while (!_closed) {
        final body = await _request();
        if (_closed) return;
        for (final packet in body.split('\x1e')) {
          _receive(packet);
        }
      }
    } catch (_) {
      if (!_closed) onDisconnect();
    }
  }

  void _receive(String packet) {
    if (packet == '2') {
      _post('3');
    } else if (packet.startsWith('42')) {
      final event = jsonDecode(packet.substring(2)) as List;
      if (event.length >= 2 &&
          event.first == 'chat-message' &&
          event[1] is Json) {
        onMessage(event[1] as Json);
      }
    } else if (packet.startsWith('43')) {
      final start = packet.indexOf('[');
      final id = int.parse(packet.substring(2, start));
      final reply = jsonDecode(packet.substring(start)) as List;
      _acks
          .remove(id)
          ?.complete(reply.firstOrNull is Json ? reply.first as Json : {});
    } else if (packet == '1' ||
        packet.startsWith('41') ||
        packet.startsWith('44')) {
      throw CabinetError.unavailable;
    }
  }

  void _post(String packet) {
    _writes = _writes.then((_) async {
      if (_closed) return;
      try {
        await _request(packet);
      } catch (_) {
        if (!_closed) onDisconnect();
      }
    });
  }

  Future<Json> emit(String event, Json data) async {
    if (_closed) throw CabinetError.unavailable;
    final id = _nextId++;
    final ack = _acks[id] = Completer<Json>();
    _post('42$id${jsonEncode([event, data])}');
    try {
      return await ack.future.timeout(const Duration(seconds: 10));
    } finally {
      _acks.remove(id);
    }
  }

  void dispose() {
    _closed = true;
    _client.close(force: true);
    for (final ack in _acks.values) {
      ack.completeError(CabinetError.unavailable);
    }
    _acks.clear();
  }
}
