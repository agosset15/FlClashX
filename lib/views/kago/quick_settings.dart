part of 'account_view.dart';

final _availabilityProvider = FutureProvider.autoDispose<TileAvailability>((
  ref,
) async {
  final service = ref.watch(quickSettingsTileProvider);
  if (service == null ||
      !await preferences.shouldShowTip(AppTip.quickSettings)) {
    return TileAvailability.present;
  }
  return service.availability();
});

class _QuickSettingsTip extends ConsumerStatefulWidget {
  const _QuickSettingsTip();

  @override
  ConsumerState<_QuickSettingsTip> createState() => _QuickSettingsTipState();
}

class _QuickSettingsTipState extends ConsumerState<_QuickSettingsTip> {
  bool _adding = false;
  bool _manual = false;

  Future<void> _add(VoidCallback dismiss) async {
    if (_adding) return;
    setState(() => _adding = true);
    final result = await ref.read(quickSettingsTileProvider)?.requestAdd();
    if (!mounted) return;
    switch (result) {
      case TileAddResult.added:
      case TileAddResult.alreadyAdded:
        context.showNotifier(context.appLocalizations.kagoQuickSettingsAdded);
        dismiss();
      case TileAddResult.declined:
        dismiss();
      case TileAddResult.unavailable:
      case null:
        setState(() {
          _adding = false;
          _manual = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final availability = ref.watch(_availabilityProvider).value;
    if (availability == null || availability == TileAvailability.present) {
      return const SizedBox.shrink();
    }
    final l = context.appLocalizations;
    final manual = _manual || availability == TileAvailability.manual;
    final colors = context.colorScheme;
    return OneTimeTip(
      tip: AppTip.quickSettings,
      builder: (dismiss) => Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        decoration: ShapeDecoration(
          shape: AppShape.lg,
          color: Color.alphaBlend(
            colors.primary.withValues(alpha: 0.1),
            colors.surface,
          ),
        ),
        child: Column(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 10,
              children: [
                GlyphIcon(AppGlyphs.dashboard, size: 20, color: colors.primary),
                Expanded(
                  child: Text(
                    l.kagoQuickSettingsTitle,
                    style: AppTextStyle.headline.of(context),
                  ),
                ),
              ],
            ),
            Text(
              manual ? l.kagoQuickSettingsManual : l.kagoQuickSettingsHint,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: colors.onSurfaceVariant),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                if (!manual)
                  TextButton(
                    onPressed: _adding ? null : dismiss,
                    child: Text(l.kagoQuickSettingsDismiss),
                  ),
                FilledButton(
                  onPressed: _adding
                      ? null
                      : manual
                      ? dismiss
                      : () => _add(dismiss),
                  child: Text(manual ? l.kagoGotIt : l.add),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
