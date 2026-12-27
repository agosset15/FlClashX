import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/views/telemetry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fl_clash/services/telemetry/aptabase_provider.dart';
import 'package:fl_clash/services/telemetry/delivery.dart';
import 'package:fl_clash/services/telemetry/sentry_provider.dart';
import 'package:fl_clash/services/telemetry/telemetry_config.dart';
import 'package:fl_clash/services/telemetry/telemetry_sanitizer.dart';
import 'package:fl_clash/services/telemetry/telemetry_service.dart';
import 'package:fl_clash/services/telemetry/vpn_attempt.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _config = TelemetryConfig(
  release: true,
  key: 'A-SH-0000000000',
  dsn: 'https://test@sentry.ag15.ru/1',
  rate: '1',
);

class _Analytics implements AnalyticsProvider {
  final events = <AnalyticsEvent>[];
  bool broken = false;
  int starts = 0;
  @override
  void enable() {
    starts++;
  }

  @override
  void disable() => events.clear();
  @override
  Future<void> track(AnalyticsEvent event, Map<String, Object> fields) async {
    if (broken) throw StateError('offline');
    events.add(event);
  }
}

class _Diagnostics implements DiagnosticsProvider {
  int count = 0;
  @override
  void enable(String release) {}
  @override
  void disable() {}
  @override
  Future<void> capture(
    Object error,
    StackTrace stack,
    Operation op,
    Failure failure,
    int? retries,
  ) async {
    count++;
  }

  @override
  FinishTrace start(Operation op) => (ok) async {};
}

class _Transport extends StrictTransport {
  final sent = <String>[];
  @override
  Future<bool> post(Uri uri, String body, Map<String, String> headers) async {
    sent.add(body);
    return true;
  }
}

