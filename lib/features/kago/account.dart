import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cabinet.dart';
import 'guest_vpn.dart';

final cabinetProvider = Provider<CabinetApi>((ref) {
  final api = CabinetApi(namespace: appSystemName);
  ref.onDispose(api.close);
  return api;
});

final signInMethodsProvider = FutureProvider.autoDispose<SignInMethods>(
  (ref) => ref.watch(cabinetProvider).methods(),
  retry: (_, _) => null,
);

final kagoProvider = NotifierProvider<KagoController, KagoState>(
  KagoController.new,
);

class KagoState {
  const KagoState({
    this.busy = false,
    this.signedIn = false,
    this.account,
    this.error,
  });

  final bool busy;
  final bool signedIn;
  final CabinetAccount? account;
  final CabinetError? error;

  KagoPlan? plan(PlanRef key) {
    if (!signedIn || account?.id != key.user) return null;
    return account?.plans.where((item) => item.id == key.id).firstOrNull;
  }
}

String _digest(String url) => sha256.convert(utf8.encode(url)).toString();

Profile? _owned(List<Profile> profiles, ProfileBinding? binding) {
  if (binding == null) return null;
  final profile = profiles.getProfile(binding.id);
  if (profile == null ||
      profile.type != ProfileType.url ||
      _digest(profile.url) != binding.digest) {
    return null;
  }
  return profile;
}

Profile? profileForPlan(List<Profile> profiles, KagoPlan plan) {
  if (!plan.validLink) return null;
  return profiles
      .where((p) => p.type == ProfileType.url && p.url == plan.url)
      .firstOrNull;
}

class KagoController extends Notifier<KagoState> {
  CabinetApi get _api => ref.read(cabinetProvider);
  String get _ownerKey => '${_api.namespace}.owner';
  Completer<void>? _operation;
  bool _resetting = false;

  @override
  KagoState build() => const KagoState();

  // Serialize cookie rotation, profile changes and sign-out, including
  // automatic checks while the user is in the account screen.
  Future<void> _run(Future<void> Function() work) async {
    while (_operation != null && !state.busy) {
      await _operation!.future;
    }
    if (state.busy || _resetting) return;
    _operation = Completer<void>();
    final api = _api;
    state = KagoState(
      busy: true,
      signedIn: api.signedIn,
      account: state.account,
    );
    CabinetError? failure;
    try {
      await work();
    } catch (error) {
      failure = error is CabinetError ? error : CabinetError.unavailable;
      if (failure == CabinetError.expired) {
        try {
          await api.logout(revoke: false);
        } catch (_) {
          failure = CabinetError.storage;
        }
      }
    } finally {
      if (ref.mounted && api.signedIn && !state.signedIn) {
        // The API can accept a session before secure storage reports an error.
        await _finishSignIn();
      }
      _operation?.complete();
      _operation = null;
      if (ref.mounted) {
        state = KagoState(
          signedIn: api.signedIn,
          account: api.signedIn ? state.account : null,
          error: failure,
        );
      }
    }
  }

  // Device and support requests can rotate the same cookies as account sync.
  // Check ownership again after waiting for a pending sync or sign-out.
  Future<T> _withSession<T>({
    required bool signedIn,
    required int? user,
    PlanRef? plan,
    required Future<T> Function() work,
  }) async {
    while (_operation != null) {
      await _operation!.future;
    }
    if (!ref.mounted ||
        _resetting ||
        state.signedIn != signedIn ||
        state.account?.id != user ||
        (plan != null && state.plan(plan) == null)) {
      throw CabinetError.expired;
    }
    _operation = Completer<void>();
    try {
      return await work();
    } finally {
      _operation!.complete();
      _operation = null;
    }
  }

  Future<String> supportIdentity({
    required bool signedIn,
    required int? user,
    PlanRef? plan,
  }) => _withSession(
    signedIn: signedIn,
    user: user,
    plan: plan,
    work: () => signedIn
        ? _api.supportTicket(subscriptionId: plan?.id)
        : _api.guestConversation(),
  );

