import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:aptabase_flutter/aptabase_flutter.dart';
import 'package:aptabase_flutter/storage_manager.dart';

import 'delivery.dart';
import 'telemetry_config.dart';
import 'telemetry_events.dart';
import 'telemetry_sanitizer.dart';

abstract interface class AnalyticsProvider {
  void enable();
  Future<void> track(AnalyticsEvent event, Map<String, Object> fields);
  void disable();
}

// The SDK has static late-final state and no public shutdown. Drain writes
// into our revocable queue. Never let the SDK's own HTTP client read them.
class AptabaseProvider extends StorageManager implements AnalyticsProvider {
  AptabaseProvider(this.config, this.transport);
  final TelemetryConfig config;
  final StrictTransport transport;
  final _generationKey = Object();
  Future<void>? _ready;
  int _generation = 0;
  // Rotate the session after revocation even if the SDK still considers
  // the previous session active. Retain the SDK's inactivity boundaries.
  String? _sdkSession;
  String? _newSession;
  String _session(String session) {
    if (_generation == 0) return session;
    if (_sdkSession != session) {
      _sdkSession = session;
      final seconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final nonce = Random.secure()
          .nextInt(100000000)
          .toString()
          .padLeft(8, '0');
      _newSession = '$seconds$nonce';
    }
    return _newSession!;
  }

  Future<void> flush() => _queue.flush();
  bool _enabled = false;
  late final _queue = DeliveryQueue(
    (batch) => transport.post(
      Uri.parse('${config.host}/api/v0/events'),
      '[${batch.join(',')}]',
      {'App-Key': config.key, 'Content-Type': 'application/json'},
    ),
  );

  @override
  void enable() {
    _enabled = true;
    _ready ??=
        Aptabase.init(
          config.key,
          InitOptions(host: config.host, tickDuration: const Duration(days: 1)),
          this,
        ).catchError((Object _) {
          _enabled = false;
        });
  }

  @override
  void disable() {
    _enabled = false;
    _generation++;
    _sdkSession = null;
    _newSession = null;
    _queue.clear();
    transport.abort();
  }

  @override
  Future<void> track(AnalyticsEvent event, Map<String, Object> fields) async {
    final generation = _generation;
    await _ready;
    if (!_enabled || generation != _generation) return;
    await runZoned(
      () => Aptabase.instance.trackEvent(event.wire, fields),
      zoneValues: {_generationKey: generation},
    );
  }

  @override
  Future<void> addEvent(String key, String event) async {
    if (!_enabled || Zone.current[_generationKey] != _generation) return;
    final data = jsonDecode(event) as Map;
    final sys = data['systemProps'] as Map;
    bool numeric(Object? s) =>
        s is String && RegExp(r'^\d+(?:\.\d+){0,4}(?:-pre\.\d+)?$').hasMatch(s);
    _queue.add(
      jsonEncode({
        'timestamp': data['timestamp'],
        'sessionId': _session(data['sessionId'] as String),
        'eventName': data['eventName'],
        'props': TelemetrySanitizer.allowedProperties(data['props'] as Map),
        'systemProps': {
          'osName': Platform.isLinux ? 'Linux' : sys['osName'],
          'isDebug': false,
          'sdkVersion': sys['sdkVersion'],
          for (final k in ['osVersion', 'appVersion', 'appBuildNumber'])
            k: numeric(sys[k]) ? sys[k] : '',
        },
      }),
    );
  }

  @override
  Future<Iterable<MapEntry<String, String>>> getItems(int length) async =>
      const [];
  @override
  Future<void> deleteEvents(Set<String> keys) async {}
}
