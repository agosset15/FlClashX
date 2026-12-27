part of 'account_view.dart';

class _SignIn extends ConsumerStatefulWidget {
  const _SignIn();

  @override
  ConsumerState<_SignIn> createState() => _SignInState();
}

class _SignInState extends ConsumerState<_SignIn> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _working = false;
  Attempt? _telegramAttempt;
  void _cancelLogin() {
    _telegramAttempt?.end(
      AnalyticsEvent.authCancelled,
      failure: Failure.cancelled,
    );
    _telegramAttempt = null;
  }

  BotChallenge? _challenge;
  CabinetError? _error;
  Timer? _timer;
  DateTime? _resendAt;

  String get _locale =>
      Localizations.localeOf(context).languageCode == 'ru' ? 'ru' : 'en';

  @override
  void dispose() {
    _cancelLogin();
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _attempt(Future<void> Function() operation) async {
    if (_working || ref.read(kagoProvider).busy) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await operation();
    } catch (error) {
      if (mounted) {
        _error = error is CabinetError ? error : CabinetError.unavailable;
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _send() => _attempt(() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      throw CabinetError.email;
    }
    if (_resendAt?.isAfter(DateTime.now()) == true) throw CabinetError.wait;
    // Switching to email cancels polling, but keeps the guest tunnel.
    _cancelLogin();
    _timer?.cancel();
    _challenge = null;
    await ref.read(cabinetProvider).sendCode(email, _locale);
    if (!mounted) return;
    _sent = true;
    _code.clear();
    const delay = Duration(minutes: 1);
    _resendAt = DateTime.now().add(delay);
    _timer = Timer(delay, () => setState(() => _resendAt = null));
  });

  Future<void> _verify() => _attempt(() async {
    if (_code.text.length != 6) throw CabinetError.code;
    await ref
        .read(kagoProvider.notifier)
        .verify(_email.text.trim(), _code.text, _locale);
  });

  Future<void> _telegram() => _attempt(() async {
    _cancelLogin();
    final attempt = _telegramAttempt = telemetry.attempt(
      Operation.authLogin,
      AnalyticsEvent.authStarted,
      method: LoginMethod.telegram,
    );
    final BotChallenge challenge;
    try {
      challenge = await ref.read(cabinetProvider).telegram();
    } catch (e, s) {
      final failure = accountFailure(e);
      attempt.end(AnalyticsEvent.authFailed, failure: failure);
      telemetry.capture(e, s, Operation.authLogin, failure: failure);
      rethrow;
    }
    if (!mounted) return;
    _challenge = challenge;
    _scheduleCheck(challenge);
    unawaited(_open(context, challenge.url.toString()));
  });

  void _scheduleCheck(BotChallenge challenge, [int retries = 0]) {
    bool current() => mounted && _challenge == challenge;
    _timer = Timer(const Duration(milliseconds: 2500), () async {
      if (!current()) return;
      if (DateTime.now().isAfter(challenge.expires)) {
        setState(() {
          _telegramAttempt?.end(
            AnalyticsEvent.authFailed,
            failure: Failure.timeout,
          );
          _error = CabinetError.telegram;
          _challenge = null;
        });
        return;
      }
      await ref
          .read(kagoProvider.notifier)
          .check(
            challenge,
            _locale,
            current,
            telegramAttempt: _telegramAttempt,
          );
      if (!current()) return;
      final state = ref.read(kagoProvider);
      if (state.signedIn) return;
      if (state.error == null) {
        _scheduleCheck(challenge);
      } else if (state.error == CabinetError.unavailable && retries < 3) {
        _scheduleCheck(challenge, retries + 1);
      } else {
        _telegramAttempt?.end(
          AnalyticsEvent.authFailed,
          failure: accountFailure(state.error!),
        );
        setState(() => _challenge = null);
      }
    });
  }

  void _back() {
    _cancelLogin();
    _timer?.cancel();
    setState(() {
      _challenge = null;
      _resendAt = null;
      _sent = false;
      _code.clear();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final methods = ref.watch(signInMethodsProvider);
    final busy =
        _working || ref.watch(kagoProvider.select((value) => value.busy));
    final challenge = _challenge;
    final enabled = methods.value;
    final guest = ref.watch(guestVpnProvider);
    final connected = guest == GuestVpnState.connected;
    final VoidCallback? signIn = challenge != null
        ? () => _open(context, challenge.url.toString())
        : busy
        ? null
        : _telegram;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: ShapeDecoration(
        shape: AppShape.lg,
        color: DashboardColors.of(context).card,
        shadows: DashboardShadows.e1(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text(
            l.kagoLogin,
            style: AppTextStyle.title2.of(context, emphasized: true),
          ),
          if (enabled == null && methods.isLoading)
            const LinearProgressIndicator()
          else if (enabled == null || (!enabled.email && !enabled.telegram))
            _Failure(
              CabinetError.unavailable,
              retry: () => ref.invalidate(signInMethodsProvider),
            )
          else if (_sent) ...[
            if (connected) _GuestVpnPrompt(state: guest),
            Text(l.kagoSent(_email.text.trim())),
            TextField(
              controller: _code,
              autofocus: true,
              enabled: !busy,
              autocorrect: false,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: InputDecoration(labelText: l.kagoCode),
              onSubmitted: (_) => _verify(),
            ),
            FilledButton(
              onPressed: busy ? null : _verify,
              child: Text(l.kagoLogin),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: busy ? null : _back,
                  child: Text(l.cancel),
                ),
                TextButton(
                  onPressed: busy || _resendAt != null ? null : _send,
                  child: Text(l.kagoResend),
                ),
              ],
            ),
          ] else ...[
            if (enabled.telegram) ...[
              if (challenge != null) Text(l.kagoConfirm),
              if (!connected)
                FilledButton(
                  onPressed: signIn,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  child: Text(l.kagoTelegram),
                ),
              _GuestVpnPrompt(state: guest, signIn: signIn, showSignIn: true),
              if (challenge != null)
                TextButton(onPressed: _back, child: Text(l.cancel)),
            ],
            if (enabled.email) ...[
              TextField(
                controller: _email,
                enabled: !busy,
                autocorrect: false,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(
                  labelText: l.kagoEmail,
                  hintText: 'name@example.com',
                ),
                onSubmitted: (_) => _send(),
              ),
              FilledButton.tonal(
                onPressed: busy ? null : _send,
                child: Text(l.kagoSend),
              ),
            ],
          ],
          if (_error case final error?) _Failure(error),
          if (busy && challenge == null) const LinearProgressIndicator(),
          Text(l.kagoIntro, style: AppTextStyle.footnote.of(context)),
          Text(l.kagoNotice, style: AppTextStyle.footnote.of(context)),
          Wrap(
            children: [
              TextButton(
                onPressed: () => _open(context, 'https://usekago.net/terms'),
                child: Text(l.kagoTerms),
              ),
              TextButton(
                onPressed: () => _open(context, 'https://usekago.net/privacy'),
                child: Text(l.kagoPrivacy),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GuestVpnPrompt extends ConsumerWidget {
  const _GuestVpnPrompt({
    required this.state,
    this.signIn,
    this.showSignIn = false,
  });

  final GuestVpnState state;
  final VoidCallback? signIn;
  final bool showSignIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colors = DashboardColors.of(context);
    final connected = state == GuestVpnState.connected;
    final failure = switch (state) {
      GuestVpnState.failed => l.kagoVpnFailed,
      GuestVpnState.occupied => l.kagoVpnBusy,
      _ => null,
    };
    final controller = ref.read(guestVpnProvider.notifier);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: ShapeDecoration(
        shape: AppShape.md,
        color: connected ? colors.okContainer : colors.tone,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              connected ? '🟢 ${l.kagoVpnConnected}' : l.kagoVpnHelp,
              style: AppTextStyle.headline.of(context, emphasized: true),
            ),
          ),
          if (connected) ...[
            if (showSignIn) ...[
              Text(l.kagoVpnReady, style: AppTextStyle.subheadline.of(context)),
              FilledButton(onPressed: signIn, child: Text(l.kagoTelegram)),
            ],
            TextButton(
              onPressed: controller.disconnect,
              child: Text(l.kagoVpnDisconnect),
            ),
          ] else ...[
            Text(l.kagoVpnHint, style: AppTextStyle.subheadline.of(context)),
            if (failure != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  failure,
                  style: TextStyle(color: context.colorScheme.error),
                ),
              ),
            if (state == GuestVpnState.downloading ||
                state.ownsCore ||
                state == GuestVpnState.restoring)
              const LinearProgressIndicator()
            else
              OutlinedButton(
                onPressed: controller.connect,
                child: Text(failure == null ? l.kagoVpnConnect : l.retry),
              ),
          ],
        ],
      ),
    );
  }
}
