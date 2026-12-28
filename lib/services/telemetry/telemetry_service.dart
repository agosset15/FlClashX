import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as path;

import 'aptabase_provider.dart';
import 'delivery.dart';
import 'sentry_provider.dart';
import 'telemetry_config.dart';
import 'telemetry_events.dart';
import 'telemetry_sanitizer.dart';

export 'telemetry_events.dart';

final telemetry = TelemetryService(const TelemetryConfig());

class TelemetryService {
  TelemetryService(
    this.config, {
    AnalyticsProvider? analytics,
    DiagnosticsProvider? diagnostics,
  }) {
    _analytics = analytics ?? AptabaseProvider(config, _statsClient);
    _diagnostics = diagnostics ?? SentryProvider(config, _errorsClient);
  }
  final TelemetryConfig config;
  final _statsClient = StrictTransport(), _errorsClient = StrictTransport();
  late final AnalyticsProvider _analytics;
  late final DiagnosticsProvider _diagnostics;
  bool _stats = false, _errors = false;
  bool get analytics => _stats;
  bool get diagnostics => _errors;
  bool get available => config.analytics || config.diagnostics;
  bool decided = false;
  File? _file;
  String _release = 'kago';
  String? _last;
  int _generation = 0;
  DateTime? _lastSync;
  final _recent = <int, DateTime>{};
  void routeWith(String Function(Uri) route) {
    _statsClient.route = route;
    _errorsClient.route = route;
  }

  Future<void> restore(Future<String> Function() directory) async {
    if (!available) return;
    try {
      final file = _file = File(
        path.join(await directory(), 'telemetry-consent.json'),
      );
      final info = await PackageInfo.fromPlatform();
      const defined = String.fromEnvironment('APP_VERSION');
      final version = defined.isEmpty ? info.version : defined;
      if (RegExp(r'^v?\d+\.\d+\.\d+(-pre\.\d+)?$').hasMatch(version) &&
          RegExp(r'^\d+$').hasMatch(info.buildNumber)) {
        _release = 'kago@$version+${info.buildNumber}';
      }
      final saved = jsonDecode(await file.readAsString());
      if (saved case {'analytics': final bool a, 'diagnostics': final bool d}) {
        decided = true;
        if (a && saved['last'] is String) _last = saved['last'];
        configure(a, d);
      }
    } catch (_) {}
  }

  Future<void> _writes = Future.value();
  int _decision = 0;
  Future<bool> choose(bool stats, bool errors) {
    final decision = ++_decision;
    configure(_stats && stats, _errors && errors);
    final task = _writes.then((_) => _write(stats, errors, decision));
    _writes = task.then((_) {});
    return task;
  }

