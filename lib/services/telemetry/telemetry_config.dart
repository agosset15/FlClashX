import 'package:flutter/foundation.dart';

class TelemetryConfig {
  const TelemetryConfig({
    this.enabled =
        const String.fromEnvironment(
          'TELEMETRY_ENABLED',
          defaultValue: 'true',
        ) ==
        'true',
    this.release = kReleaseMode,
    this.host = const String.fromEnvironment(
      'APTABASE_HOST',
      defaultValue: 'https://apta.ag15.ru',
    ),
    this.key = const String.fromEnvironment('APTABASE_APP_KEY'),
    this.dsn = const String.fromEnvironment('SENTRY_DSN'),
    this.environment = const String.fromEnvironment(
      'SENTRY_ENVIRONMENT',
      defaultValue: 'production',
    ),
    this.rate = const String.fromEnvironment('SENTRY_TRACES_SAMPLE_RATE'),
  });
  final bool enabled, release;
  final String host, key, dsn, environment, rate;
  bool get analytics =>
      enabled &&
      release &&
      host == 'https://apta.ag15.ru' &&
      RegExp(r'^A-SH-[a-zA-Z0-9]{10,64}$').hasMatch(key);
  bool get diagnostics =>
      enabled &&
      release &&
      RegExp(
        r'^https://[a-zA-Z0-9]{1,64}@sentry\.ag15\.ru/[1-9][0-9]*$',
      ).hasMatch(dsn) &&
      RegExp(r'^[a-zA-Z0-9_-]{1,32}$').hasMatch(environment);
  double get sampleRate {
    final n = double.tryParse(rate);
    return n != null && n >= 0 && n <= 1 ? n : .05;
  }
}
