import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const cabinetUrl = 'https://my.usekago.net';
const kagoSupport = 'https://t.me/KaGoHelp';

enum CabinetError implements Exception {
  unavailable,
  expired,
  code,
  email,
  wait,
  telegram,
  storage,
  import,
}

typedef Json = Map<String, dynamic>;
typedef SignInMethods = ({bool email, bool telegram});
typedef BotChallenge = ({String token, Uri url, DateTime expires});
typedef PlanRef = ({int user, int id});

class KagoDevice {
  KagoDevice.fromJson(Json data)
    : _id = data['hwid'] as String,
      name = data['name'] as String?,
      model = data['device_model'] as String?,
      platform = data['platform'] as String?,
      app = data['app'] as String?,
      added = DateTime.tryParse(
        data['created_at'] as String? ?? '',
      )?.toLocal() {
    if (_id.trim().isEmpty || _id == '.' || _id == '..') {
      throw CabinetError.unavailable;
    }
  }

  final String _id;
  final String? name;
  final String? model;
  final String? platform;
  final String? app;
  final DateTime? added;

  bool matches(String? localId) => _id == localId;
}

class KagoPlan {
  KagoPlan.fromJson(Json json)
    : id = json['id'] as int,
      name = json['plan_name'] as String,
      status = json['status'] as String,
      trial = json['is_trial'] == true,
      expires = DateTime.parse(json['expire_at'] as String),
      devices = json['effective_device_limit'] as int,
      usedBytes = json['used_traffic'] as int?,
      limitBytes = (json['effective_traffic_limit'] as int? ?? 0) << 30,
      url = json['url'] as String? ?? '';

  final int id;
  final String name;
  final String status;
  final bool trial;
  final DateTime expires;
  final int devices;
  final int? usedBytes;
  final int limitBytes;
  final String url;

  bool get active => status == 'ACTIVE' && expires.isAfter(DateTime.now());

  bool get unlimitedTime => expires.toUtc().year >= 2099;
  bool get canRenew =>
      !unlimitedTime && const {'ACTIVE', 'EXPIRED', 'LIMITED'}.contains(status);
  String get renewalUrl => '$cabinetUrl/?sub=$id&renew=1';

  bool get validLink {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        uri.path.length > 1 &&
        !uri.hasFragment;
  }
}

typedef CabinetAccount = ({int id, String label, List<KagoPlan> plans});

/// Never apply the optional relaxed certificate setting to accounts or support.
Dio kagoClient() =>
    Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 12),
        ),
      )
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..badCertificateCallback = null,
      );

class CabinetApi {
  CabinetApi({required this.namespace, Dio? client})
    : _clientDio = client ?? kagoClient();

  final Dio _clientDio;
  final String namespace;
  static const _storage = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
  String? _access;
  String? _cookies;
  String? _binding;
  String get _key => '$namespace.cabinet';
  bool get signedIn => _cookies != null;

