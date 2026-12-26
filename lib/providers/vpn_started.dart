import 'package:fl_clash/features/kago/account.dart';
import 'package:fl_clash/features/kago/cabinet.dart';
import 'package:fl_clash/plugins/tile.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final quickSettingsTileProvider = Provider<Tile?>((ref) => tile);

/// Auto-connect can succeed before the account is restored. Keep the profile
/// Android started until the session ends, even if its plan is still loading.
final confirmedVpnProfileProvider = NotifierProvider<ConfirmedVpnProfile, int?>(
  ConfirmedVpnProfile.new,
);

class ConfirmedVpnProfile extends Notifier<int?> {
  @override
  int? build() {
    ref.watch(isStartProvider);
    ref.watch(suspendProvider);
    ref.watch(currentProfileIdProvider);
    ref.listen(kagoProvider.select((s) => s.account?.id), (before, after) {
      if (before != null && before != after) state = null;
    });
    return null;
  }

  void started() {
    state = ref.read(currentProfileIdProvider);
  }
}

final confirmedVpnPlanProvider = Provider<PlanRef?>((ref) {
  final id = ref.watch(confirmedVpnProfileProvider);
  if (id == null) return null;
  final account = ref.watch(kagoProvider).account;
  if (account == null) return null;
  final profiles = ref.watch(profilesProvider);
  for (final plan in account.plans) {
    if (plan.active && profileForPlan(profiles, plan)?.id == id) {
      return (user: account.id, id: plan.id);
    }
  }
  return null;
});
