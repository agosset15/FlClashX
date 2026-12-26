import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

class TipHelpButton extends StatelessWidget {
  const TipHelpButton({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return IconButton(
      tooltip: l.kagoHelp,
      icon: const GlyphIcon(AppGlyphs.info),
      onPressed: () => dialogs.showMessage(
        context: context,
        title: title,
        message: TextSpan(text: message),
        confirmText: l.kagoGotIt,
        cancelable: false,
      ),
    );
  }
}

/// Remember a tip only once it reaches the visible part of the active page.
class OneTimeTip extends StatefulWidget {
  const OneTimeTip({super.key, required this.tip, required this.builder});

  final AppTip tip;
  final Widget Function(VoidCallback dismiss) builder;

  @override
  State<OneTimeTip> createState() => _OneTimeTipState();
}

class _OneTimeTipState extends State<OneTimeTip> with WidgetsBindingObserver {
  bool _active = false;
  bool _shown = false;
  bool _dismissed = false;
  ScrollPosition? _position;
  Future<bool>? _eligible;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _position?.removeListener(_checkVisibility);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_shown && !_dismissed) setState(() {});
  }

  void _markShown() {
    if (_shown) return;
    _shown = true;
    _position?.removeListener(_checkVisibility);
    _position = null;
    unawaited(preferences.markTipShown(widget.tip));
  }

  void _checkVisibility() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_active || _shown || _dismissed) return;
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || box.size.isEmpty) return;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      final screen = MediaQuery.sizeOf(context);
      if (center.dy < context.appBarInset ||
          center.dy > screen.height - context.bottomInset ||
          center.dx < 0 ||
          center.dx > screen.width) {
        return;
      }
      _markShown();
    });
  }

  @override
  Widget build(BuildContext context) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _active =
        (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        PageActivityScope.isActiveOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    if (_dismissed) return const SizedBox.shrink();
    if (!_active && !_shown) {
      // Another view of this task may have displayed the tip in the meantime.
      _eligible = null;
      return const SizedBox.shrink();
    }
    return FutureBuilder<bool>(
      future: _eligible ??= preferences.shouldShowTip(widget.tip),
      builder: (context, snapshot) {
        if (snapshot.data != true) return const SizedBox.shrink();
        if (!_shown) {
          final position = Scrollable.maybeOf(context)?.position;
          if (position != _position) {
            _position?.removeListener(_checkVisibility);
            _position = position;
            _position?.addListener(_checkVisibility);
          }
          _checkVisibility();
        }
        return widget.builder(() {
          if (!mounted) return;
          _markShown();
          setState(() => _dismissed = true);
        });
      },
    );
  }
}

class ContextualTip extends StatelessWidget {
  const ContextualTip({
    super.key,
    required this.tip,
    required this.message,
    this.backgroundColor,
    this.foregroundColor,
  });

  final AppTip tip;
  final String message;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final foreground = foregroundColor ?? colors.onSecondaryContainer;
    return OneTimeTip(
      key: ValueKey(tip),
      tip: tip,
      builder: (dismiss) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
        decoration: ShapeDecoration(
          shape: AppShape.md,
          color: backgroundColor ?? colors.secondaryContainer,
        ),
        child: Row(
          spacing: 10,
          children: [
            GlyphIcon(AppGlyphs.info, color: foreground, size: 20),
            Expanded(
              child: Text(
                message,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: foreground),
              ),
            ),
            IconButton(
              tooltip: context.appLocalizations.close,
              onPressed: dismiss,
              icon: GlyphIcon(AppGlyphs.close, color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}
