import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/widgets/contextual_tip.dart';
import 'package:material_ui/material_ui.dart';

/// Keep the instructions in step with the two actions in selectGroupProxy.
String? selectionHint(BuildContext context, Group group) {
  if (group.all.isEmpty) return null;
  final l = context.appLocalizations;
  if (group.type.isComputedSelected) return l.kagoPreferServerHint;
  return group.type == GroupType.Selector ? l.kagoSelectServerHint : null;
}

class ProxySelectionTip extends StatelessWidget {
  const ProxySelectionTip({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: ContextualTip(tip: AppTip.proxies, message: message),
  );
}

class ProxySelectionHelpButton extends StatelessWidget {
  const ProxySelectionHelpButton({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) =>
      TipHelpButton(title: context.appLocalizations.proxies, message: message);
}