  Future<bool> _write(bool stats, bool errors, int decision) async {
    final file = _file;
    if (file == null) return false;
    try {
      if (decision != _decision) return false;
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(
        jsonEncode({
          'analytics': stats,
          'diagnostics': errors,
          if (stats) 'last': _last,
        }),
        flush: true,
      );
      if (decision != _decision) return false;
      await temp.rename(file.path);
      if (decision != _decision) return false;
      decided = true;
      configure(stats, errors);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> firstConsent() async {
    if (!_stats || _last != null) return;
    _last = _release;
    track(AnalyticsEvent.appFirstOpen);
    await choose(_stats, _errors);
  }

  Future<void> opened(Duration duration) async {
    if (!_stats) return;
    track(AnalyticsEvent.appOpen, duration: duration);
    if (_last == null) {
      track(AnalyticsEvent.appFirstOpen);
    } else if (_last != _release) {
      track(AnalyticsEvent.appUpdated);
    }
    if (_last != _release) {
      _last = _release;
      await choose(_stats, _errors);
    }
  }

  void configure(bool stats, bool errors) {
    stats = stats && config.analytics;
    errors = errors && config.diagnostics;
    if (stats != _stats) {
      _generation++;
      _stats = false;
      _lastSync = null;
      try {
        if (stats) {
          _analytics.enable();
          _stats = true;
        } else {
          _analytics.disable();
          _last = null;
        }
      } catch (_) {}
    }
    if (errors != _errors) {
      _errors = false;
      _recent.clear();
      try {
        if (errors) {
          _diagnostics.enable(_release);
          _errors = true;
        } else {
          _diagnostics.disable();
        }
      } catch (_) {}
    }
  }

  void track(
    AnalyticsEvent event, {
    Duration? duration,
    Trigger? trigger,
    LoginMethod? method,
    Failure? failure,
    int? retries,
  }) {
    if (!_stats) return;
    _guard(
      () => _analytics.track(
        event,
        TelemetrySanitizer.properties(
          duration: duration,
          trigger: trigger,
          method: method,
          failure: failure,
          retries: retries,
        ),
      ),
    );
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }

  void capture(
    Object error,
    StackTrace stack,
    Operation operation, {
    Failure? failure,
    int? retries,
  }) {
    if (!_errors) return;
    try {
      final category = failure ?? TelemetrySanitizer.category(error);
      if (!TelemetrySanitizer.reportable(category)) return;
      final core =
          operation == Operation.coreCrash ||
          operation == Operation.coreRestart;
      final key = core
          ? Object.hash(operation, category)
          : Object.hash(identityHashCode(error), stack.toString());
      final now = DateTime.now();
      _recent.removeWhere((_, time) => now.difference(time).inSeconds >= 30);
      if (_recent.containsKey(key)) return;
      if (_recent.length >= 100) _recent.remove(_recent.keys.first);
      _recent[key] = now;
      _guard(
        () => _diagnostics.capture(error, stack, operation, category, retries),
      );
    } catch (_) {}
  }

  Future<T> measure<T>(Operation op, Future<T> Function() work) =>
      _errors ? _measure(op, work) : work();

  Future<T> _measure<T>(Operation op, Future<T> Function() work) async {
    final finish = begin(op);
    try {
      final value = await work();
      finish(value != false);
      return value;
    } catch (e, s) {
      finish(false);
      capture(e, s, op);
      rethrow;
    }
  }

  void Function(bool) begin(Operation op) {
    if (_errors) {
      try {
        final finish = _diagnostics.start(op);
        return (ok) => _guard(() => finish(ok));
      } catch (_) {}
    }
    return (_) {};
  }

  Attempt attempt(
    Operation op,
    AnalyticsEvent? start, {
    Trigger? trigger,
    LoginMethod? method,
    int? retries,
    bool trace = true,
  }) {
    var enabled = _stats;
    if (trigger == Trigger.automatic &&
        op == Operation.subscriptionSync &&
        enabled) {
      final now = DateTime.now();
      if (_lastSync != null && now.difference(_lastSync!).inMinutes < 30) {
        enabled = false;
      } else {
        _lastSync = now;
      }
    }
    if (start != null && enabled) {
      track(start, trigger: trigger, method: method, retries: retries);
    }
    return Attempt._(
      this,
      enabled ? _generation : -1,
      trace ? begin(op) : (_) {},
      trigger,
      method,
      retries,
    );
  }
}

class Attempt {
  Attempt._(
    this._service,
    this._epoch,
    this._finish,
    this.trigger,
    this.method,
    this.retries,
  );
  final TelemetryService _service;
  final int _epoch;
  final void Function(bool) _finish;
  final Trigger? trigger;
  final LoginMethod? method;
  final int? retries;
  final _clock = Stopwatch()..start();
  bool _done = false;
  void end(AnalyticsEvent? event, {Failure? failure}) {
    if (_done) return;
    _done = true;
    _finish(failure == null);
    if (_service._generation == _epoch && event != null) {
      _service.track(
        event,
        duration: _clock.elapsed,
        trigger: trigger,
        method: method,
        retries: retries,
        failure: failure,
      );
    }
  }
}
