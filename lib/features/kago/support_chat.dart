import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'cabinet.dart';
import 'intergram.dart';

enum ChatStatus { connecting, ready, offline }

enum Delivery { sending, sent, failed }

class SupportMessage {
  SupportMessage(
    this.id,
    this.text,
    this.from,
    this.time, {
    this.name,
    this.delivery = Delivery.sent,
  });

  final String id;
  final String text;
  final String from;
  final DateTime time;
  final String? name;
  Delivery delivery;

  bool get mine => from == 'visitor';
}

/// A single visible conversation. Never reuse a socket across identities.
class SupportChat extends ChangeNotifier {
  SupportChat({
    required this.signedIn,
    required this.identity,
    @visibleForTesting String? testOrigin,
  }) : _origin = testOrigin ?? (signedIn ? cabinetUrl : 'https://usekago.net');

  final bool signedIn;
  final Future<String> Function() identity;
  final String _origin;
  final messages = <SupportMessage>[];
  final _byId = <String, SupportMessage>{};
  String _lastId = '';
  IntergramConnection? _socket;
  Timer? _retry;
  Timer? _pending;
  int _delay = 2;
  bool _disposed = false;
  ChatStatus status = ChatStatus.connecting;
  CabinetError? error;
  bool get ready => status == ChatStatus.ready;
  bool get waiting => _pending?.isActive ?? false;
  bool withOperator = false;

  void connect() {
    if (_disposed || _socket != null) return;
    _retry?.cancel();
    status = ChatStatus.connecting;
    error = null;
    late final IntergramConnection socket;
    socket = IntergramConnection(_origin, (data) {
      if (_socket != socket) return;
      _receive(data);
      notifyListeners();
    }, () => _offline(socket));
    _socket = socket;
    unawaited(_register(socket));
    notifyListeners();
  }

  Future<void> _register(IntergramConnection socket) async {
    try {
      await socket.open();
      if (_socket != socket) return;
      final credential = await identity();
      if (_socket != socket) return;
      final result = await socket.emit('register', {
        if (signedIn)
          'ticket': credential
        else ...{
          'conversationId': credential,
          'visitorMeta': {'source': 'KAGO VPN'},
        },
        'lastId': _lastId,
      });
      if (_socket != socket) return;
      if (result['ok'] == false || (signedIn && result['ok'] != true)) {
        throw CabinetError.unavailable;
      }
      if (result['messages'] case final List history) {
        for (final item in history.whereType<Json>()) {
          _receive(item);
        }
      }
      _delay = 2;
      status = ChatStatus.ready;
      notifyListeners();
    } catch (e) {
      _offline(socket, e is CabinetError ? e : CabinetError.unavailable);
    }
  }

  void _offline(IntergramConnection socket, [CabinetError? reason]) {
    if (_socket != socket) return;
    _socket = null;
    socket.dispose();
    _pending?.cancel();
    for (final message in messages) {
      if (message.delivery == Delivery.sending) {
        message.delivery = Delivery.failed;
      }
    }
    status = ChatStatus.offline;
    error = reason;
    if (reason != CabinetError.expired && reason != CabinetError.storage) {
      _retry = Timer(
        Duration(seconds: reason == CabinetError.wait ? 30 : _delay),
        connect,
      );
      _delay = min(30, _delay * 2);
    }
    notifyListeners();
  }

  void _receive(Json data) {
    final id = data['id'];
    final failed = data['reason'] == 'delivery-failed';
    final text = failed ? '' : data['text'];
    final from = failed ? 'system' : data['from'];
    if (text is! String ||
        (!failed && text.isEmpty) ||
        from is! String ||
        !const {'admin', 'visitor', 'system'}.contains(from)) {
      return;
    }
    if (id is String && id.isNotEmpty) {
      final existing = _byId[id];
      if (existing != null) {
        if (failed) {
          existing.delivery = Delivery.failed;
          _pending?.cancel();
        } else if (existing.mine && from == 'visitor') {
          existing.delivery = Delivery.sent;
        }
        return;
      }
      _lastId = id;
    }
    final time = switch (data['time']) {
      final int ms when ms.abs() < 8640000000000000 =>
        DateTime.fromMillisecondsSinceEpoch(ms),
      final String date => DateTime.tryParse(date)?.toLocal(),
      _ => null,
    };
    final name = data['name'];
    final message = SupportMessage(
      id is String ? id : '',
      text,
      from,
      time ?? DateTime.now(),
      delivery: failed ? Delivery.failed : Delivery.sent,
      name: name is String && name.isNotEmpty ? name : null,
    );
    if (from == 'admin' || failed) {
      _pending?.cancel();
      withOperator = message.name != null;
    }
    messages.add(message);
    if (message.id.isNotEmpty) _byId[message.id] = message;
  }

  bool send(String input) {
    final text = input.trim();
    if (!ready || text.isEmpty || text.length > 4000) return false;
    final now = DateTime.now();
    final id =
        now.millisecondsSinceEpoch.toRadixString(36) +
        Random.secure().nextInt(2176782336).toRadixString(36).padLeft(6, '0');
    final message = SupportMessage(id, text, 'visitor', now);
    messages.add(message);
    _byId[id] = message;
    unawaited(_deliver(message));
    return true;
  }

  void retry(SupportMessage message) {
    if (ready &&
        message.delivery == Delivery.failed &&
        _byId[message.id] == message) {
      unawaited(_deliver(message));
    }
  }

  Future<void> _deliver(SupportMessage message) async {
    final socket = _socket!;
    message.delivery = Delivery.sending;
    notifyListeners();
    try {
      final result = await socket.emit('visitor-message', {
        'text': message.text,
        'id': message.id,
      });
      if (socket != _socket) return;
      if (result['ok'] != true) throw CabinetError.unavailable;
      if (message.delivery == Delivery.failed) return;
      message.delivery = Delivery.sent;
      if (messages.last == message) {
        _lastId = message.id;
        withOperator = result['paused'] == true;
        _pending?.cancel();
        if (!withOperator && result['duplicate'] != true) {
          _pending = Timer(const Duration(seconds: 150), notifyListeners);
        }
      }
    } catch (_) {
      if (socket != _socket) return;
      if (message.delivery == Delivery.sending) {
        message.delivery = Delivery.failed;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _pending?.cancel();
    final socket = _socket;
    _socket = null;
    socket?.dispose();
    super.dispose();
  }
}