  void close() => _clientDio.close(force: true);

  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      throw CabinetError.storage;
    }
  }

  Future<void> write(String key, String? value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      throw CabinetError.storage;
    }
  }

  Future<void> restore() async {
    _cookies = await read(_key);
  }

  Future<Response<dynamic>> _send(
    String path, {
    Json? body,
    String? method,
    bool authorized = false,
    bool sessionCookies = false,
  }) async {
    try {
      final cookies = sessionCookies ? _cookies : null;
      final response = await _clientDio.request<dynamic>(
        '$cabinetUrl/api/$path',
        data: body,
        options: Options(
          method: method ?? (body == null ? 'GET' : 'POST'),
          followRedirects: false,
          validateStatus: (_) => true,
          headers: {
            'Accept': 'application/json',
            'Origin': cabinetUrl,
            if (authorized) 'Authorization': 'Bearer $_access',
            if (cookies != null) ...{
              'Cookie': cookies,
              'X-Csrf-Token': cookies.split('cabinet_csrf_token=').last,
            },
            if (path == 'auth/telegram/actions/check' && _binding != null)
              'Cookie': 'deeplink_binding=$_binding',
          },
        ),
      );
      final status = response.statusCode ?? 0;
      if (status >= 200 && status < 300) return response;
      if (status == 429) throw CabinetError.wait;
      if (status >= 400 && status < 500) {
        if (path == 'auth/email/verify') throw CabinetError.code;
        if (path == 'auth/email/code') throw CabinetError.email;
        if (path.startsWith('auth/telegram/')) throw CabinetError.telegram;
        if (status == 401 || (status == 403 && sessionCookies)) {
          throw CabinetError.expired;
        }
      }
      throw CabinetError.unavailable;
    } on DioException {
      // No request objects, login codes or response bodies reach app logs.
      throw CabinetError.unavailable;
    }
  }

  String? _cookie(Response<dynamic> response, String name) {
    for (final line in response.headers['set-cookie'] ?? const <String>[]) {
      final cookie = Cookie.fromSetCookieValue(line);
      if (cookie.name == name && cookie.value.isNotEmpty) return cookie.value;
    }
    return null;
  }

  Future<void> _accept(Response<dynamic> response, Json data) async {
    final access = data['access_token'];
    final refresh = _cookie(response, 'cabinet_refresh_token');
    final csrf = _cookie(response, 'cabinet_csrf_token');
    if (access is! String ||
        access.isEmpty ||
        refresh == null ||
        csrf == null) {
      throw CabinetError.unavailable;
    }
    if (!signedIn) await write('$namespace.owner', null);
    _binding = null;
    _access = access;
    _cookies = 'cabinet_refresh_token=$refresh; cabinet_csrf_token=$csrf';
    await write(_key, _cookies);
  }

  Future<SignInMethods> methods() async {
    final data = (await _send('auth/methods')).data as Json;
    return (
      email: data['email'] == true && data['captcha'] == null,
      telegram: data['telegram_deeplink'] == true,
    );
  }

  Future<void> sendCode(String email, String locale) async {
    await _send('auth/email/code', body: {'email': email, 'locale': locale});
  }

  Future<void> verify(String email, String code, String locale) async {
    final response = await _send(
      'auth/email/verify',
      body: {'email': email, 'code': code, 'legal_locale': locale},
    );
    await _accept(response, response.data as Json);
  }

  Future<BotChallenge> telegram() async {
    final response = await _send(
      'auth/telegram/deeplink',
      body: {'confirm_in_bot': true},
    );
    _binding = _cookie(response, 'deeplink_binding');
    final data = response.data as Json;
    final url = Uri.parse(data['bot_url'] as String);
    final token = data['token'];
    if (url.scheme != 'https' ||
        url.origin != 'https://t.me' ||
        url.userInfo.isNotEmpty ||
        url.path.toLowerCase() != '/kago_app' ||
        token is! String ||
        token.isEmpty) {
      throw CabinetError.telegram;
    }
    return (
      url: url,
      token: token,
      expires: DateTime.now().add(Duration(seconds: data['expires_in'] as int)),
    );
  }

  Future<bool> check(
    BotChallenge challenge,
    String locale,
    bool Function() current,
  ) async {
    final response = await _send(
      'auth/telegram/actions/check',
      body: {'token': challenge.token, 'legal_locale': locale},
    );
    final session = (response.data as Json)['session'];
    if (session == null || !current()) return false;
    await _accept(response, session as Json);
    return true;
  }

  Future<void> _refresh() async {
    final response = await _send(
      'auth/refresh',
      body: {},
      sessionCookies: true,
    );
    await _accept(response, response.data as Json);
  }

  Future<Response<dynamic>> _authorizedRequest(
    String path, {
    Json? body,
    String? method,
  }) async {
    if (!signedIn) throw CabinetError.expired;
    Future<Response<dynamic>> send() =>
        _send(path, authorized: true, body: body, method: method);
    if (_access == null) await _refresh();
    try {
      return await send();
    } on CabinetError catch (error) {
      if (error != CabinetError.expired) rethrow;
      await _refresh();
      return send();
    }
  }

  Future<Json> _authorized(String path, {Json? body}) async =>
      (await _authorizedRequest(path, body: body)).data as Json;

  Future<List<KagoDevice>> devices(int plan) async {
    final data = await _authorized('subscriptions/me/$plan/devices');
    return [
      for (final item in data['items'] as List)
        KagoDevice.fromJson(item as Json),
    ];
  }

  Future<void> removeDevice(int plan, KagoDevice device) async {
    await _authorizedRequest(
      'subscriptions/me/$plan/devices/${Uri.encodeComponent(device._id)}',
      method: 'DELETE',
    );
  }

  Future<CabinetAccount> account() async {
    final me = await _authorized('users/me');
    final data = await _authorized('subscriptions/me');
    final plans = [
      for (final item in data['items'] as List) KagoPlan.fromJson(item as Json),
    ];
    return (
      id: me['id'] as int,
      label: (me['email'] ?? me['name']) as String,
      plans: plans,
    );
  }

  Future<String> supportTicket({int? subscriptionId}) async {
    final data = await _authorized(
      'support/intergram/session',
      body: {'subscription_id': ?subscriptionId},
    );
    final ticket = data['ticket'];
    if (ticket is! String || ticket.isEmpty) throw CabinetError.unavailable;
    return ticket;
  }

  String get _guestKey => '$namespace.support.guest';

  Future<String> guestConversation() async {
    final saved = await read(_guestKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await write(_guestKey, id);
    return id;
  }

  Future<void> clearGuestConversation() => write(_guestKey, null);

  Future<void> logout({bool revoke = true}) async {
    try {
      if (revoke && signedIn) {
        await _send('auth/logout', body: {}, sessionCookies: true);
      }
    } catch (_) {
      // Signing out of this device is possible offline.
    } finally {
      _access = null;
      _binding = null;
      await write(_key, null);
      _cookies = null;
    }
  }

  // Only subscriptions created here belong to this account. A manually
  // imported matching URL must remain untouched on link rotation and logout.
  Future<Map<int, ProfileBinding>> bindings(int user) async {
    final saved = await read('$_key.profiles.$user');
    if (saved == null) return {};
    return (jsonDecode(saved) as Json).map(
      (id, entry) => MapEntry(int.parse(id), (
        id: entry['id'] as int,
        digest: entry['digest'] as String,
      )),
    );
  }

  Future<void> saveBindings(int user, Map<int, ProfileBinding> entries) =>
      write(
        '$_key.profiles.$user',
        entries.isEmpty
            ? null
            : jsonEncode({
                for (final MapEntry(:key, :value) in entries.entries)
                  '$key': {'id': value.id, 'digest': value.digest},
              }),
      );
}

typedef ProfileBinding = ({int id, String digest});
