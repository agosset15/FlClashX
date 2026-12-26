import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum TileAvailability { present, requestable, manual }

enum TileAddResult { added, alreadyAdded, declined, unavailable }

abstract mixin class TileListener {
  /// The start is answered to Android once this completes.
  FutureOr<void> onStart() {}

  void onDetached() {}
}

class Tile {
  final MethodChannel _channel = const MethodChannel('$packageName/tile');

  Tile._() {
    _channel.setMethodCallHandler(_methodCallHandler);
  }

  static final Tile instance = Tile._();

  final ObserverList<TileListener> _listeners = ObserverList<TileListener>();
  Future<TileAddResult>? _pendingAdd;

  Future<TileAvailability> availability() async {
    try {
      final value = await _channel.invokeMethod<String>('availability');
      return TileAvailability.values.asNameMap()[value] ??
          TileAvailability.manual;
    } on PlatformException {
      return TileAvailability.manual;
    } on MissingPluginException {
      return TileAvailability.manual;
    }
  }

  /// Multiple taps share the same system prompt.
  Future<TileAddResult> requestAdd() =>
      _pendingAdd ??= _requestAdd().whenComplete(() => _pendingAdd = null);

  Future<TileAddResult> _requestAdd() async {
    try {
      final value = await _channel.invokeMethod<String>('requestAdd');
      return TileAddResult.values.asNameMap()[value] ??
          TileAddResult.unavailable;
    } on PlatformException {
      return TileAddResult.unavailable;
    } on MissingPluginException {
      return TileAddResult.unavailable;
    }
  }

  Future<void> _methodCallHandler(MethodCall call) async {
    for (final TileListener listener in List.of(_listeners)) {
      try {
        switch (call.method) {
          case 'start':
            await listener.onStart();
            break;
          case 'detached':
            listener.onDetached();
            break;
        }
      } catch (error) {
        commonPrint.log(
          'Unable to dispatch Tile event ${call.method}: $error',
          logLevel: LogLevel.error,
        );
      }
    }
  }

  bool get hasListeners {
    return _listeners.isNotEmpty;
  }

  void addListener(TileListener listener) {
    _listeners.add(listener);
  }

  void removeListener(TileListener listener) {
    _listeners.remove(listener);
  }
}

final tile = system.isAndroid ? Tile.instance : null;