class _Choice extends TelemetryService {
  _Choice()
    : super(_config, analytics: _Analytics(), diagnostics: _Diagnostics());
  @override
  Future<bool> choose(bool stats, bool errors) async {
    configure(stats, errors);
    decided = true;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Analytics stats;
  late _Diagnostics errors;
  late TelemetryService t;
  setUp(() {
    stats = _Analytics();
    errors = _Diagnostics();
    t = TelemetryService(_config, analytics: stats, diagnostics: errors);
  });
  testWidgets(
    'first offer defaults off, can decline, and later enable independently',
    (tester) async {
      final choice = _Choice();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showTelemetry(
                  context,
                  initial: !choice.decided,
                  service: choice,
                ),
                child: const Text('privacy'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('privacy');
      expect(
        tester
            .widgetList<SwitchListTile>(find.byType(SwitchListTile))
            .map((item) => item.value),
        [false, false],
      );
      await tap(AppLocalizations.current.telemetryDecline);
      expect(choice.decided, isTrue);
      expect(choice.analytics || choice.diagnostics, isFalse);
      await tap('privacy');
      await tap(AppLocalizations.current.telemetryErrors);
      await tap(AppLocalizations.current.save);
      expect(choice.diagnostics, isTrue);
      expect(choice.analytics, isFalse);
    },
  );
  test('an old decision cannot restore consent after revocation', () async {
    PackageInfo.setMockInitialValues(
      appName: 'KAGO',
      packageName: 'test',
      version: '1.2.3',
      buildNumber: '1',
      buildSignature: '',
    );
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    await t.restore(() async => dir.path);
    await Future.wait([t.choose(true, true), t.choose(false, false)]);
    expect(t.analytics || t.diagnostics, isFalse);
    final next = TelemetryService(
      _config,
      analytics: stats,
      diagnostics: errors,
    );
    await next.restore(() async => dir.path);
    expect(next.decided, isTrue);
    expect(next.analytics || next.diagnostics, isFalse);
  });
  test(
    'automatic sync limits a whole pair and manual refresh is independent',
    () {
      t.configure(true, false);
      for (final trigger in [
        Trigger.automatic,
        Trigger.automatic,
        Trigger.manual,
      ]) {
        t
            .attempt(
              Operation.subscriptionSync,
              AnalyticsEvent.subscriptionSyncStarted,
              trigger: trigger,
            )
            .end(AnalyticsEvent.subscriptionSyncSuccess);
      }
      expect(stats.events, [
        AnalyticsEvent.subscriptionSyncStarted,
        AnalyticsEvent.subscriptionSyncSuccess,
        AnalyticsEvent.subscriptionSyncStarted,
        AnalyticsEvent.subscriptionSyncSuccess,
      ]);
    },
  );
  test('release gates and malformed configuration', () {
    expect(_config.analytics && _config.diagnostics, isTrue);
    expect(const TelemetryConfig(release: true).analytics, isFalse);
    expect(const TelemetryConfig(release: true).diagnostics, isFalse);
    expect(
      const TelemetryConfig(
        release: true,
        host: 'http://apta.ag15.ru',
        key: 'A-SH-0000000000',
      ).analytics,
      isFalse,
    );
    expect(
      const TelemetryConfig(
        release: true,
        dsn: 'https://test@sentry.ag15.ru.example/1',
      ).diagnostics,
      isFalse,
    );
    expect(const TelemetryConfig(rate: 'NaN').sampleRate, .05);
    expect(
      const TelemetryConfig(
        enabled: false,
        release: true,
        key: 'A-SH-0000000000',
      ).analytics,
      isFalse,
    );
    expect(const TelemetryConfig(key: 'A-SH-0000000000').analytics, isFalse);
  });
  test('consent is independent, idempotent and revocable', () async {
    final error = StateError('private');
    final stack = StackTrace.current;
    void send() {
      t.track(AnalyticsEvent.appOpen);
      t.capture(error, stack, Operation.flutterError);
    }

    send();
    expect(stats.events, isEmpty);
    expect(errors.count, 0);
    t.configure(true, false);
    t.configure(true, false);
    send();
    expect(stats.events, [AnalyticsEvent.appOpen]);
    expect(stats.starts, 1);
    expect(errors.count, 0);
    final attempt = t.attempt(Operation.authLogin, AnalyticsEvent.authStarted);
    t.configure(false, true);
    send();
    send();
    expect(errors.count, 1);
    expect(stats.events, isEmpty);
    t.configure(true, true);
    attempt.end(AnalyticsEvent.authSuccess);
    expect(stats.events, isEmpty);
    stats.broken = true;
    send();
    await Future<void>.delayed(Duration.zero);
    expect(errors.count, 1);
    expect(stats.starts, 2);
  });
  test('persist a refusal, enable, reopen, revoke', () async {
    PackageInfo.setMockInitialValues(
      appName: 'KAGO',
      packageName: 'test',
      version: '1.2.3',
      buildNumber: '1',
      buildSignature: '',
    );
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    Future<String> home() async => dir.path;
    await t.restore(home);
    expect(t.decided, isFalse);
    expect(await t.choose(false, false), isTrue);
    await t.restore(home);
    expect(t.decided, isTrue);
    await t.choose(true, false);
    final next = TelemetryService(
      _config,
      analytics: stats,
      diagnostics: errors,
    );
    await next.restore(home);
    await next.opened(Duration.zero);
    expect(stats.events, [AnalyticsEvent.appOpen, AnalyticsEvent.appFirstOpen]);
    await next.choose(false, true);
    await t.restore(home);
    expect(t.analytics, isFalse);
    expect(t.diagnostics, isTrue);
  });
  test('Android confirmation, cancellation and supersession settle once', () {
    t.configure(true, true);
    final a = VpnAttempt(t, Trigger.androidSystem, android: true);
    a.accept();
    expect(stats.events, [AnalyticsEvent.vpnStartAttempt]);
    a.cancel();
    a.confirm();
    final b = VpnAttempt(t, Trigger.guest, android: true);
    b.confirm();
    b.accept();
    b.fail();
    final c = VpnAttempt(t, Trigger.manual);
    c.fail(Failure.permissionDenied);
    c.accept();
    expect(stats.events, [
      AnalyticsEvent.vpnStartAttempt,
      AnalyticsEvent.vpnStartCancelled,
      AnalyticsEvent.vpnStartAttempt,
      AnalyticsEvent.vpnStartSuccess,
      AnalyticsEvent.vpnStartAttempt,
      AnalyticsEvent.vpnStartFailed,
    ]);
  });
  test('offline queue has a capacity, retry budget and purge', () async {
    final q = DeliveryQueue((batch) async => false);
    for (var i = 0; i < 130; i++) {
      q.add('$i');
    }
    expect(q.length, 100);
    for (var i = 0; i < 4; i++) {
      await q.flush();
    }
    expect(q.length, 75);
    q.clear();
    expect(q.length, 0);
  });
  test('expected errors and repeated crashes', () {
    t.configure(false, true);
    final req = RequestOptions(path: 'https://example.invalid');
    for (final error in [
      const SocketException('x'),
      TimeoutException('x'),
      DioException(
        requestOptions: req,
        response: Response(requestOptions: req, statusCode: 401),
      ),
      PlatformException(code: 'permission_denied'),
    ]) {
      t.capture(error, StackTrace.current, Operation.flutterError);
    }
    expect(errors.count, 0);
    for (var i = 0; i < 10; i++) {
      t.capture(
        StateError('$i'),
        StackTrace.current,
        Operation.coreCrash,
        failure: Failure.coreExit,
      );
    }
    expect(errors.count, 1);
    expect(
      TelemetrySanitizer.properties(
        method: LoginMethod.telegram,
        trigger: Trigger.afterLogin,
        failure: Failure.invalidCode,
        retries: -2,
      ),
      {
        'method': 'telegram',
        'trigger': 'after_login',
        'error_category': 'invalid_code',
        'retry_count': 0,
      },
    );
  });
  test('real isolated Sentry Hub emits only safe envelope fields', () async {
    const secrets = [
      'https://private.invalid/sub',
      'user@example.org',
      '123e4567-e89b-12d3-a456-426614174000',
      'Bearer secret',
      '192.0.2.1',
      'HWID-secret',
      'proxies:',
      'Authorization',
      'password: example',
    ];
    final transport = _Transport();
    final provider = SentryProvider(_config, transport);
    provider.enable('kago@1.2.3+1');
    addTearDown(provider.disable);
    final stack = StackTrace.fromString(
      '#0      testFunction (package:fl_clash/main.dart:11:2)\n#1      ${secrets.join(' ')}',
    );
    await provider.capture(
      PlatformException(
        code: 'private',
        details: secrets,
        message: secrets.join(' '),
      ),
      stack,
      Operation.nativeCall,
      Failure.platform,
      null,
    );
    await provider.start(Operation.vpnStart)(true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(transport.sent, hasLength(2));
    final raw = transport.sent.join();
    for (final s in [
      ...secrets,
      'breadcrumbs',
      'attachment',
      '"user"',
      '"request"',
    ]) {
      expect(raw, isNot(contains(s)));
    }
    expect(raw, contains('testFunction'));
    expect(raw, contains('vpn.start'));
    expect(
      jsonDecode(transport.sent.first.split('\n')[2])['tags']['operation'],
      'native_call',
    );
  });
  test('real Aptabase SDK, no upload after revoke or before enable', () async {
    PackageInfo.setMockInitialValues(
      appName: 'secret',
      packageName: 'secret',
      version: '1.2.3',
      buildNumber: '1',
      buildSignature: 'secret',
    );
    final transport = _Transport();
    final provider = AptabaseProvider(_config, transport);
    await provider.track(AnalyticsEvent.appOpen, {});
    provider.enable();
    await provider.track(AnalyticsEvent.authStarted, {});
    provider.disable();
    provider.enable();
    await provider.track(AnalyticsEvent.authSuccess, {
      'method': 'email',
      'cookie': 'secret',
      'trigger': 'secret',
      'nested': {'Authorization': 'secret'},
    });
    await provider.flush();
    provider.disable();
    final event = (jsonDecode(transport.sent.single) as List).single;
    expect(event['eventName'], 'auth_success');
    expect(event['systemProps']['appVersion'], '1.2.3');
    expect(transport.sent.single, isNot(contains('secret')));
  });
  test(
    'a self-signed certificate is rejected even with permissive app overrides',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final cert = '${dir.path}/local.pem', key = '${dir.path}/local.key';
      final result = await Process.run('openssl', [
        'req',
        '-x509',
        '-newkey',
        'rsa:2048',
        '-keyout',
        key,
        '-out',
        cert,
        '-days',
        '1',
        '-nodes',
        '-subj',
        '/CN=localhost',
        '-addext',
        'subjectAltName=IP:127.0.0.1',
      ]);
      expect(result.exitCode, 0);
      final context = SecurityContext()
        ..useCertificateChain(cert)
        ..usePrivateKey(key);
      final server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        context,
      );
      addTearDown(() => server.close(force: true));
      var requests = 0;
      server.listen((request) {
        requests++;
        request.response.close();
      }, onError: (Object _) {});
      final uri = Uri.parse('https://127.0.0.1:${server.port}/');
      final permissive = StrictTransport().createHttpClient(null)
        ..badCertificateCallback = (_, _, _) => true;
      addTearDown(() => permissive.close(force: true));
      final sent = await HttpOverrides.runZoned(
        () => StrictTransport().post(uri, 'x', {}),
        createHttpClient: (_) => permissive,
      );
      expect(sent, isFalse);
      expect(requests, 0);
    },
    skip: !Platform.isLinux,
  );
  test('transport rejects HTTP and untrusted local TLS', () async {
    final client = StrictTransport();
    expect(await client.post(Uri.parse('http://127.0.0.1/'), 'x', {}), isFalse);
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(socket.close);
    socket.listen((peer) {
      peer.write('invalid TLS');
      peer.close();
    });
    expect(
      await client.post(Uri.parse('https://127.0.0.1:${socket.port}'), 'x', {}),
      isFalse,
    );
  });
}
