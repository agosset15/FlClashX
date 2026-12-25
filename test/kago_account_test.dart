import 'package:dio/dio.dart';
import 'package:fl_clash/common/device_identity.dart';
import 'package:fl_clash/features/kago/account.dart';
import 'package:fl_clash/features/kago/cabinet.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/kago/account_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/setup_actions.dart';
import 'helpers/test_app.dart';
import 'helpers/test_profiles.dart';

const _link = 'https://subscriptions.example/one';
const _other = 'https://subscriptions.example/two';
const _planKey = (user: 10, id: 1);

class _Identity extends DeviceIdentity {
  @override
  Future<Map<String, String>> headers() async => {hwidHeader: 'this-device'};
}

Json _plan(int id, String url, {String status = 'ACTIVE'}) => {
  'id': id,
  'url': url,
  'status': status,
  'plan_name': 'Basic $id',
  'expire_at': '2090-01-01T00:00:00Z',
  'effective_device_limit': 2,
};

class _Api extends CabinetApi {
  _Api(Dio dio, this.store) : super(namespace: 'test', client: dio);
  final Map<String, String> store;

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }
}

class _Setup extends ApplyRecordingSetupAction {
  int? started;

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    if (running && initialize) started = ref.read(currentProfileIdProvider);
    return true;
  }
}

class _Profiles extends ProfilesAction {
  final downloads = <String>[];
  String? failUrl;

  @override
  Future<Profile> download(
    Profile profile, {
    bool Function()? isCurrent,
  }) async {
    downloads.add(profile.url);
    if (failUrl == profile.url) throw const FormatException();
    return profile.copyWith(lastUpdateDate: DateTime.now());
  }

