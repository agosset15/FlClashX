import 'package:fl_clash/features/kago/support_chat.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/kago/support_chat_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

class _Chat extends SupportChat {
  _Chat() : super(signedIn: false, identity: () async => 'unused');

  void disconnect() {
    status = ChatStatus.offline;
    notifyListeners();
  }
}

void main() {
  testWidgets('handoff fills a draft and offline mode keeps it for retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chat = _Chat()..status = ChatStatus.ready;
    final container = ProviderContainer(
      overrides: [supportChatProvider(null).overrideWithValue(chat)],
    );
    globalState.container = container;
    addTearDown(container.dispose);
    addTearDown(chat.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: SupportChatView()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Guest · Connected'), findsOneWidget);
    await tester.tap(find.text('Talk to a person'));
    await tester.pumpAndSettle();
    expect(find.text('Please call a human operator.'), findsOneWidget);
    expect(chat.messages, isEmpty);
    chat.messages.add(
      SupportMessage(
        'old',
        'Saved reply',
        'admin',
        DateTime.now(),
        name: 'Alex',
      ),
    );
    chat.disconnect();
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Open support in Telegram'), findsOneWidget);
    expect(find.text('Please call a human operator.'), findsOneWidget);
    expect(find.text('Alex'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
