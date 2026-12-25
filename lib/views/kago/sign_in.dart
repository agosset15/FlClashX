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
  BotChallenge? _challenge;
  CabinetError? _error;
  Timer? _timer;
  DateTime? _resendAt;

  String get _locale =>
      Localizations.localeOf(context).languageCode == 'ru' ? 'ru' : 'en';

  @override
  void dispose() {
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
    final challenge = await ref.read(cabinetProvider).telegram();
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
          _error = CabinetError.telegram;
          _challenge = null;
        });
        return;
      }
      await ref.read(kagoProvider.notifier).check(challenge, _locale, current);
      if (!current()) return;
      final state = ref.read(kagoProvider);
      if (state.signedIn) return;
      if (state.error == null) {
        _scheduleCheck(challenge);
      } else if (state.error == CabinetError.unavailable && retries < 3) {
        _scheduleCheck(challenge, retries + 1);
      } else {
        setState(() => _challenge = null);
      }
    });
  }

  void _back() {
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
          Text(l.kagoIntro, style: AppTextStyle.callout.of(context)),
          if (enabled == null && methods.isLoading)
            const LinearProgressIndicator()
          else if (enabled == null || (!enabled.email && !enabled.telegram))
            _Failure(
              CabinetError.unavailable,
              retry: () => ref.invalidate(signInMethodsProvider),
            )
          else if (challenge != null) ...[
            Text(l.kagoConfirm),
            FilledButton(
              onPressed: () => _open(context, challenge.url.toString()),
              child: const Text('Telegram'),
            ),
            TextButton(onPressed: _back, child: Text(l.cancel)),
          ] else if (_sent) ...[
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
            if (enabled.telegram)
              FilledButton(
                onPressed: busy ? null : _telegram,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(l.kagoTelegram),
              ),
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