  @override
  Future<void> deleteProfile(int id) =>
      ref.read(profilesProvider.notifier).del(id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late KagoController controller;
  late _Profiles profiles;
  late _Api api;
  late List<Json> plans;
  late List<Json> devices;
  late int deviceStatus;
  late Map<String, String> store;
  late List<RequestOptions> requests;
  late int refreshStatus;
  late int verifyStatus;
  late bool confirmed;
  late String botUrl;

  void start() {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final path = options.uri.path;
          final headers = Headers();
          final session = {'access_token': 'access'};
          if (path.endsWith('/verify') ||
              path.endsWith('/refresh') ||
              path.endsWith('/check')) {
            headers.add(
              'set-cookie',
              'cabinet_refresh_token=refresh; HttpOnly; Secure; Path=/api/auth',
            );
            headers.add(
              'set-cookie',
              'cabinet_csrf_token=csrf; Secure; Path=/',
            );
          }
          if (options.method == 'DELETE' &&
              path.startsWith('/api/subscriptions/me/1/devices/') &&
              deviceStatus == 200) {
            devices.removeWhere(
              (d) => d['hwid'] == options.uri.pathSegments.last,
            );
          }
          final (status, data) = switch (path) {
            '/api/subscriptions/me/1/devices' => (
              deviceStatus,
              {'items': devices, 'total': devices.length},
            ),
            _ when options.method == 'DELETE' => (
              deviceStatus == 200 ? 204 : deviceStatus,
              null,
            ),
            '/api/auth/methods' => (
              200,
              {'email': true, 'telegram_deeplink': true},
            ),
            '/api/auth/email/code' || '/api/auth/logout' => (204, null),
            '/api/auth/email/verify' => (verifyStatus, session),
            '/api/auth/refresh' => (refreshStatus, session),
            '/api/auth/telegram/deeplink' => (
              200,
              {'bot_url': botUrl, 'token': 'ticket', 'expires_in': 60},
            ),
            '/api/auth/telegram/actions/check' => (
              200,
              {'session': confirmed ? session : null},
            ),
            '/api/users/me' => (200, {'id': 10, 'name': 'Alice'}),
            '/api/support/intergram/session' => (200, {'ticket': 'one-use'}),
            '/api/subscriptions/me' => (
              200,
              {'items': plans, 'total': plans.length},
            ),
            _ => (404, null),
          };
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: status,
              data: data,
              headers: headers,
            ),
          );
        },
      ),
    );
    api = _Api(dio, store);
    profiles = _Profiles();
    container = ProviderContainer(
      overrides: [
        cabinetProvider.overrideWithValue(api),
        profilesProvider.overrideWith(TestProfiles.new),
        profilesActionProvider.overrideWith(() => profiles),
        setupActionProvider.overrideWith(_Setup.new),
      ],
    );
    globalState.container = container;
    container.read(profilesActionProvider.notifier);
    controller = container.read(kagoProvider.notifier);
    container.listen(currentProfileIdProvider, (_, _) {});
  }

  setUp(() async {
    await AppLocalizations.load(const Locale('en'));
    store = {};
    plans = [_plan(1, _link)];
    devices = [
      {'name': 'Work phone', 'hwid': 'this-device', 'platform': 'Android'},
      {
        'device_model': 'Old laptop',
        'hwid': 'old#device?',
        'platform': 'Windows',
        'created_at': '2026-05-01T08:30:00Z',
      },
    ];
    deviceStatus = 200;
    requests = [];
    verifyStatus = refreshStatus = 200;
    confirmed = false;
    botUrl = 'https://t.me/kago_app?start=abc';
    start();
  });

  tearDown(() => container.dispose());

  Future<void> login() =>
      controller.verify('alice@example.org', '012345', 'en');

  test(
    'renewal and support use the selected ID without subscription credentials',
    () async {
      await login();
      final plan = container.read(kagoProvider).plan(_planKey)!;
      expect(plan.renewalUrl, '$cabinetUrl/?sub=1&renew=1');
      expect(plan.canRenew, isTrue);
      expect(
        KagoPlan.fromJson({
          ..._plan(2, _other),
          'expire_at': '2099-01-01T00:00:00Z',
        }).canRenew,
        isFalse,
      );
      expect(
        KagoPlan.fromJson(_plan(3, _other, status: 'DISABLED')).canRenew,
        isFalse,
      );
      await controller.supportIdentity(
        signedIn: true,
        user: 10,
        plan: _planKey,
      );
      expect(requests.last.data, {'subscription_id': 1});
      await expectLater(
        controller.supportIdentity(
          signedIn: true,
          user: 10,
          plan: (user: 10, id: 7),
        ),
        throwsA(CabinetError.expired),
      );
    },
  );

  test(
    'device removal is scoped, authenticated and accepts an empty response',
    () async {
      await login();
      final items = await controller.devices(_planKey);
      expect(items.first.matches('this-device'), isTrue);
      await controller.removeDevice(_planKey, items.last);
      final request = requests.last;
      expect(request.method, 'DELETE');
      expect(
        request.uri.toString(),
        '$cabinetUrl/api/subscriptions/me/1/devices/old%23device%3F',
      );
      expect(request.headers['Authorization'], 'Bearer access');
      expect(request.headers.containsKey('Cookie'), isFalse);
      expect((await controller.devices(_planKey)).single.name, 'Work phone');
      expect(store.values.join(), isNot(contains('old#device')));
      await controller.signOut();
      await expectLater(
        controller.removeDevice(_planKey, items.last),
        throwsA(CabinetError.expired),
      );
      expect(requests.where((r) => r.method == 'DELETE'), hasLength(1));
    },
  );

  test(
    'a retry downloads only the selected device-limited profile again',
    () async {
      plans.add(_plan(2, _other));
      await login();
      for (final item in container.read(profilesProvider)) {
        profiles.putProfile(
          item.copyWith(
            providerHeaders: {'x-hwid-max-devices-reached': 'true'},
          ),
        );
      }
      await controller.refresh();
      expect(profiles.downloads, [_link, _other]);
      await controller.retryPlan(_planKey);
      expect(profiles.downloads, [_link, _other, _link]);
    },
  );

  test('a removed plan cannot be used by a queued device operation', () async {
    await login();
    final items = await controller.devices(_planKey);
    plans.clear();
    final refresh = controller.refresh();
    await expectLater(
      controller.removeDevice(_planKey, items.last),
      throwsA(CabinetError.expired),
    );
    await refresh;
    expect(requests.where((request) => request.method == 'DELETE'), isEmpty);
  });

  Future<void> openDevices(WidgetTester tester) async {
    final original = deviceIdentity;
    deviceIdentity = _Identity();
    addTearDown(() => deviceIdentity = original);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container.read(viewSizeProvider.notifier).value = const Size(360, 740);
    container.read(initProvider.notifier).value = true;
    await tester.runAsync(login);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: KagoDevicesView(plan: _planKey)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'device list can recover from failure and clears on plan removal',
    (tester) async {
      deviceStatus = 503;
      await openDevices(tester);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('No devices'), findsNothing);
      deviceStatus = 200;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Work phone'), findsOneWidget);
      plans.clear();
      await tester.runAsync(controller.refresh);
      await tester.pumpAndSettle();
      expect(find.text('Work phone'), findsNothing);
      expect(find.text('Subscription unavailable'), findsOneWidget);
    },
  );

  testWidgets(
    'device list hides identifiers and requires confirmation to remove',
    (tester) async {
      await openDevices(tester);
      expect(find.textContaining('This device'), findsOneWidget);
      expect(find.textContaining('old#device'), findsNothing);
      expect(find.text('Old laptop'), findsOneWidget);
      expect(find.byTooltip('Remove device'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove device'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      await tester.tap(find.byTooltip('Remove device'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'DELETE'), hasLength(1));
      expect(find.text('Old laptop'), findsNothing);
      expect(find.text('Work phone'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('support tickets use the cabinet session and never persist', () async {
    await login();
    expect(
      await controller.supportIdentity(signedIn: true, user: 10),
      'one-use',
    );
    final request = requests.last;
    expect(request.method, 'POST');
    expect(request.uri.path, '/api/support/intergram/session');
    expect(request.headers['Authorization'], 'Bearer access');
    expect(request.headers.containsKey('Cookie'), isFalse);
    expect(request.data, isEmpty);
    expect(store.values.join(), isNot(contains('one-use')));
    await controller.signOut();
    await expectLater(
      controller.supportIdentity(signedIn: true, user: 10),
      throwsA(CabinetError.expired),
    );
  });

  test(
    'guest conversation survives re-entry and clears on data reset',
    () async {
      Future<String> guest() =>
          controller.supportIdentity(signedIn: false, user: null);
      final id = await guest();
      expect(id, hasLength(32));
      expect(await guest(), id);
      expect(requests, isEmpty);
      await controller.clearSession();
      expect(await guest(), isNot(id));
    },
  );

  test(
    'login imports all distinct active links and keeps the existing selection',
    () async {
      final manual = Profile.normal(url: _other);
      profiles.putProfile(manual);
      plans.addAll([
        _plan(2, _other),
        _plan(3, _link),
        _plan(4, 'https://subscriptions.example/old', status: 'EXPIRED'),
      ]);
      await login();
      await controller.refresh();
      expect(container.read(kagoProvider).error, isNull);
      expect(container.read(kagoProvider).account!.label, 'Alice');
      expect(container.read(currentProfileIdProvider), manual.id);
      expect(profiles.downloads, [_link]);
      expect(container.read(profilesProvider), hasLength(2));
      expect(
        requests.every((r) => r.uri.origin == cabinetUrl && !r.followRedirects),
        isTrue,
      );
      expect(requests.last.headers['Authorization'], 'Bearer access');
      expect(requests.last.headers.containsKey('Cookie'), isFalse);
      expect(store.values.join(), isNot(contains('access')));
      expect(store.values.join(), isNot(contains(_link)));
      await controller.signOut();
      expect(container.read(profilesProvider), [manual]);
      expect(requests.last.headers['X-Csrf-Token'], 'csrf');
      expect(store, isEmpty);
    },
  );

  test(
    'restore rotates cookies and reissued links keep the profile id',
    () async {
      await login();
      final before = container.read(profilesProvider).single;
      container.dispose();
      start();
      profiles.putProfile(before);
      plans = [_plan(1, _other)];
      await controller.restore();
      final refresh = requests.firstWhere(
        (r) => r.uri.path.endsWith('/refresh'),
      );
      expect(
        refresh.headers['Cookie'],
        contains('cabinet_refresh_token=refresh'),
      );
      expect(refresh.headers['X-Csrf-Token'], 'csrf');
      final after = container.read(profilesProvider).single;
      expect(after.id, before.id);
      expect(after.url, _other);
    },
  );

  test(
    'failed link rotation keeps the old config and other imports proceed',
    () async {
      await login();
      profiles.failUrl = _other;
      plans = [
        _plan(1, _other),
        _plan(2, 'http://insecure.example/link'),
        _plan(3, 'https://subscriptions.example/three'),
      ];
      await controller.refresh();
      expect(container.read(kagoProvider).error, CabinetError.import);
      expect(container.read(profilesProvider).map((p) => p.url), [
        _link,
        'https://subscriptions.example/three',
      ]);
      expect(profiles.downloads, [
        _link,
        _other,
        'https://subscriptions.example/three',
      ]);
    },
  );

  test('sign-out preserves an imported profile whose URL was edited', () async {
    await login();
    profiles.putProfile(
      container.read(profilesProvider).single.copyWith(url: _other),
    );
    await controller.signOut();
    expect(container.read(profilesProvider).single.url, _other);
  });

  test(
    'rejected verification never creates a session or downloads a link',
    () async {
      verifyStatus = 401;
      await login();
      expect(container.read(kagoProvider).error, CabinetError.code);
      expect(store, isEmpty);
      expect(profiles.downloads, isEmpty);
    },
  );

  test(
    'transient failure preserves refresh credentials, rejection clears them',
    () async {
      await login();
      container.dispose();
      start();
      refreshStatus = 503;
      await controller.restore();
      expect(container.read(kagoProvider).signedIn, isTrue);
      expect(container.read(kagoProvider).error, CabinetError.unavailable);
      refreshStatus = 401;
      await controller.refresh();
      expect(container.read(kagoProvider).signedIn, isFalse);
      expect(container.read(kagoProvider).error, CabinetError.expired);
      expect(store.containsKey('test.cabinet'), isFalse);
    },
  );

  test('only a current confirmed Telegram challenge starts sync', () async {
    final challenge = await api.telegram();
    await controller.check(challenge, 'ru', () => true);
    expect(profiles.downloads, isEmpty);
    confirmed = true;
    await controller.check(challenge, 'ru', () => false);
    expect(api.signedIn, isFalse);
    await controller.check(challenge, 'ru', () => true);
    expect(profiles.downloads, [_link]);
    botUrl = 'https://unrelated.example/kago_app';
    await expectLater(api.telegram(), throwsA(CabinetError.telegram));
  });

  test('empty accounts stay signed in and later purchases sync once', () async {
    plans = [];
    await login();
    expect(container.read(kagoProvider).signedIn, isTrue);
    expect(container.read(kagoProvider).account!.plans, isEmpty);
    plans.add(_plan(1, _link));
    await Future.wait([controller.refresh(), controller.refresh()]);
    expect(profiles.downloads, [_link]);
    expect(
      requests.where((r) => r.uri.path.endsWith('/subscriptions/me')),
      hasLength(2),
    );
    await controller.clearSession();
    expect(store, isEmpty);
    expect(api.signedIn, isFalse);
  });

  testWidgets('email sign-in leads to a connect button without a pasted link', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container.read(viewSizeProvider.notifier).value = const Size(360, 740);
    container.read(initProvider.notifier).value = true;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: KagoHome()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in with Telegram'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'alice@example.org');
    await tester.tap(find.text('Email me a code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '012345');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Basic 1'), findsOneWidget);
    expect(find.text('Devices'), findsOneWidget);
    expect(find.text('Renew'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    expect(find.textContaining(_link), findsNothing);
    await tester.tap(find.text('Connect'));
    await tester.pump();
    final setup = container.read(setupActionProvider.notifier) as _Setup;
    expect(setup.started, container.read(profilesProvider).single.id);
    expect(tester.takeException(), isNull);
  });
}
