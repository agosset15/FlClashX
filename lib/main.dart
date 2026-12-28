import 'dart:async';
import 'dart:io';

import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/pages/error.dart';
import 'package:fl_clash/services/telemetry/telemetry_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rust_api/rust_api.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'application.dart';
import 'bootstrap.dart';
import 'common/app_data.dart';
import 'common/common.dart';
import 'common/preferences_store.dart';
import 'common/window.dart';
import 'providers/providers.dart';

void main(List<String> args) {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      if (args.contains(restartCoreArgument)) {
        exit((await runRestartCoreCli()).code);
      }
      fileLogger.enable();
      if (Platform.isWindows || Platform.isLinux) {
        SharedPreferencesStorePlatform.instance = AtomicFilePreferencesStore(
          appPath.sharedPreferencesPath,
        );
      }
      if (Platform.isLinux) {
        linkManager.seedInitialLink(args);
      }
      final startup = Stopwatch()..start();
      FlutterError.onError = (details) {
        telemetry.capture(
          details.exception,
          details.stack ?? StackTrace.current,
          Operation.flutterError,
        );
        Future.microtask(() {
          commonPrint.log(
            'exception: ${details.exception} stack: ${details.stack}',
            logLevel: LogLevel.warning,
          );
        });
      };
      await telemetry.restore(() => appPath.homeDirPath);
      final finish = telemetry.begin(Operation.appStartup);
      try {
        await telemetry.measure(Operation.rustInitialize, () => RustLib.init());
        final version = await system.init();
        final container = await telemetry.measure(
          Operation.appBootstrap,
          () => bootstrap.init(version),
        );
        await FlClashHttpOverrides.trustCoreRoots();
        HttpOverrides.global = FlClashHttpOverrides(container);
        request.attach(container.read);
        telemetry.routeWith(
          (url) => FlClashHttpOverrides.findProxyFor(container, url),
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          finish(true);
          unawaited(telemetry.opened(startup.elapsed));
          if (safeModeBuild) telemetry.track(AnalyticsEvent.safeModeActivated);
        });
        runApp(
          UncontrolledProviderScope(
            container: container,
            child: const Application(),
          ),
        );
        if (system.isDesktop) {
          unawaited(
            coreCliServer.start(
              restartCore: () => _restartCoreByCommand(container),
            ),
          );
        }
      } catch (e, s) {
        finish(false);
        telemetry.track(AnalyticsEvent.appInitFailed);
        telemetry.capture(e, s, Operation.appStartup);
        runApp(
          InitErrorApp(
            error: e,
            stack: s,
            onClearData: clearAppData,
            onExit: _exitAfterInitFailure,
          ),
        );
        unawaited(window?.showInitFailure(onExit: _exitAfterInitFailure));
      }
    },
    (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    },
  );
}

/// A restart asked from the command line shows in the app as one asked there.
Future<bool> _restartCoreByCommand(ProviderContainer container) async {
  final appLocalizations = currentAppLocalizations;
  try {
    final restarted = await container
        .read(coreActionProvider.notifier)
        .restartCore();
    dialogs.showNotifier(
      restarted
          ? appLocalizations.coreRestartedByCommand
          : appLocalizations.coreRestartByCommandFailed,
      level: restarted ? MessageLevel.info : MessageLevel.error,
    );
    return restarted;
  } catch (error) {
    dialogs.showNotifier(
      '${appLocalizations.coreRestartByCommandFailed}: $error',
      level: MessageLevel.error,
    );
    rethrow;
  }
}

Future<void> _exitAfterInitFailure() async {
  await system.exit();
  window?.forceExit();
}