  Future<List<KagoDevice>> devices(PlanRef plan) => _withSession(
    signedIn: true,
    user: plan.user,
    plan: plan,
    work: () => _api.devices(plan.id),
  );

  Future<void> removeDevice(PlanRef plan, KagoDevice device) => _withSession(
    signedIn: true,
    user: plan.user,
    plan: plan,
    work: () => _api.removeDevice(plan.id, device),
  );

  Future<void> restore() => _run(() async {
    await _api.restore();
    if (_api.signedIn) await _sync();
  });

  Future<void> refresh() => _run(_sync);

  Future<void> retryPlan(PlanRef plan) => _run(() async {
    if (state.plan(plan) == null) return;
    await _sync(retryBlocked: plan);
  });

  /// Data reset deletes the profiles itself. Let any credential rotation
  /// finish before clearing storage so it cannot restore a session on exit.
  Future<void> clearSession() async {
    _resetting = true;
    try {
      await _operation?.future;
      await ref.read(guestVpnProvider.notifier).disconnect();
      final user = int.tryParse(await _api.read(_ownerKey) ?? '');
      if (user != null) await _api.saveBindings(user, {});
      await _api.write(_ownerKey, null);
      await _api.clearGuestConversation();
      await _api.logout(revoke: false);
      state = const KagoState();
    } finally {
      _resetting = false;
    }
  }

  Future<void> verify(String email, String code, String locale) =>
      _run(() async {
        await _api.verify(email, code, locale);
        await _sync();
      });

  Future<void> check(
    BotChallenge challenge,
    String locale,
    bool Function() current,
  ) => _run(() async {
    if (await _api.check(challenge, locale, current)) await _sync();
  });

  Future<void> _finishSignIn() async {
    state = const KagoState(busy: true, signedIn: true);
    await ref.read(guestVpnProvider.notifier).disconnect();
  }

  Future<void> _sync({PlanRef? retryBlocked}) async {
    if (_api.signedIn && !state.signedIn) await _finishSignIn();
    final account = await _api.account();
    state = KagoState(busy: true, signedIn: true, account: account);
    await _api.write(_ownerKey, account.id.toString());
    final bindings = await _api.bindings(account.id);
    final actions = ref.read(profilesActionProvider.notifier);
    var failed = false;
    for (final plan in account.plans) {
      if (!plan.active) continue;
      if (!plan.validLink) {
        failed = true;
        continue;
      }
      final profiles = ref.read(profilesProvider);
      final existing = profileForPlan(profiles, plan);
      if (existing != null) {
        if (retryBlocked?.user == account.id &&
            retryBlocked?.id == plan.id &&
            existing.headers.deviceLimitReached) {
          try {
            await actions.updateProfile(existing);
          } catch (_) {
            failed = true;
          }
        }
        continue;
      }
      final previous = _owned(profiles, bindings[plan.id]);
      try {
        final profile = await actions.importAccountProfile(
          plan.url,
          'KAGO · ${plan.name}',
          previous,
        );
        bindings[plan.id] = (id: profile.id, digest: _digest(profile.url));
      } catch (_) {
        failed = true;
        continue;
      }
      await _api.saveBindings(account.id, bindings);
    }
    if (failed) throw CabinetError.import;
  }

  Future<void> signOut() => _run(() async {
    final user =
        state.account?.id ?? int.tryParse(await _api.read(_ownerKey) ?? '');
    if (user != null) {
      final bindings = await _api.bindings(user);
      final actions = ref.read(profilesActionProvider.notifier);
      for (final binding in bindings.values) {
        final profile = _owned(ref.read(profilesProvider), binding);
        if (profile == null) continue;
        if (ref.read(currentProfileIdProvider) == profile.id &&
            ref.read(isStartProvider)) {
          await ref.read(setupActionProvider.notifier).setRunning(false);
        }
        if (_owned(ref.read(profilesProvider), binding) != null) {
          await actions.deleteProfile(profile.id);
        }
      }
      await _api.saveBindings(user, {});
    }
    await _api.write(_ownerKey, null);
    await _api.logout();
  });
}
