import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:sentry_flutter/sentry_flutter.dart';

import 'delivery.dart';
import 'telemetry_config.dart';
import 'telemetry_events.dart';
import 'telemetry_sanitizer.dart';

typedef FinishTrace = Future<void> Function(bool success);

abstract interface class DiagnosticsProvider {
  void enable(String release);
  void disable();
  FinishTrace start(Operation op);
  Future<void> capture(
    Object error,
    StackTrace stack,
    Operation op,
    Failure failure,
    int? retries,
  );
}

// No global Sentry.init: the private Flutter Hub never installs handlers,
// native SDKs, HTTP interception, tracing propagation or disk caches.
class SentryProvider implements DiagnosticsProvider {
  SentryProvider(this.config, this.transport);
  final TelemetryConfig config;
  final StrictTransport transport;
  Hub? _hub;
  _EnvelopeTransport? _sink;
  @override
  void enable(String release) {
    final sink = _sink = _EnvelopeTransport(config, transport, release);
    final options = SentryFlutterOptions(dsn: config.dsn)
      ..release = release
      ..environment = config.environment
      ..autoInitializeNativeSdk = false
      ..enableNativeCrashHandling = false
      ..enableAutoSessionTracking = false
      ..sendDefaultPii = false
      ..attachScreenshot = false
      ..attachViewHierarchy = false
      ..sendClientReports = false
      ..traceLifecycle = SentryTraceLifecycle.static
      ..tracesSampleRate = config.sampleRate
      ..beforeBreadcrumb = ((_, _) => null)
      ..beforeSend = ((event, _) =>
          sink.errors.containsKey(event.eventId.toString()) ? event : null)
      ..beforeSendTransaction = ((event, _) =>
          sink.operation(event) != null ? event : null)
      ..transport = sink;
    _hub = Hub(options);
  }

  @override
  void disable() {
    _sink?.close();
    _sink = null;
    unawaited(_hub?.close().catchError((Object _) {}));
    _hub = null;
  }

  @override
  FinishTrace start(Operation op) {
    final span = _hub!.startTransaction(op.transaction, op.transaction);
    return (ok) => span.finish(
      status: ok ? const SpanStatus.ok() : const SpanStatus.internalError(),
    );
  }

  @override
  Future<void> capture(
    Object error,
    StackTrace stack,
    Operation op,
    Failure failure,
    int? retries,
  ) async {
    final sink = _sink!;
    final frames = TelemetrySanitizer.frames(stack);
    final exception = SentryException(
      type: TelemetrySanitizer.type(error),
      value: failure.wire,
      stackTrace: frames.isEmpty
          ? null
          : SentryStackTrace(
              frames: [for (final f in frames) SentryStackFrame.fromJson(f)],
            ),
    );
    final event = SentryEvent(
      exceptions: [exception],
      level: SentryLevel.error,
    );
    final id = event.eventId.toString();
    sink.errors[id] = {
      'level': 'error',
      'exception': {
        'values': [exception.toJson()],
      },
      'tags': sink.tags(op)
        ..addAll({
          'error_category': failure.wire,
          if (retries != null) 'retry_count': '${retries.clamp(0, 100)}',
        }),
    };
    try {
      await _hub!.captureEvent(event);
    } finally {
      sink.errors.remove(id);
    }
  }
}

class _EnvelopeTransport implements Transport {
  _EnvelopeTransport(this.config, this.client, this.release);
  final TelemetryConfig config;
  final StrictTransport client;
  final String release;
  bool _closed = false;
  final errors = <String, Map<String, Object>>{};
  late final _queue = DeliveryQueue(
    (batch) {
      final dsn = Uri.parse(config.dsn);
      return client.post(
        Uri.https(dsn.host, '/api${dsn.path}/envelope/'),
        batch.single,
        {
          'Content-Type': 'application/x-sentry-envelope',
          'X-Sentry-Auth':
              'Sentry sentry_version=7, sentry_key=${dsn.userInfo}',
        },
      );
    },
    batchSize: 1,
    delay: const Duration(milliseconds: 100),
  );

  void close() {
    _closed = true;
    errors.clear();
    _queue.clear();
    client.abort();
  }

  Operation? operation(SentryTransaction t) {
    for (final op in Operation.values) {
      if (op.transaction == t.transaction) return op;
    }
    return null;
  }

  Map<String, String> tags(Operation op) {
    const core = String.fromEnvironment('CORE_VERSION');
    return {
      'operation': op.wire,
      'safe_mode': const bool.fromEnvironment('SAFE_MODE').toString(),
      'platform': Platform.operatingSystem,
      'architecture': Abi.current().toString().split('_').last,
      'component': op.name.startsWith('core')
          ? 'mihomo'
          : op == Operation.rustInitialize
          ? 'rust'
          : 'flutter',
      'app_channel': const String.fromEnvironment('APP_ENV') == 'stable'
          ? 'stable'
          : 'pre',
      if (RegExp(r'^v?\d+\.\d+\.\d+$').hasMatch(core)) 'core_version': core,
    };
  }

  // Reconstruct the wire payload, never forward SDK context, attachments,
  // breadcrumbs, span data, original throwable, or arbitrary envelope headers.
  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    if (_closed || envelope.items.length != 1) return null;
    final e = envelope.items.single.originalObject;
    if (e is! SentryEvent) return null;
    final id = e.eventId.toString();
    final transaction = e is SentryTransaction;
    final data = <String, Object?>{
      'event_id': id,
      'platform': 'dart',
      'timestamp': e.timestamp?.toUtc().toIso8601String(),
      'release': release,
      'environment': config.environment,
    };
    if (e is SentryTransaction) {
      final op = operation(e);
      final trace = e.contexts.trace;
      if (op == null || trace == null) return null;
      data.addAll({
        'type': 'transaction',
        'transaction': op.transaction,
        'tags': tags(op),
        'start_timestamp': e.startTimestamp.toUtc().toIso8601String(),
        'contexts': {
          'trace': {
            'trace_id': trace.traceId.toString(),
            'span_id': trace.spanId.toString(),
            'op': op.transaction,
            'status': trace.status?.toString(),
          },
        },
        'spans': [],
      });
    } else {
      final allowed = errors[id];
      if (allowed == null) return null;
      data.addAll(allowed);
    }
    _queue.add(
      [
        jsonEncode({'event_id': id}),
        jsonEncode({'type': transaction ? 'transaction' : 'event'}),
        jsonEncode(data),
        '',
      ].join('\n'),
    );
    return e.eventId;
  }
}
