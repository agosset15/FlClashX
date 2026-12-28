import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/kago/account.dart';
import 'package:fl_clash/features/kago/cabinet.dart';
import 'package:fl_clash/features/kago/guest_vpn.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/tile.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/vpn_started.dart';
import 'package:fl_clash/services/telemetry/telemetry_service.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/kago/support_chat_view.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:fl_clash/widgets/contextual_tip.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

part 'devices.dart';
part 'plan_actions.dart';
part 'quick_settings.dart';
part 'sign_in.dart';

void openKagoAccount(BuildContext context) =>
    unawaited(BaseNavigator.push<void>(context, const KagoAccountView()));

class KagoHome extends ConsumerStatefulWidget {
  const KagoHome({super.key});

  @override
  ConsumerState<KagoHome> createState() => _KagoHomeState();
}

class _KagoHomeState extends ConsumerState<KagoHome> {
  bool _advanced = false;

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(kagoProvider.select((state) => state.signedIn));
    final empty = ref.watch(profilesProvider.select((items) => items.isEmpty));
    if (empty || (signedIn && !_advanced)) {
      return KagoAccountView(
        onDashboard: empty ? null : () => setState(() => _advanced = true),
      );
    }
    return DashboardView(
      onAccount: signedIn ? () => setState(() => _advanced = false) : null,
    );
  }
}

class KagoAccountView extends ConsumerStatefulWidget {
  const KagoAccountView({super.key, this.onDashboard});

  final VoidCallback? onDashboard;

  @override
  ConsumerState<KagoAccountView> createState() => _KagoAccountViewState();
}

