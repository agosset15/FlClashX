part of 'account_view.dart';

class _PlanBackground extends CustomPainter {
  const _PlanBackground();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final outline = AppShape.xl.getOuterPath(bounds);
    final surface = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff102340), Color(0xff1c3c75), Color(0xff254ba2)],
      ).createShader(bounds);
    canvas.drawPath(outline, surface);
    final corner = bounds.topRight;
    final glow = Rect.fromCircle(center: corner, radius: size.width);
    canvas.save();
    canvas.clipPath(outline);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x995284ff), Color(0x005284ff)],
        ).createShader(glow),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..shader = const RadialGradient(
        colors: [Color(0x579bc6ff), Color(0x009bc6ff)],
      ).createShader(glow);
    for (double radius = 32; radius < size.width + 90; radius += 18) {
      canvas.drawCircle(corner + const Offset(80, -24), radius, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlanBackground oldDelegate) => false;
}

class _ConnectionTime extends ConsumerWidget {
  const _ConnectionTime();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paused = ref.watch(suspendProvider);
    return Row(
      spacing: 8,
      children: [
        if (!paused)
          const GlyphIcon(AppGlyphs.pulse, size: 20, color: Color(0xff97f5ca)),
        Flexible(
          child: Text(
            paused
                ? context.appLocalizations.suspended
                : getTimeText(ref.watch(runTimeProvider)),
            style: AppTextStyle.headline
                .of(context)
                .copyWith(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

ButtonStyle _planActionStyle(BuildContext context) => TextButton.styleFrom(
  backgroundColor: const Color(0x1fcde2ff),
  foregroundColor: Colors.white,
  shape: AppShape.md,
  minimumSize: const Size(0, 48),
  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
  textStyle: AppTextStyle.subheadline.of(context, emphasized: true),
);

class _PlanActions extends StatelessWidget {
  const _PlanActions({required this.plan});

  final PlanRef plan;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final style = _planActionStyle(context);
    const gap = 8.0;
    const iconSize = 20.0;
    Widget button(Glyph icon, String label, String hint, WidgetBuilder page) {
      return Tooltip(
        message: hint,
        child: TextButton(
          style: style,
          onPressed: () => BaseNavigator.push<void>(context, page(context)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: gap,
            children: [
              GlyphIcon(icon, size: iconSize),
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      );
    }

    final devices = button(
      AppGlyphs.devices,
      l.kagoDeviceList,
      l.kagoDevicesHint,
      (_) => KagoDevicesView(plan: plan),
    );
    final support = button(
      AppGlyphs.support,
      l.support,
      l.kagoPlanSupportHint,
      (_) => SupportChatView(plan: plan),
    );
    final measure = MeasureScope.of(context);
    final labelStyle = AppTextStyle.subheadline.of(context, emphasized: true);
    return LayoutBuilder(
      builder: (context, constraints) {
        final available =
            (constraints.maxWidth - gap) / 2 - iconSize - gap - 12;
        final stack = [l.kagoDeviceList, l.support].any(
          (label) =>
              measure.computeTextSize(Text(label, style: labelStyle)).width >
              available,
        );
        if (stack) {
          return Column(
            spacing: gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [devices, support],
          );
        }
        return Row(
          spacing: gap,
          children: [
            Expanded(child: devices),
            Expanded(child: support),
          ],
        );
      },
    );
  }
}
