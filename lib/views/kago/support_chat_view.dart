import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/kago/account.dart';
import 'package:fl_clash/features/kago/cabinet.dart';
import 'package:fl_clash/features/kago/support_chat.dart';
import 'package:fl_clash/services/telemetry/telemetry_service.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final supportChatProvider = Provider.autoDispose.family<SupportChat, PlanRef?>((
  ref,
  plan,
) {
  final (signedIn, user) = ref.watch(
    kagoProvider.select((s) => (s.signedIn, s.account?.id)),
  );
  final account = ref.read(kagoProvider.notifier);
  final chat = SupportChat(
    signedIn: signedIn,
    identity: () =>
        account.supportIdentity(signedIn: signedIn, user: user, plan: plan),
  );
  ref.onDispose(chat.dispose);
  return chat..connect();
});

class SupportChatView extends ConsumerWidget {
  const SupportChatView({super.key, this.plan});
  final PlanRef? plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final selected = plan;
    final name = selected == null
        ? null
        : ref.watch(kagoProvider.select((state) => state.plan(selected)?.name));
    if (selected != null && name == null) {
      return CommonScaffold(
        title: l.kagoChat,
        body: Center(child: Text(l.kagoInactive)),
      );
    }
    final chat = ref.watch(supportChatProvider(selected));
    return CommonScaffold(
      title: l.kagoChat,
      resizeToAvoidBottomInset: true,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.openExternal,
          tooltip: l.kagoChatTelegram,
          onPressed: () => dialogs.openUrl(kagoSupport),
        ),
      ],
      body: Builder(
        builder: (context) => Padding(
          padding: EdgeInsets.only(
            top: context.contentTopPadding,
            bottom: context.bottomInset,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: _Conversation(
                key: ObjectKey(chat),
                chat: chat,
                planName: name,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Conversation extends StatefulWidget {
  const _Conversation({super.key, required this.chat, this.planName});
  final SupportChat chat;
  final String? planName;

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  final _draft = TextEditingController();
  late final ScrollController _scroll = sheetScrollController(context);
  final _focus = FocusNode();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    telemetry.track(AnalyticsEvent.supportOpen);
    _lifecycle = AppLifecycleListener(onResume: widget.chat.connect);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _draft.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    if (!widget.chat.send(_draft.text)) return;
    _draft.clear();
    _focus.requestFocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final l = context.appLocalizations;
    final colors = context.colorScheme;
    return ListenableBuilder(
      listenable: chat,
      builder: (context, _) {
        final status = switch (chat.status) {
          ChatStatus.connecting => l.connecting,
          ChatStatus.ready => chat.waiting ? l.kagoChatWaiting : l.connected,
          ChatStatus.offline => switch (chat.error) {
            CabinetError.storage => l.kagoStorageError,
            CabinetError.expired => l.kagoExpired,
            CabinetError.wait => l.kagoWait,
            _ => l.disconnected,
          },
        };
        final offline = chat.status == ChatStatus.offline;
        final messages = chat.messages;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        '${widget.planName ?? (chat.signedIn ? l.kagoAccount : l.kagoChatGuest)} · $status',
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(
                              color: offline
                                  ? colors.error
                                  : colors.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                  if (offline)
                    TextButton(onPressed: chat.connect, child: Text(l.retry)),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                reverse: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                itemCount: messages.length + 1,
                itemBuilder: (context, index) {
                  if (index == messages.length) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 24,
                      ),
                      child: Column(
                        spacing: 8,
                        children: [
                          GlyphIcon(
                            AppGlyphs.support,
                            size: 36,
                            color: colors.primary,
                          ),
                          Text(
                            l.kagoChatHello,
                            style: AppTextStyle.title3.of(
                              context,
                              emphasized: true,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            l.kagoChatHint,
                            textAlign: TextAlign.center,
                            style: AppTextStyle.subheadline
                                .of(context)
                                .copyWith(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    );
                  }
                  final message = messages[messages.length - 1 - index];
                  return _Bubble(
                    message: message,
                    retry: chat.ready ? () => chat.retry(message) : null,
                  );
                },
              ),
            ),
            if (offline && MediaQuery.viewInsetsOf(context).bottom == 0)
              TextButton(
                onPressed: () => dialogs.openUrl(kagoSupport),
                child: Text(l.kagoChatTelegram),
              )
            else if (chat.ready && !chat.withOperator)
              ValueListenableBuilder(
                valueListenable: _draft,
                builder: (_, value, _) {
                  if (value.text.isNotEmpty ||
                      messages.lastOrNull?.text == l.kagoChatRequest) {
                    return const SizedBox.shrink();
                  }
                  return TextButton(
                    onPressed: () {
                      _draft.text = l.kagoChatRequest;
                      _focus.requestFocus();
                    },
                    child: Text(l.kagoChatHuman),
                  );
                },
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _draft,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      textInputAction: TextInputAction.send,
                      onEditingComplete: _send,
                      decoration: InputDecoration(
                        hintText: l.kagoChatMessage,
                        counterText: '',
                      ),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _draft,
                    builder: (_, value, _) => IconButton.filled(
                      tooltip: l.send,
                      onPressed:
                          chat.ready &&
                              value.text.trim().isNotEmpty &&
                              value.text.trim().length <= 4000
                          ? _send
                          : null,
                      icon: const GlyphIcon(AppGlyphs.send, fill: 1),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.retry});

  final SupportMessage message;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final colors = context.colorScheme;
    final mine = message.mine;
    final time = TimeOfDay.fromDateTime(message.time).format(context);
    final stamp = DateUtils.isSameDay(message.time, DateTime.now())
        ? time
        : '${MaterialLocalizations.of(context).formatShortDate(message.time)} · $time';
    if (message.from == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          message.delivery == Delivery.failed ? l.kagoChatFailed : message.text,
          textAlign: TextAlign.center,
          style: AppTextStyle.footnote.of(context),
        ),
      );
    }
    final ink = mine ? colors.onPrimaryContainer : colors.onSurface;
    return Padding(
      padding: EdgeInsets.only(
        left: mine ? 36 : 0,
        right: mine ? 0 : 36,
        bottom: 8,
      ),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: AppShape.lg,
            color: mine ? colors.primaryContainer : colors.surfaceContainerHigh,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                if (!mine)
                  Text(
                    message.name ?? 'KAGO',
                    style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: colors.primary),
                  ),
                SelectableText(
                  message.text,
                  style: AppTextStyle.body.of(context).copyWith(color: ink),
                ),
                Wrap(
                  spacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      stamp,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: ink),
                    ),
                    if (mine && message.delivery != Delivery.failed)
                      GlyphIcon(
                        message.delivery == Delivery.sending
                            ? AppGlyphs.clock
                            : AppGlyphs.check,
                        color: ink,
                        size: 14,
                      ),
                    if (message.delivery == Delivery.failed) ...[
                      Text(
                        l.kagoChatFailed,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: colors.error),
                      ),
                      TextButton(onPressed: retry, child: Text(l.retry)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
