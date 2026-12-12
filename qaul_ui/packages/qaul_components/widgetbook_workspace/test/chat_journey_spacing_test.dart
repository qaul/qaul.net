import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/chat/qaul_chat_bubble.dart';
import 'package:qaul_components_widgetbook/use_cases/design/chat/chat_journey.dart';

void main() {
  testWidgets('baseline aligns the message edge with the composer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Builder(builder: buildChatJourneyBaselineUseCase)),
      ),
    );
    await tester.pumpAndSettle();
    final bubble = find.descendant(
      of: find
          .byWidgetPredicate(
            (widget) =>
                widget is QaulChatBubble &&
                widget.message.content == 'Chatpartner is answering',
          )
          .first,
      matching: find.byKey(QaulChatBubble.surfaceKey),
    );
    final composer = find
        .byKey(const ValueKey('chat-footer-composer-pill'))
        .first;
    expect(bubble, findsOneWidget);
    expect(
      tester.getRect(bubble).left,
      closeTo(tester.getRect(composer).left, 0.1),
    );
  });
}
