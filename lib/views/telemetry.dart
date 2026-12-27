import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/services/telemetry/telemetry_service.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showTelemetry(
  BuildContext context, {
  bool initial = false,
  TelemetryService? service,
}) async {
  final controller = service ?? telemetry;
  final l = context.appLocalizations;
  var analytics = controller.analytics, diagnostics = controller.diagnostics;
  var busy = false, failed = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: !initial,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) {
        Future<void> save(bool stats, bool errors) async {
          update(() => busy = true);
          final ok = await controller.choose(stats, errors);
          if (ok && stats && initial) await controller.firstConsent();
          if (!dialog.mounted) return;
          if (ok) {
            Navigator.pop(dialog);
          } else {
            update(() {
              busy = false;
              failed = true;
            });
          }
        }

        return AlertDialog(
          title: Text(l.telemetryTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (controller.config.analytics)
                  SwitchListTile(
                    title: Text(l.telemetryStats),
                    subtitle: Text(l.telemetryStatsDesc),
                    value: analytics,
                    onChanged: busy ? null : (v) => update(() => analytics = v),
                  ),
                if (controller.config.diagnostics)
                  SwitchListTile(
                    title: Text(l.telemetryErrors),
                    subtitle: Text(l.telemetryErrorsDesc),
                    value: diagnostics,
                    onChanged: busy
                        ? null
                        : (v) => update(() => diagnostics = v),
                  ),
                if (failed) Text(l.error),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy
                  ? null
                  : () => initial ? save(false, false) : Navigator.pop(dialog),
              child: Text(initial ? l.telemetryDecline : l.cancel),
            ),
            FilledButton(
              onPressed: busy ? null : () => save(analytics, diagnostics),
              child: Text(l.save),
            ),
          ],
        );
      },
    ),
  );
}
