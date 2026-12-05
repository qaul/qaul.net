import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/design_components/chat/chat_inline_text.dart';
import 'package:qaul_components/design_components/chat/qaul_chat_bubble.dart';

void main() {
  testWidgets('opens a link on tap but not on a long press', (tester) async {
    Uri? opened;
    var pointerDown = false;
    var pointerUp = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Listener(
            onPointerDown: (_) => pointerDown = true,
            onPointerUp: (_) => pointerUp = true,
            child: ChatLinkHandler(
              onOpenLink: (uri) => opened = uri,
              child: const ChatInlineRichText(
                text: ChatInlineText(
                  text: 'www.example.org',
                  style: TextStyle(fontSize: 20),
                  linkColor: Colors.blue,
                  codeBackgroundColor: Colors.grey,
                ),
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
        ),
      ),
    );

    final text = find.byType(ChatInlineRichText);
    await tester.longPress(text);
    await tester.pumpAndSettle();
    expect(opened, isNull);
    expect(pointerDown && pointerUp, isTrue);
    await tester.tap(text);
    await tester.pumpAndSettle();
    expect(opened, Uri.parse('https://www.example.org'));
  });

  test('renders formatting and preserves mentions', () {
    final span = const ChatInlineText(
      text: '*hello @Ada* and `code`',
      style: TextStyle(color: Colors.white),
      linkColor: Colors.blue,
      codeBackgroundColor: Colors.grey,
      mentionLabels: ['Ada'],
    ).toSpan();
    expect(span.toPlainText(), 'hello @Ada and code');
    final bold = span.children!.first as TextSpan;
    expect(bold.style!.fontWeight, FontWeight.bold);
    final mention = bold.children!.last as TextSpan;
    expect(mention.text, '@Ada');
    expect(mention.style!.fontWeight, FontWeight.w700);
    final code = span.children!.last as TextSpan;
    expect(code.style!.fontFamily, 'monospace');
    expect(code.style!.backgroundColor, isNotNull);
  });

  testWidgets('formats text and media captions in both themes and directions', (
    tester,
  ) async {
    final now = DateTime(2026, 4, 12);
    for (final brightness in Brightness.values) {
      for (final type in MessageType.values) {
        for (final media in [false, true]) {
          final message = QaulChatBubbleMessage(
            content: '*bold* _italic_ ~strike~ `code` https://example.org',
            sentAt: now,
            receivedAt: now,
            status: MessageStatus.sent,
            messageType: type,
            edges: const [],
          );
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: Scaffold(
                body: media
                    ? QaulChatBubble.media(
                        message: message,
                        clock: now,
                        child: const SizedBox(width: 100, height: 100),
                      )
                    : QaulChatBubble(message: message, clock: now),
              ),
            ),
          );
          final rendered = tester.widget<RichText>(
            find.descendant(
              of: find.byType(ChatInlineRichText),
              matching: find.byType(RichText),
            ),
          );
          expect(
            rendered.text.toPlainText(),
            'bold italic strike code https://example.org',
          );
        }
      }
    }
  });
}
