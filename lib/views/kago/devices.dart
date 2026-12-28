part of 'account_view.dart';

final _devicesProvider = FutureProvider.autoDispose
    .family<({List<KagoDevice> devices, String? localId}), PlanRef>((
      ref,
      plan,
    ) async {
      final devices = await ref.read(kagoProvider.notifier).devices(plan);
      final localId = (await deviceIdentity.headers())[hwidHeader];
      return (devices: devices, localId: localId);
    }, retry: (_, _) => null);

class KagoDevicesView extends ConsumerStatefulWidget {
  const KagoDevicesView({super.key, required this.plan});
  final PlanRef plan;

  @override
  ConsumerState<KagoDevicesView> createState() => _KagoDevicesViewState();
}

class _KagoDevicesViewState extends ConsumerState<KagoDevicesView> {
  @override
  void initState() {
    super.initState();
    telemetry.track(AnalyticsEvent.devicesOpen);
  }

  bool _removing = false;
  CabinetError? _failure;

  void _reload() {
    if (_removing) return;
    setState(() => _failure = null);
    ref.invalidate(_devicesProvider(widget.plan));
  }

  Future<void> _remove(KagoDevice device, String label, String planName) async {
    if (_removing) return;
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      context: context,
      title: l.kagoRemoveDevice,
      message: TextSpan(text: l.kagoRemoveHint(label, planName)),
      confirmText: l.remove,
      destructive: true,
    );
    if (confirmed != true || !mounted || _removing) return;
    setState(() {
      _removing = true;
      _failure = null;
    });
    try {
      await ref.read(kagoProvider.notifier).removeDevice(widget.plan, device);
      if (!mounted) return;
      ref.invalidate(_devicesProvider(widget.plan));
      context.showNotifier(l.kagoDeviceRemoved);
    } catch (error) {
      _failure = error is CabinetError ? error : CabinetError.unavailable;
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  Widget _row(KagoDevice device, String? localId, String planName) {
    final l = context.appLocalizations;
    final current = device.matches(localId);
    final labels = [device.name, device.model, device.platform, device.app]
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet();
    final title = labels.firstOrNull ?? l.unknown;
    final description = [
      if (current) l.kagoThisDevice,
      ...labels.skip(1),
      if (device.added case final date?)
        l.kagoAdded(MaterialLocalizations.of(context).formatShortDate(date)),
    ].join(' · ');
    return ListItem(
      title: Text(title),
      subtitle: description.isEmpty ? null : Text(description),
      trailing: current
          ? GlyphIcon(AppGlyphs.check, color: context.colorScheme.primary)
          : IconButton(
              tooltip: l.kagoRemoveDevice,
              onPressed: _removing
                  ? null
                  : () => _remove(device, title, planName),
              icon: GlyphIcon(
                AppGlyphs.delete,
                color: context.colorScheme.error,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final plan = ref.watch(kagoProvider.select((s) => s.plan(widget.plan)));
    if (plan == null) {
      return CommonScaffold(
        title: l.kagoDeviceList,
        body: Center(child: Text(l.kagoInactive)),
      );
    }
    final result = ref.watch(_devicesProvider(widget.plan));
    final data = result.value;
    final canRemove =
        data != null &&
        !result.isLoading &&
        !result.hasError &&
        !_removing &&
        _failure == null &&
        data.devices.any((device) => !device.matches(data.localId));
    return CommonScaffold(
      title: l.kagoDeviceList,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.sync,
          tooltip: l.update,
          onPressed: _reload,
        ),
        IconButtonData(
          glyph: AppGlyphs.support,
          tooltip: l.kagoPlanSupportHint,
          onPressed: () => BaseNavigator.push<void>(
            context,
            SupportChatView(plan: widget.plan),
          ),
        ),
      ],
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            context.contentTopPadding + 12,
            16,
            context.bottomInset + 24,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 510),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (canRemove)
                          ContextualTip(
                            tip: AppTip.devices,
                            message: l.kagoRemoveUnusedDeviceHint,
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                plan.name,
                                style: AppTextStyle.title2.of(
                                  context,
                                  emphasized: true,
                                ),
                              ),
                            ),
                            if (canRemove)
                              TipHelpButton(
                                title: l.kagoDeviceList,
                                message: l.kagoRemoveUnusedDeviceHint,
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (_removing || result.isLoading)
                      const LinearProgressIndicator(),
                    if (_failure case final error?)
                      _Failure(error, retry: _reload),
                    if (result.hasError)
                      _Failure(
                        result.error is CabinetError
                            ? result.error as CabinetError
                            : CabinetError.unavailable,
                        retry: _reload,
                      )
                    else if (data != null) ...[
                      if (plan.devices > 0)
                        Text(
                          '${l.kagoDeviceList}  ${data.devices.length} / ${plan.devices}',
                          style: AppTextStyle.headline.of(context),
                        ),
                      if (data.devices.isEmpty)
                        Text(l.kagoDeviceEmpty)
                      else
                        generateSection(
                          items: [
                            for (final device in data.devices)
                              _row(device, data.localId, plan.name),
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
