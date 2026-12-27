import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/services/telemetry/telemetry_sanitizer.dart';
import 'package:fl_clash/services/telemetry/telemetry_service.dart';
import 'package:fl_clash/services/telemetry/vpn_attempt.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'account.dart';

enum GuestVpnState {
  idle,
  downloading,
  starting,
  connected,
  stopping,
  restoring,
  failed,
  occupied;

  bool get ownsCore =>
      this == starting || this == connected || this == stopping;
}

final guestVpnProvider = NotifierProvider<GuestVpnController, GuestVpnState>(
  GuestVpnController.new,
);

final guestModeProvider = Provider<bool>(
  (ref) => ref.watch(guestVpnProvider.select((state) => state.ownsCore)),
);

// The session survives navigation and switching to the Telegram app.
class GuestVpnController extends Notifier<GuestVpnState> {
  int _revision = 0;
  Future<void>? _starting;
  Future<void>? _stopping;

  @override
  GuestVpnState build() {
    ref.listen(coreStatusProvider, (_, next) {
      if (state == GuestVpnState.connected && next != CoreStatus.connected) {
        unawaited(disconnect(failed: true));
      }
    });
    return GuestVpnState.idle;
  }

  Future<String> download() async {
    final response = await request.getFileResponseForUrl(
      'https://kago.pro/guest/telegram',
    );
    if (response.realUri.scheme != 'https' || response.data == null) {
      throw const FormatException();
    }
    return utf8.decode(response.data!);
  }

  Future<void> connect() async {
    if (state.ownsCore ||
        _stopping != null ||
        state == GuestVpnState.downloading ||
        ref.read(kagoProvider).signedIn ||
        ref.read(kagoProvider).busy) {
      return;
    }
    final revision = ++_revision;
    final setup = ref.read(setupActionProvider.notifier);
    bool occupied() => ref.read(isStartProvider) || setup.isChangingRun;
    if (occupied()) {
      state = GuestVpnState.occupied;
      return;
    }
    final attempt = VpnAttempt.start(
      Trigger.guest,
      android: Platform.isAndroid,
    );
    telemetry.track(AnalyticsEvent.guestModeStarted);
    state = GuestVpnState.downloading;
    try {
      final yaml = await download();
      if (!ref.mounted || revision != _revision) return;
      if (occupied()) {
        state = GuestVpnState.occupied;
        return;
      }
      if (yaml.trim().isEmpty ||
          ref.read(safeModeProvider) ||
          ref.read(suspendProvider)) {
        throw const FormatException();
      }
      state = GuestVpnState.starting;
      await (_starting = setup.startGuest(yaml));
      if (ref.mounted && revision == _revision) {
        attempt?.accept();
        state = GuestVpnState.connected;
      }
    } catch (error, stack) {
      if (!ref.mounted || revision != _revision) {
        attempt?.cancel();
      } else {
        attempt?.fail(TelemetrySanitizer.category(error));
        telemetry.capture(error, stack, Operation.vpnStart);
      }
      if (ref.mounted && revision == _revision) {
        await disconnect(failed: true);
      }
    } finally {
      if (!ref.mounted ||
          revision != _revision ||
          state != GuestVpnState.connected) {
        attempt?.cancel();
      }
      if (revision == _revision) _starting = null;
    }
  }

  Future<void> disconnect({bool failed = false}) {
    if (_stopping case final pending?) return pending;
    ++_revision;
    final next = failed ? GuestVpnState.failed : GuestVpnState.idle;
    if (!state.ownsCore) {
      state = next;
      return Future.value();
    }
    state = GuestVpnState.stopping;
    return _stopping = _stop(next).whenComplete(() => _stopping = null);
  }

  Future<void> _stop(GuestVpnState next) async {
    // Permission prompts and the core push may still be in flight.
    try {
      await _starting;
    } catch (_) {
      // A partial start still owns the listener and needs cleanup.
    }
    _starting = null;
    if (!ref.mounted) return;
    try {
      final setup = ref.read(setupActionProvider.notifier);
      try {
        await setup.stopGuest();
      } finally {
        // Restore normal Android VPN options before saving shared state.
        state = GuestVpnState.restoring;
        await setup.applyProfile(force: true, silence: true);
      }
      if (ref.mounted) state = next;
    } catch (_) {
      if (ref.mounted) state = GuestVpnState.failed;
    }
  }
}
