import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import 'telemetry_events.dart';

abstract final class TelemetrySanitizer {
  static Map<String, Object> allowedProperties(Map fields) {
    final result = <String, Object>{};
    for (final entry in fields.entries) {
      final value = entry.value;
      final allowed = switch (entry.key) {
        'duration_ms' => value is int && value >= 0 && value <= 86400000,
        'retry_count' => value is int && value >= 0 && value <= 100,
        'method' => LoginMethod.values.any((e) => e.wire == value),
        'trigger' => Trigger.values.any((e) => e.wire == value),
        'error_category' => Failure.values.any((e) => e.wire == value),
        _ => false,
      };
      if (allowed) result[entry.key as String] = value as Object;
    }
    return result;
  }

  static Failure category(Object error) {
    if (error is DioException) {
      if ([401, 403].contains(error.response?.statusCode)) {
        return Failure.unauthorized;
      }
      return switch (error.type) {
        DioExceptionType.cancel => Failure.cancelled,
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => Failure.timeout,
        DioExceptionType.connectionError => Failure.offline,
        _ => Failure.network,
      };
    }
    if (error is StateError) {
      if (error.message == 'TUN denied') return Failure.permissionDenied;
      if (error.message == 'Guest start cancelled') return Failure.cancelled;
    }
    return switch (error) {
      TimeoutException() => Failure.timeout,
      SocketException() => Failure.offline,
      HttpException() || HandshakeException() => Failure.network,
      FormatException() => Failure.format,
      PlatformException(:final code)
          when const {
            'permission_denied',
            'VPN_PERMISSION_DENIED',
          }.contains(code) =>
        Failure.permissionDenied,
      PlatformException() => Failure.platform,
      FileSystemException() => Failure.storage,
      _ => Failure.unexpected,
    };
  }

  static bool reportable(Failure failure) => switch (failure) {
    Failure.platform ||
    Failure.format ||
    Failure.storage ||
    Failure.unexpected ||
    Failure.coreExit ||
    Failure.corePanic ||
    Failure.restartLimit => true,
    _ => false,
  };
  static String type(Object e) => switch (e) {
    StateError() => 'StateError',
    ArgumentError() => 'ArgumentError',
    TypeError() => 'TypeError',
    AssertionError() => 'AssertionError',
    FormatException() => 'FormatException',
    PlatformException() => 'PlatformException',
    FileSystemException() => 'FileSystemException',
    MissingPluginException() => 'MissingPluginException',
    _ => 'Exception',
  };
  static final _frame = RegExp(
    r'^#\d+\s+([a-zA-Z_$][a-zA-Z0-9_$.<> ]{0,149}) \((package:(?:fl_clash|flutter|rust_api)/[a-zA-Z0-9_/]+(?:\.g|\.freezed)?\.dart|dart:[a-z_]+/[a-z_]+\.dart):(\d{1,7}):(\d{1,6})\)$',
  );
  static List<Map<String, Object>> frames(StackTrace stack) {
    final result = <Map<String, Object>>[];
    for (final line in stack.toString().split('\n').take(128)) {
      final m = _frame.firstMatch(line);
      if (m == null) continue;
      // Only compiler-generated closure markers may contain spaces.
      if (m[1]!.replaceAll('<anonymous closure>', '').contains(' ')) continue;
      result.add({
        'function': m[1]!,
        'filename': m[2]!,
        'lineno': int.parse(m[3]!),
        'colno': int.parse(m[4]!),
      });
    }
    return result.reversed.toList();
  }

  static Map<String, Object> properties({
    Duration? duration,
    Trigger? trigger,
    LoginMethod? method,
    Failure? failure,
    int? retries,
  }) => {
    if (duration != null)
      'duration_ms': duration.inMilliseconds.clamp(0, 86400000),
    if (trigger != null) 'trigger': trigger.wire,
    if (method != null) 'method': method.wire,
    if (failure != null) 'error_category': failure.wire,
    if (retries != null) 'retry_count': retries.clamp(0, 100),
  };
}
