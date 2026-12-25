// The loopback server needs a separate VM from Flutter's widget HTTP overrides.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/features/kago/cabinet.dart';
import 'package:fl_clash/features/kago/support_chat.dart';
import 'package:test/test.dart';

const _reply = {
  'id': 'answer',
  'text': 'Hello!',
  'from': 'admin',
  'name': 'Alex',
};

class _Intergram {
  final packets = StreamController<String>();
  late final next = StreamIterator(packets.stream);
  late final HttpServer server;
  final registrations = <Json>[];
  final outgoing = <Json>[];
  final pong = Completer<void>();
  bool reject = false;

  String get origin => 'http://127.0.0.1:${server.port}';

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      expect(request.uri.path, '/intergram/socket.io/');
      expect(request.uri.queryParameters['transport'], 'polling');
      expect(request.headers.value('Origin'), origin);
      final response = request.response;
      if (!request.uri.queryParameters.containsKey('sid')) {
        response.write('0{"sid":"local"}');
      } else if (request.method == 'GET') {
        if (await next.moveNext()) response.write(next.current);
      } else {
        final packet = await utf8.decoder.bind(request).join();
        if (packet == '40') {
          packets.add('40{"sid":"chat"}');
        } else if (packet == '3') {
          pong.complete();
        } else {
          final pos = packet.indexOf('[');
          final ack = '43${packet.substring(2, pos)}';
          final event = jsonDecode(packet.substring(pos)) as List;
          final data = event.last as Json;
          if (event.first == 'register') {
            registrations.add(data);
            packets.add(
              ack +
                  jsonEncode([
                    {
                      if (data.containsKey('ticket')) 'ok': !reject,
                      'messages': [_reply, _reply],
                    },
                  ]),
            );
          } else {
            expect(event.first, 'visitor-message');
            outgoing.add(data);
            packets.add(
              ack +
                  jsonEncode([
                    {'ok': outgoing.length > 1},
                  ]),
            );
          }
        }
        response.write('ok');
      }
      await response.close();
    });
  }

  Future<void> close() async {
    await next.cancel();
    unawaited(packets.close());
    await server.close(force: true);
  }
}

Future<void> _until(SupportChat chat, bool Function() condition) async {
  final done = Completer<void>();
  void check() {
    if (condition() && !done.isCompleted) done.complete();
  }

  chat.addListener(check);
  try {
    check();
    await done.future.timeout(const Duration(seconds: 5));
  } finally {
    chat.removeListener(check);
  }
}

void main() {
  group('Intergram polling', () {
    late _Intergram server;
    late SupportChat chat;
    late int tickets;
    setUp(() async {
      tickets = 0;
      server = _Intergram();
      await server.start();
    });
    tearDown(() async {
      chat.dispose();
      await server.close();
    });
    void connect({bool signedIn = true}) {
      chat = SupportChat(
        signedIn: signedIn,
        testOrigin: server.origin,
        identity: () async => signedIn ? 'ticket${++tickets}' : 'guest-id',
      )..connect();
    }

    test(
      'account history, heartbeats, negative ack and idempotent retry',
      () async {
        connect();
        await _until(chat, () => chat.ready);
        expect(server.registrations.single, {
          'ticket': 'ticket1',
          'lastId': '',
        });
        expect(chat.messages.single.name, 'Alex');
        expect(chat.send('   '), isFalse);
        expect(chat.send('x' * 4001), isFalse);
        server.packets.add('2');
        await server.pong.future.timeout(const Duration(seconds: 3));
        expect(chat.send(' Привет 👋 '), isTrue);
        final message = chat.messages.last;
        await _until(chat, () => message.delivery == Delivery.failed);
        chat.retry(message);
        await _until(chat, () => message.delivery == Delivery.sent);
        expect(server.outgoing, [
          for (var i = 0; i < 2; i++) {'id': message.id, 'text': 'Привет 👋'},
        ]);
        expect(chat.waiting, isTrue);
        server.packets.add(
          '42${jsonEncode([
            'chat-message',
            {..._reply, 'id': 'next'},
          ])}',
        );
        await _until(chat, () => chat.messages.length == 3);
        expect(chat.waiting, isFalse);
        expect(chat.withOperator, isTrue);
        server.packets.add('41');
        await _until(chat, () => chat.status == ChatStatus.offline);
        expect(chat.send('offline'), isFalse);
        chat.connect();
        await _until(chat, () => chat.ready);
        expect(server.registrations.last, {
          'ticket': 'ticket2',
          'lastId': 'next',
        });
        expect(chat.messages, hasLength(3));
      },
    );
    test('guest registration sends no account or device details', () async {
      connect(signedIn: false);
      await _until(chat, () => chat.ready);
      expect(server.registrations.single, {
        'conversationId': 'guest-id',
        'visitorMeta': {'source': 'KAGO VPN'},
        'lastId': '',
      });
    });
    test(
      'a delivery failure without a body is visible and stops waiting',
      () async {
        connect();
        await _until(chat, () => chat.ready);
        chat.send('Help');
        final message = chat.messages.last;
        await _until(chat, () => message.delivery == Delivery.failed);
        chat.retry(message);
        await _until(chat, () => chat.waiting);
        server.packets.add('42["chat-message",{"reason":"delivery-failed"}]');
        await _until(chat, () => !chat.waiting);
        expect(chat.messages.last.from, 'system');
        expect(chat.messages.last.delivery, Delivery.failed);
      },
    );
    test('rejected cabinet registration never falls back to guest', () async {
      server.reject = true;
      connect();
      await _until(chat, () => chat.status == ChatStatus.offline);
      expect(chat.messages, isEmpty);
      expect(server.registrations.single.containsKey('ticket'), isTrue);
    });
  });
}
