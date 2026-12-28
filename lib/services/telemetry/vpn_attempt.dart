import 'dart:async';

import 'telemetry_service.dart';

// A command can be accepted before Android finishes consent and startup.
// Both the Dart operation and the matching native command must succeed.
class VpnAttempt {
  VpnAttempt(
    this.service,
    this.trigger, {
    this.reconnect = false,
    this.android = false,
  }) : _attempt = service.attempt(
         reconnect ? Operation.vpnReconnect : Operation.vpnStart,
         reconnect
             ? AnalyticsEvent.vpnReconnectAttempt
             : AnalyticsEvent.vpnStartAttempt,
         trigger: trigger,
       ) {
    if (service.analytics || service.diagnostics) {
      _timer = Timer(const Duration(minutes: 2), () => fail(Failure.timeout));
    }
  }
  final TelemetryService service;
  final Trigger trigger;
  final bool reconnect, android;
  final Attempt _attempt;
  Timer? _timer;
  bool _accepted = false, _confirmed = false;
  static VpnAttempt? active;
  static Trigger get source =>
      Zone.current[Trigger] as Trigger? ?? Trigger.manual;
  static T from<T>(Trigger trigger, T Function() work) =>
      serviceEnabled ? runZoned(work, zoneValues: {Trigger: trigger}) : work();
  static bool get serviceEnabled =>
      telemetry.analytics || telemetry.diagnostics;
  static VpnAttempt? get command => Zone.current[VpnAttempt] as VpnAttempt?;
  static VpnAttempt? start(
    Trigger trigger, {
    bool reconnect = false,
    bool android = false,
  }) {
    active?.cancel();
    if (!serviceEnabled) return null;
    return active = VpnAttempt(
      telemetry,
      trigger,
      reconnect: reconnect,
      android: android,
    );
  }

  Future<bool> bind(Future<bool> Function() work) =>
      runZoned(work, zoneValues: {VpnAttempt: this});
  void accept() {
    _accepted = true;
    _check();
  }

  void confirm() {
    _confirmed = true;
    _check();
  }

  void _check() {
    if (_accepted && (!android || _confirmed)) {
      _end(
        reconnect
            ? AnalyticsEvent.vpnReconnectSuccess
            : AnalyticsEvent.vpnStartSuccess,
      );
    }
  }

  void cancel() => _end(
    reconnect
        ? AnalyticsEvent.vpnReconnectFailed
        : AnalyticsEvent.vpnStartCancelled,
    Failure.cancelled,
  );
  void fail([Failure failure = Failure.unexpected]) => _end(
    reconnect
        ? AnalyticsEvent.vpnReconnectFailed
        : AnalyticsEvent.vpnStartFailed,
    failure,
  );
  void _end(AnalyticsEvent event, [Failure? failure]) {
    _timer?.cancel();
    if (identical(active, this)) active = null;
    _attempt.end(event, failure: failure);
  }
}