class _KagoAccountViewState extends ConsumerState<KagoAccountView> {
  bool _returning = false;
  bool _active = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = PageActivityScope.isActiveOf(context);
    if (visible && !_active) telemetry.track(AnalyticsEvent.accountOpen);
    _active = visible;
  }

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();

    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_returning && ref.read(kagoProvider).signedIn) {
          _returning = false;
          unawaited(ref.read(kagoProvider.notifier).refresh());
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      context: context,
      title: l.kagoLogout,
      message: TextSpan(text: l.kagoLogoutHint),
      confirmText: l.kagoLogout,
      cancelable: true,
    );
    if (confirmed == true && mounted) {
      await ref.read(kagoProvider.notifier).signOut();
    }
  }

  void _openCabinet(String url) {
    if (url == '$cabinetUrl/purchase') {
      telemetry.track(AnalyticsEvent.purchaseClick);
    }
    _returning = true;
    unawaited(_open(context, url));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(kagoProvider);
    final account = state.account;
    final l = context.appLocalizations;
    final colors = DashboardColors.of(context);
    final ready = ref.watch(initProvider);
    final busy = state.busy || !ready;
    final canShowTips = !busy && state.error == null && state.signedIn;
    final confirmed = ref.watch(confirmedVpnPlanProvider);
    final profiles = ref.watch(profilesProvider);
    final firstUsable = account?.plans.where((plan) {
      if (!plan.active) return false;
      final headers = profileForPlan(profiles, plan)?.headers;
      return headers != null &&
          !headers.deviceLimitReached &&
          !headers.deviceIdUnsupported;
    }).firstOrNull;
    return CommonScaffold(
      title: ViewScope.isMobileOf(context) ? l.account : l.kagoAccount,
      backgroundColor: colors.page,
      iconActions: [
        if (widget.onDashboard case final open?)
          IconButtonData(
            glyph: AppGlyphs.dashboard,
            tooltip: l.kagoDashboardHint,
            onPressed: open,
          ),
        IconButtonData(
          glyph: AppGlyphs.support,
          tooltip: l.kagoGeneralSupportHint,
          onPressed: () =>
              BaseNavigator.push<void>(context, const SupportChatView()),
        ),
      ],
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            context.contentTopPadding + 12,
            16,
            24 + context.bottomInset,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 510),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    Row(
                      spacing: 14,
                      children: [
                        Image.asset(
                          'assets/images/icon.png',
                          width: 56,
                          height: 56,
                          excludeFromSemantics: true,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'KAGO VPN',
                                style: AppTextStyle.title1.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                              if (account != null)
                                Text(
                                  account.label,
                                  style: AppTextStyle.subheadline.of(context),
                                ),
                            ],
                          ),
                        ),
                        if (state.signedIn)
                          IconButton(
                            tooltip: l.kagoRefreshHint,
                            icon: const GlyphIcon(AppGlyphs.sync),
                            onPressed: busy
                                ? null
                                : ref.read(kagoProvider.notifier).refresh,
                          ),
                      ],
                    ),
                    if (busy && (state.signedIn || !ready))
                      const LinearProgressIndicator(),
                    if (state.error case final error?)
                      _Failure(
                        error,
                        retry: state.signedIn
                            ? ref.read(kagoProvider.notifier).refresh
                            : error == CabinetError.storage
                            ? ref.read(kagoProvider.notifier).restore
                            : null,
                      ),
                    if (!state.signedIn && ready) const _SignIn(),
                    if (account != null) ...[
                      if (account.plans.isEmpty)
                        Text(
                          l.kagoEmpty,
                          style: AppTextStyle.headline.of(context),
                        ),
                      for (final plan in account.plans)
                        Column(
                          key: ValueKey((account.id, plan.id)),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _PlanCard(
                              owner: account.id,
                              plan: plan,
                              showConnectTip:
                                  canShowTips && plan == firstUsable,
                              renew: () {
                                telemetry.track(AnalyticsEvent.renewClick);
                                _openCabinet(plan.renewalUrl);
                              },
                            ),
                            if (canShowTips &&
                                plan.active &&
                                confirmed == (user: account.id, id: plan.id))
                              const _QuickSettingsTip(),
                          ],
                        ),
                    ],
                    if (state.signedIn) ...[
                      FilledButton.tonal(
                        onPressed: () {
                          _openCabinet(
                            account?.plans.isEmpty == true
                                ? '$cabinetUrl/purchase'
                                : cabinetUrl,
                          );
                        },
                        child: Text(l.kagoManage),
                      ),
                      TextButton(
                        onPressed: busy ? null : _logout,
                        child: Text(l.kagoLogout),
                      ),
                    ] else if (ready) ...[
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => addProfileByLink(context, ref),
                        child: Text(l.kagoManual),
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () =>
                                _open(context, 'https://t.me/KAGO_app'),
                            child: Text(l.kagoTrial),
                          ),
                          TextButton(
                            onPressed: () {
                              telemetry.track(AnalyticsEvent.purchaseClick);
                              unawaited(_open(context, '$cabinetUrl/purchase'));
                            },
                            child: Text(l.kagoPlans),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _open(BuildContext context, String url) async {
  try {
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {}
  if (context.mounted) {
    context.showNotifier(context.appLocalizations.kagoUnavailable);
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({
    required this.owner,
    required this.plan,
    required this.showConnectTip,
    required this.renew,
  });
  final int owner;
  final KagoPlan plan;
  final bool showConnectTip;
  final VoidCallback renew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final profile = profileForPlan(ref.watch(profilesProvider), plan);
    final key = (user: owner, id: plan.id);
    final selected =
        profile != null && ref.watch(currentProfileIdProvider) == profile.id;
    final running = ref.watch(isStartProvider);
    final inUse = selected && running;
    final usage = plan.usedBytes;
    final busy = ref.watch(kagoProvider.select((value) => value.busy));
    final refusal = profile?.headers.deviceLimitReached == true
        ? l.deviceLimitReached
        : profile?.headers.deviceIdUnsupported == true
        ? l.deviceIdUnsupportedTitle
        : null;
    final canUse = profile != null && plan.active && refusal == null;
    final canRetry =
        !canUse &&
        !inUse &&
        plan.active &&
        profile?.headers.deviceIdUnsupported != true &&
        !busy;
    final date = MaterialLocalizations.of(
      context,
    ).formatShortDate(plan.expires.toLocal());
    final status = plan.active
        ? plan.trial
              ? l.kagoTrialPlan
              : l.kagoActive
        : switch (plan.status) {
            'EXPIRED' || 'ACTIVE' => l.subscriptionExpired,
            'LIMITED' => l.kagoLimited,
            _ => l.kagoInactive,
          };
    final badgeColor = plan.active
        ? const Color(0xff97f5ca)
        : const Color(0xffffdf90);
    final connectHint = inUse
        ? l.kagoDisconnectHint
        : running
        ? l.kagoSwitchHint
        : l.kagoConnectHint;
    return CustomPaint(
      painter: const _PlanBackground(),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: const ShapeDecoration(
                  shape: AppShape.full,
                  color: Colors.white10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    GlyphIcon(
                      plan.active ? AppGlyphs.verified : AppGlyphs.warning,
                      color: badgeColor,
                      size: 17,
                    ),
                    Flexible(
                      child: Text(
                        status,
                        style: AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .copyWith(color: badgeColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Text(
              plan.name,
              style: AppTextStyle.title1
                  .of(context, emphasized: true)
                  .copyWith(color: Colors.white),
            ),
            if (inUse) const _ConnectionTime(),
            Text(
              [
                if (plan.unlimitedTime) l.infiniteTime else l.kagoUntil(date),
                if (plan.devices > 0) l.kagoDevices(plan.devices),
              ].join('  ·  '),
              style: AppTextStyle.callout
                  .of(context)
                  .copyWith(color: Colors.white),
            ),
            if (refusal != null)
              Text(
                refusal,
                style: AppTextStyle.body
                    .of(context)
                    .copyWith(color: Colors.white),
              ),
            if (canRetry && profile?.headers.deviceLimitReached == true)
              Text(
                l.kagoDeviceLimitHint,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: Colors.white),
              ),
            if (usage != null && plan.limitBytes > 0) ...[
              Text(
                '${l.usedTraffic}  ${dashboardQuota(usage)} / ${dashboardQuota(plan.limitBytes)}',
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: Colors.white),
              ),
              LinearProgressIndicator(
                value: (usage / plan.limitBytes).clamp(0.0, 1.0),
                backgroundColor: Colors.white24,
                color: const Color(0xff84efb3),
              ),
            ],
            if (canUse || inUse)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showConnectTip && !running)
                    ContextualTip(
                      tip: AppTip.connect,
                      message: connectHint,
                      backgroundColor: const Color(0x660c1a36),
                      foregroundColor: Colors.white,
                    ),
                  Tooltip(
                    message: connectHint,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xff142846),
                        minimumSize: const Size(0, 50),
                      ),
                      onPressed: () {
                        final action = ref.read(commonActionProvider.notifier);
                        if (inUse) {
                          action.toggleRunning();
                        } else if (plan.active) {
                          action.connectProfile(profile.id);
                        }
                      },
                      icon: GlyphIcon(
                        running && !inUse ? AppGlyphs.swap : AppGlyphs.power,
                        fill: 1,
                        size: 20,
                      ),
                      label: Text(
                        inUse
                            ? l.kagoDisconnect
                            : running
                            ? l.switchProfile
                            : l.kagoConnect,
                      ),
                    ),
                  ),
                ],
              )
            else if (canRetry)
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                onPressed: () => ref.read(kagoProvider.notifier).retryPlan(key),
                child: Text(l.kagoRetrySetup),
              ),
            _PlanActions(plan: key),
            if (plan.canRenew)
              TextButton.icon(
                style: _planActionStyle(context),
                icon: const GlyphIcon(AppGlyphs.openExternal, size: 19),
                onPressed: renew,
                label: Text(plan.trial ? l.kagoPlans : l.renew),
              ),
          ],
        ),
      ),
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure(this.error, {this.retry});
  final CabinetError error;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final message = switch (error) {
      CabinetError.code => l.kagoCodeError,
      CabinetError.email => l.kagoEmailError,
      CabinetError.expired => l.kagoExpired,
      CabinetError.wait => l.kagoWait,
      CabinetError.telegram => l.kagoTelegramError,
      CabinetError.import => l.kagoImportError,
      CabinetError.storage => l.kagoStorageError,
      CabinetError.unavailable => l.kagoUnavailable,
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          Text(
            message,
            style: AppTextStyle.subheadline
                .of(context)
                .copyWith(color: context.colorScheme.error),
          ),
          if (retry != null) TextButton(onPressed: retry, child: Text(l.retry)),
        ],
      ),
    );
  }
}
