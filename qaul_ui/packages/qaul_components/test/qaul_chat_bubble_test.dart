import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/qaul_components.dart';

Finder _findTimestampText(WidgetTester tester) {
  return find.byWidgetPredicate(
    (w) =>
        w is Text &&
        (w.data == null ||
            w.data!.contains('min') ||
            w.data!.contains(':') ||
            w.data!.contains('Now') ||
            w.data!.contains('day')),
  );
}

Finder _findMessageRichText(String content) {
  return find.byWidgetPredicate(
    (widget) =>
        widget is RichText && widget.text.toPlainText().trim() == content,
  );
}

const _kBubbleGoldenKey = ValueKey('chat-bubble-golden');
const _kGoldenDiffTolerance = 0.04;

class _TolerantGoldenComparator extends LocalFileComparator {
  _TolerantGoldenComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );

    if (result.passed || result.diffPercent <= _kGoldenDiffTolerance) {
      result.dispose();
      return true;
    }

    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

QaulChatBubbleMessage _wideBubbleMessage(MessageType messageType) {
  final clock = DateTime(2026, 4, 19, 10, 53);
  return QaulChatBubbleMessage(
    content: List.filled(
      3,
      'A long message that fills the available bubble width so this layout '
      'can verify its responsive cap across every chat column size.',
    ).join(' '),
    sentAt: clock,
    receivedAt: clock,
    status: MessageStatus.read,
    messageType: messageType,
    edges: const [],
  );
}

Future<void> _pumpWideBubble(
  WidgetTester tester, {
  required double width,
  required MessageType messageType,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RepaintBoundary(
          key: _kBubbleGoldenKey,
          child: QaulChatBubble(
            message: _wideBubbleMessage(messageType),
            clock: DateTime(2026, 4, 19, 10, 53),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpWideMediaBubble(
  WidgetTester tester, {
  required double width,
  required MessageType messageType,
}) async {
  tester.view.physicalSize = Size(width, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: QaulChatBubble.media(
          // No caption: this checks the media width cap alone.
          message: _wideBubbleMessage(messageType).copyWith(content: ''),
          clock: DateTime(2026, 4, 19, 10, 53),
          child: SizedBox(width: width, height: 64),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpWideGroupMediaBubble(
  WidgetTester tester, {
  required double width,
}) async {
  tester.view.physicalSize = Size(width, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: GroupMessageShell(
          marginTop: 0,
          sender: const QaulGroupMessageSender(
            idBase58: 'group-member',
            name: 'Group member',
          ),
          showSenderName: false,
          showSenderAvatar: false,
          child: QaulChatBubble.media(
            message: _wideBubbleMessage(
              MessageType.secondary,
            ).copyWith(content: ''),
            clock: DateTime(2026, 4, 19, 10, 53),
            child: SizedBox(width: width, height: 64),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final defaultGoldenComparator = goldenFileComparator;

  setUpAll(() {
    goldenFileComparator = _TolerantGoldenComparator(
      (goldenFileComparator as LocalFileComparator).basedir.resolve(
        'qaul_chat_bubble_test.dart',
      ),
    );
  });

  tearDownAll(() {
    goldenFileComparator = defaultGoldenComparator;
  });

  group('emojiOnlyMessageCount', () {
    test('recognizes one or two standalone emoji clusters', () {
      expect(emojiOnlyMessageCount('😀'), 1);
      expect(emojiOnlyMessageCount('😀🎉'), 2);
      expect(emojiOnlyMessageCount('👩🏽‍💻'), 1);
      expect(emojiOnlyMessageCount('🇧🇷🇨🇭'), 2);
      expect(emojiOnlyMessageCount('❤️'), 1);
      expect(emojiOnlyMessageCount('⚽'), 1);
      expect(emojiOnlyMessageCount('#️⃣'), 1);
      expect(emojiOnlyMessageCount('👨‍👩‍👧'), 1);
      expect(emojiOnlyMessageCount('🏴󠁧󠁢󠁥󠁮󠁧󠁿'), 1);
      expect(emojiOnlyMessageCount('☝🏽'), 1);
    });

    test('rejects letters and symbols that are not emoji', () {
      for (final content in [
        'はい',
        'ア',
        'ㅋㅋ',
        'ㅠㅠ',
        '€',
        '€€',
        '™',
        '©',
        '→',
        '↔',
        '✓',
        '①',
        '∞',
        '«',
        '〜',
        '­',
        '❤︎',
        '🇧',
        '1',
      ]) {
        expect(emojiOnlyMessageCount(content), isNull, reason: content);
      }
    });

    test('rejects text, spaces, and three or more emoji', () {
      expect(emojiOnlyMessageCount('😀 hello'), isNull);
      expect(emojiOnlyMessageCount(' 😀'), isNull);
      expect(emojiOnlyMessageCount('😀🎉❤️'), isNull);
    });
  });

  group('computeChatBubbleDisplayItems', () {
    test('links messages from same sender and same minute', () {
      final base = DateTime(2026, 4, 19, 19, 23);

      final messages = [
        QaulChatBubbleMessage(
          content: 'first',
          sentAt: base,
          receivedAt: base,
          status: MessageStatus.read,
          messageType: MessageType.primary,
          edges: const [],
        ),
        QaulChatBubbleMessage(
          content: 'middle',
          sentAt: base,
          receivedAt: base,
          status: MessageStatus.read,
          messageType: MessageType.primary,
          edges: const [],
        ),
        QaulChatBubbleMessage(
          content: 'last',
          sentAt: base,
          receivedAt: base,
          status: MessageStatus.read,
          messageType: MessageType.primary,
          edges: const [],
        ),
      ];

      final items = computeChatBubbleDisplayItems(
        messages,
        layoutMode: ChatRenderMode.direct,
      );
      expect(items, hasLength(3));

      expect(items[0].message.edges, const [TailEdge.bottomEnd]);
      expect(items[1].message.edges, const [
        TailEdge.topEnd,
        TailEdge.bottomEnd,
      ]);
      expect(items[2].message.edges, const [TailEdge.topEnd]);

      expect(items[0].showTimestamp, isFalse);
      expect(items[1].showTimestamp, isFalse);
      expect(items[2].showTimestamp, isTrue);

      expect(items[0].marginTop, 0.0);
      expect(items[1].marginTop, kChatBubbleLinkedGap);
      expect(items[2].marginTop, kChatBubbleLinkedGap);
    });

    test('does not link messages from different sender or minute', () {
      final base = DateTime(2026, 4, 19, 19, 23);

      final messages = [
        QaulChatBubbleMessage(
          content: 'primary',
          sentAt: base,
          receivedAt: base,
          status: MessageStatus.sent,
          messageType: MessageType.primary,
          edges: const [],
        ),
        QaulChatBubbleMessage(
          content: 'primary later',
          sentAt: base.add(const Duration(minutes: 1)),
          receivedAt: base.add(const Duration(minutes: 1)),
          status: MessageStatus.sent,
          messageType: MessageType.primary,
          edges: const [],
        ),
        QaulChatBubbleMessage(
          content: 'secondary same minute as second',
          sentAt: base.add(const Duration(minutes: 1)),
          receivedAt: base.add(const Duration(minutes: 1)),
          status: MessageStatus.sent,
          messageType: MessageType.secondary,
          edges: const [],
        ),
      ];

      final items = computeChatBubbleDisplayItems(
        messages,
        layoutMode: ChatRenderMode.direct,
      );
      expect(items, hasLength(3));

      expect(items[0].message.edges, const [TailEdge.bottomEnd]);
      expect(items[1].message.edges, const [TailEdge.bottomEnd]);
      expect(items[2].message.edges, const [TailEdge.bottomStart]);

      expect(items[0].showTimestamp, isTrue);
      expect(items[1].showTimestamp, isTrue);
      expect(items[2].showTimestamp, isTrue);

      expect(items[0].marginTop, 0.0);
      expect(items[1].marginTop, kChatBubbleSeparatedGap);
      expect(items[2].marginTop, kChatBubbleSeparatedGap);
    });

    test(
      'group layout: edges/timestamps match direct; 4px vertical only for same '
      'participant streak, 12px when switching me vs others',
      () {
        final base = DateTime(2026, 4, 19, 19, 23);

        final messages = [
          QaulChatBubbleMessage(
            content: 'primary',
            sentAt: base,
            receivedAt: base,
            status: MessageStatus.sent,
            messageType: MessageType.primary,
            edges: const [],
          ),
          QaulChatBubbleMessage(
            content: 'primary later',
            sentAt: base.add(const Duration(minutes: 1)),
            receivedAt: base.add(const Duration(minutes: 1)),
            status: MessageStatus.sent,
            messageType: MessageType.primary,
            edges: const [],
          ),
          QaulChatBubbleMessage(
            content: 'secondary same minute as second',
            sentAt: base.add(const Duration(minutes: 1)),
            receivedAt: base.add(const Duration(minutes: 1)),
            status: MessageStatus.sent,
            messageType: MessageType.secondary,
            edges: const [],
          ),
        ];

        final directItems = computeChatBubbleDisplayItems(
          messages,
          layoutMode: ChatRenderMode.direct,
        );
        final groupItems = computeChatBubbleDisplayItems(
          messages,
          layoutMode: ChatRenderMode.group,
        );

        for (var i = 0; i < 3; i++) {
          expect(groupItems[i].message.edges, directItems[i].message.edges);
          expect(groupItems[i].showTimestamp, directItems[i].showTimestamp);
        }

        expect(directItems[1].marginTop, kChatBubbleSeparatedGap);
        expect(directItems[2].marginTop, kChatBubbleSeparatedGap);
        expect(groupItems[1].marginTop, kChatBubbleLinkedGap);
        expect(groupItems[2].marginTop, kChatBubbleSeparatedGap);
      },
    );
  });

  group('formatQaulChatBubbleTime', () {
    test('relative minutes uses clock, not wall time', () {
      final clock = DateTime(2026, 6, 1, 12, 0);
      final sent = clock.subtract(const Duration(minutes: 5));
      final m = QaulChatBubbleMessage(
        content: 'x',
        sentAt: sent,
        receivedAt: sent,
        status: MessageStatus.sent,
        messageType: MessageType.primary,
        edges: const [],
      );
      expect(formatQaulChatBubbleTime(m, clock), '5 min');
    });
  });

  group('QaulChatBubble timestamp formatting', () {
    testWidgets('shows minutes when sent less than an hour before clock', (
      tester,
    ) async {
      final clock = DateTime(2026, 6, 1, 12, 0);
      final fiveMinutesAgo = clock.subtract(const Duration(minutes: 5));

      final message = QaulChatBubbleMessage(
        content: 'recent message',
        sentAt: fiveMinutesAgo,
        receivedAt: fiveMinutesAgo,
        status: MessageStatus.sent,
        messageType: MessageType.primary,
        edges: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: QaulChatBubble(
              message: message,
              clock: clock,
              showTimestamp: true,
            ),
          ),
        ),
      );

      expect(find.text('5 min'), findsOneWidget);
    });

    testWidgets(
      'shows absolute time when sent more than an hour before clock',
      (tester) async {
        final clock = DateTime(2026, 6, 1, 12, 0);
        final ninetyMinutesAgo = clock.subtract(const Duration(minutes: 90));

        final message = QaulChatBubbleMessage(
          content: 'older message',
          sentAt: ninetyMinutesAgo,
          receivedAt: ninetyMinutesAgo,
          status: MessageStatus.sent,
          messageType: MessageType.primary,
          edges: const [],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: QaulChatBubble(
                message: message,
                clock: clock,
                showTimestamp: true,
              ),
            ),
          ),
        );

        final timestampText = tester.widget<Text>(
          _findTimestampText(tester).first,
        );
        final label = timestampText.data ?? '';
        expect(label.contains('min'), isFalse);
        expect(label.contains(':'), isTrue);
      },
    );

    testWidgets(
      'sender (primary) read message shows sent time + days when received later',
      (tester) async {
        final clock = DateTime(2026, 4, 21, 16, 0);
        final sentAt = DateTime(2026, 4, 19, 14, 50);
        final receivedAt = DateTime(2026, 4, 20, 15, 50);

        final message = QaulChatBubbleMessage(
          content: 'hello',
          sentAt: sentAt,
          receivedAt: receivedAt,
          status: MessageStatus.read,
          messageType: MessageType.primary,
          edges: const [],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: QaulChatBubble(
                message: message,
                clock: clock,
                showTimestamp: true,
              ),
            ),
          ),
        );

        final timestampText = tester.widget<Text>(
          _findTimestampText(tester).first,
        );
        final label = timestampText.data ?? '';
        expect(label.contains('+ 1 day'), isTrue);
      },
    );

    testWidgets(
      'receiver (secondary) read message shows received time + days ago',
      (tester) async {
        final clock = DateTime(2026, 4, 21, 16, 0);
        final sentAt = DateTime(2026, 4, 19, 14, 50);
        final receivedAt = DateTime(2026, 4, 20, 15, 50);

        final message = QaulChatBubbleMessage(
          content: 'hello',
          sentAt: sentAt,
          receivedAt: receivedAt,
          status: MessageStatus.read,
          messageType: MessageType.secondary,
          edges: const [],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: QaulChatBubble(
                message: message,
                clock: clock,
                showTimestamp: true,
              ),
            ),
          ),
        );

        final timestampText = tester.widget<Text>(
          _findTimestampText(tester).first,
        );
        final label = timestampText.data ?? '';
        expect(label.contains('1 day ago'), isTrue);
      },
    );

    testWidgets('read message same day has no days suffix', (tester) async {
      final clock = DateTime(2026, 4, 19, 18, 0);
      final sameDay = DateTime(2026, 4, 19, 14, 50);
      final receivedSameDay = DateTime(2026, 4, 19, 15, 50);

      final message = QaulChatBubbleMessage(
        content: 'hello',
        sentAt: sameDay,
        receivedAt: receivedSameDay,
        status: MessageStatus.read,
        messageType: MessageType.primary,
        edges: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: QaulChatBubble(
              message: message,
              clock: clock,
              showTimestamp: true,
            ),
          ),
        ),
      );

      final timestampText = tester.widget<Text>(
        _findTimestampText(tester).first,
      );
      final label = timestampText.data ?? '';
      expect(label.contains('+ '), isFalse);
      expect(label.contains(' ago'), isFalse);
    });

    testWidgets('sent (not read) message has no days suffix', (tester) async {
      final clock = DateTime(2026, 4, 21, 16, 0);
      final sentAt = DateTime(2026, 4, 19, 14, 50);
      final receivedAt = DateTime(2026, 4, 20, 15, 50);

      final message = QaulChatBubbleMessage(
        content: 'hello',
        sentAt: sentAt,
        receivedAt: receivedAt,
        status: MessageStatus.sent,
        messageType: MessageType.primary,
        edges: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: QaulChatBubble(
              message: message,
              clock: clock,
              showTimestamp: true,
            ),
          ),
        ),
      );

      final timestampText = tester.widget<Text>(
        _findTimestampText(tester).first,
      );
      final label = timestampText.data ?? '';
      expect(label.contains('+ 1 day'), isFalse);
      expect(label.contains(' ago'), isFalse);
    });
  });

  group('QaulChatBubble content', () {
    testWidgets('group avatar starts on the page margin', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GroupMessageShell(
              marginTop: 0,
              sender: const QaulGroupMessageSender(
                idBase58: 'member',
                name: 'Member',
              ),
              showSenderName: false,
              showSenderAvatar: true,
              child: QaulChatBubble(
                message: _wideBubbleMessage(MessageType.secondary),
                clock: DateTime(2026, 4, 19, 10, 53),
              ),
            ),
          ),
        ),
      );
      final avatar = tester.getRect(find.byType(GroupSenderAvatar));
      final bubble = tester.getRect(
        find.byKey(const ValueKey('chat-bubble-surface')),
      );
      expect(avatar.left, closeTo(kQaulPageMargin, 0.1));
      expect(bubble.left - avatar.right, closeTo(kGroupAvatarBubbleGap, 0.1));
    });
    testWidgets('caps media bubbles to 76% of each message column', (
      tester,
    ) async {
      for (final width in [360.0, 768.0, 1440.0]) {
        for (final type in MessageType.values) {
          await _pumpWideMediaBubble(tester, width: width, messageType: type);

          final bubble = tester.getRect(
            find.byKey(const ValueKey('chat-bubble-surface')),
          );
          final expectedWidth = width * ChatBubbleStyle.maxWidthFraction;
          const gutter = ChatBubbleStyle.horizontalGutter;
          expect(bubble.width, closeTo(expectedWidth, 1));
          if (type == MessageType.primary) {
            expect(bubble.right, closeTo(width - gutter, 1));
          } else {
            expect(bubble.left, closeTo(gutter, 1));
          }
        }
      }
    });

    testWidgets('uses the group message column for the same 76% cap', (
      tester,
    ) async {
      for (final width in [360.0, 768.0, 1440.0]) {
        await _pumpWideGroupMediaBubble(tester, width: width);

        final bubble = tester.getRect(
          find.byKey(const ValueKey('chat-bubble-surface')),
        );
        // GroupMessageShell puts the avatar on the page margin, then the
        // avatar-bubble gap; the bubble adds no gutter of its own there.
        final groupMessageColumnWidth =
            width -
            kQaulPageMargin -
            GroupSenderAvatar.size -
            kGroupAvatarBubbleGap;
        expect(
          bubble.width,
          closeTo(
            groupMessageColumnWidth * ChatBubbleStyle.maxWidthFraction,
            1,
          ),
        );
      }
    });

    for (final width in [360, 768, 1440]) {
      testWidgets('matches the $width px responsive bubble golden', (
        tester,
      ) async {
        await _pumpWideBubble(
          tester,
          width: width.toDouble(),
          messageType: MessageType.primary,
        );

        await expectLater(
          find.byKey(_kBubbleGoldenKey),
          matchesGoldenFile('goldens/chat_bubble_width_$width.png'),
        );
      });
    }

    testWidgets('enlarges messages containing only one or two emoji', (
      tester,
    ) async {
      final clock = DateTime(2026, 1, 1, 12, 0);

      Future<TextStyle?> messageStyleFor(String content) async {
        final message = QaulChatBubbleMessage(
          content: content,
          sentAt: clock,
          receivedAt: clock,
          status: MessageStatus.sent,
          messageType: MessageType.secondary,
          edges: const [],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: QaulChatBubble(
                message: message,
                clock: clock,
                showTimestamp: false,
              ),
            ),
          ),
        );

        return tester
            .widget<RichText>(_findMessageRichText(content))
            .text
            .style;
      }

      expect((await messageStyleFor('😀'))!.fontSize, 64);
      expect((await messageStyleFor('😀🎉'))!.fontSize, 48);
      expect((await messageStyleFor('😀🎉❤️'))!.fontSize, 16);
      expect((await messageStyleFor('😀 hello'))!.fontSize, 16);
    });

    testWidgets('preserves internal newlines (trim only)', (tester) async {
      final clock = DateTime(2026, 1, 1, 12, 0);
      final message = QaulChatBubbleMessage(
        content: '  line one\nline two  ',
        sentAt: clock,
        receivedAt: clock,
        status: MessageStatus.sent,
        messageType: MessageType.secondary,
        edges: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: QaulChatBubble(
              message: message,
              clock: clock,
              showTimestamp: false,
            ),
          ),
        ),
      );

      final rich = tester.widget<RichText>(find.byType(RichText).first);
      final text = rich.text.toPlainText();
      expect(text, 'line one\nline two');
    });

    testWidgets('scales message and timestamp text with chat bubble cap', (
      tester,
    ) async {
      final clock = DateTime(2026, 1, 1, 12, 0);
      final message = QaulChatBubbleMessage(
        content: 'scaled message',
        sentAt: clock,
        receivedAt: clock,
        status: MessageStatus.sent,
        messageType: MessageType.primary,
        edges: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Material(
              child: QaulChatBubble(
                message: message,
                clock: clock,
                showTimestamp: true,
              ),
            ),
          ),
        ),
      );

      final rich = tester.widget<RichText>(find.byType(RichText).first);
      final timestampText = tester.widget<Text>(find.text('Now'));

      expect(
        rich.textScaler.scale(ChatBubbleStyle.textStyle.fontSize!),
        moreOrLessEquals(
          ChatBubbleStyle.textStyle.fontSize! * kChatBubbleMaxTextScaleFactor,
        ),
      );
      expect(
        timestampText.textScaler!.scale(ChatBubbleStyle.timeStyle.fontSize!),
        moreOrLessEquals(
          ChatBubbleStyle.timeStyle.fontSize! * kChatBubbleMaxTextScaleFactor,
        ),
      );
    });
  });

  for (final systemScale in [1.0, 2.0]) {
    testWidgets('desktop bubble zoom is not capped (system: $systemScale)', (
      tester,
    ) async {
      final clock = DateTime(2026, 1, 1, 12);
      final scaler = QaulTextScaler(
        systemTextScaler: TextScaler.linear(systemScale),
        zoom: 2.5,
      );
      for (final content in ['Zoomed message', '😀', '😀🎉']) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(390, 844),
                textScaler: scaler,
              ),
              child: Material(
                child: Center(
                  child: SizedBox(
                    width: 390,
                    child: QaulChatBubble(
                      message: QaulChatBubbleMessage(
                        content: content,
                        sentAt: clock,
                        receivedAt: clock,
                        status: MessageStatus.sent,
                        messageType: MessageType.primary,
                        edges: const [],
                      ),
                      clock: clock,
                      showTimestamp: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final expectedScale = (systemScale > 1.3 ? 1.3 : systemScale) * 2.5;
        final rich = tester.widget<RichText>(_findMessageRichText(content));
        final timestamp = tester.widget<Text>(find.text('Now'));
        expect(rich.textScaler.scale(16), closeTo(16 * expectedScale, 0.001));
        expect(
          timestamp.textScaler!.scale(11),
          closeTo(11 * expectedScale, 0.001),
        );
        expect(tester.takeException(), isNull);
      }
    });
  }

  group('QaulChatBubble reply preview', () {
    Widget app(QaulChatBubbleMessage message, DateTime clock) {
      return MaterialApp(
        home: Material(
          child: QaulChatBubble(
            message: message,
            clock: clock,
            showTimestamp: true,
          ),
        ),
      );
    }

    testWidgets('renders an outgoing reply to own message above content', (
      tester,
    ) async {
      final clock = DateTime(2026, 4, 19, 10, 53);
      final message = QaulChatBubbleMessage(
        content: 'As I said earlier...',
        sentAt: clock,
        receivedAt: clock,
        status: MessageStatus.read,
        messageType: MessageType.primary,
        edges: const [TailEdge.bottomEnd],
        replyPreview: const ChatReplyPreviewData(
          author: 'You',
          content: 'This is about quoting myself.',
        ),
      );

      await tester.pumpWidget(app(message, clock));

      expect(find.byKey(const ValueKey('chat-reply-preview')), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('This is about quoting myself.'), findsOneWidget);
      expect(_findMessageRichText('As I said earlier...'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);
      expect(find.byIcon(Icons.done_all), findsOneWidget);

      final previewPadding = tester.widget<Padding>(
        find.descendant(
          of: find.byKey(const ValueKey('chat-reply-preview')),
          matching: find.byType(Padding),
        ),
      );
      expect(
        previewPadding.padding,
        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      );
      final bubblePadding = tester.widget<Padding>(
        find.byKey(const ValueKey('chat-bubble-padding')),
      );
      expect(
        bubblePadding.padding,
        const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      );

      final bubbleRect = tester.getRect(
        find.byKey(const ValueKey('chat-bubble-surface')),
      );
      final messageRect = tester.getRect(
        _findMessageRichText('As I said earlier...'),
      );
      final statusRect = tester.getRect(find.byIcon(Icons.done_all));
      expect(messageRect.left - bubbleRect.left, 10);
      expect(bubbleRect.right - statusRect.right, 10);

      final previewTop = tester.getTopLeft(find.text('You')).dy;
      final messageTop = tester
          .getTopLeft(_findMessageRichText('As I said earlier...'))
          .dy;
      expect(previewTop, lessThan(messageTop));
    });

    testWidgets('renders an incoming reply to another user', (tester) async {
      final clock = DateTime(2026, 4, 19, 10, 53);
      final message = QaulChatBubbleMessage(
        content: 'Written in the morning',
        sentAt: clock.subtract(const Duration(minutes: 44)),
        receivedAt: clock.subtract(const Duration(minutes: 44)),
        status: MessageStatus.sent,
        messageType: MessageType.secondary,
        edges: const [TailEdge.bottomStart],
        replyPreview: const ChatReplyPreviewData(
          author: 'MaxX',
          content: 'This is a quote sent by another user.',
        ),
      );

      await tester.pumpWidget(app(message, clock));

      expect(find.text('MaxX'), findsOneWidget);
      expect(
        find.text('This is a quote sent by another user.'),
        findsOneWidget,
      );
      expect(_findMessageRichText('Written in the morning'), findsOneWidget);

      final author = tester.widget<Text>(find.text('MaxX'));
      expect(author.style!.color, Colors.black);
    });

    testWidgets('constrains and truncates a long reply excerpt', (
      tester,
    ) async {
      final clock = DateTime(2026, 4, 19, 10, 53);
      const excerpt =
          'This is a very long replied message that should remain inside the '
          'bubble and be truncated after a few lines instead of expanding the '
          'timeline row indefinitely or overflowing its horizontal bounds.';
      final message = QaulChatBubbleMessage(
        content: 'Short response',
        sentAt: clock,
        receivedAt: clock,
        status: MessageStatus.sent,
        messageType: MessageType.primary,
        edges: const [TailEdge.bottomEnd],
        replyPreview: const ChatReplyPreviewData(
          author: 'Another participant with a long name',
          content: excerpt,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 640)),
            child: Material(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 320,
                  child: QaulChatBubble(
                    message: message,
                    clock: clock,
                    showTimestamp: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(const ValueKey('chat-reply-preview'))).width,
        lessThanOrEqualTo(
          320 * ChatBubbleStyle.maxWidthFraction -
              ChatBubbleStyle.horizontalPadding * 2,
        ),
      );
      final excerptText = tester.widget<Text>(find.text(excerpt));
      expect(excerptText.maxLines, 3);
      expect(excerptText.overflow, TextOverflow.ellipsis);
    });

    testWidgets('does not render reply UI without reply data', (tester) async {
      final clock = DateTime(2026, 4, 19, 10, 53);
      final message = QaulChatBubbleMessage(
        content: 'Regular message',
        sentAt: clock,
        receivedAt: clock,
        status: MessageStatus.sent,
        messageType: MessageType.secondary,
        edges: const [TailEdge.bottomStart],
      );

      await tester.pumpWidget(app(message, clock));

      expect(find.byKey(const ValueKey('chat-reply-preview')), findsNothing);
      expect(_findMessageRichText('Regular message'), findsOneWidget);
    });

    testWidgets('keeps timestamp beside short text without reply data', (
      tester,
    ) async {
      final clock = DateTime(2026, 4, 19, 10, 53);
      final message = QaulChatBubbleMessage(
        content: 'Hi',
        sentAt: clock,
        receivedAt: clock,
        status: MessageStatus.sent,
        messageType: MessageType.secondary,
        edges: const [TailEdge.bottomStart],
      );

      await tester.pumpWidget(app(message, clock));

      final messageRect = tester.getRect(_findMessageRichText('Hi'));
      final timestampRect = tester.getRect(find.text('Now'));
      expect(
        timestampRect.left - messageRect.right,
        ChatBubbleStyle.gapBetweenTextAndDate,
      );
    });
  });

  group('QaulChatBubble media', () {
    Future<void> pumpMedia(
      WidgetTester tester, {
      required MessageType messageType,
      required Size viewport,
      required Size mediaSize,
      String content = '',
      List<String> mentionLabels = const [],
      Brightness brightness = Brightness.light,
      bool overlayTimestampOnImage = false,
      bool showTimestamp = true,
    }) {
      final clock = DateTime(2026, 1, 1, 12);
      final message = QaulChatBubbleMessage(
        content: content,
        sentAt: clock,
        receivedAt: clock,
        status: MessageStatus.sent,
        messageType: messageType,
        edges: const [],
        mentionLabels: mentionLabels,
      );

      return tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: MediaQuery(
            data: MediaQueryData(size: viewport),
            child: Material(
              child: QaulChatBubble.media(
                message: message,
                clock: clock,
                overlayTimestampOnImage: overlayTimestampOnImage,
                showTimestamp: showTimestamp,
                child: SizedBox(
                  key: const ValueKey('portrait-media'),
                  width: mediaSize.width,
                  height: mediaSize.height,
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('overlays a translucent timestamp pill on image messages', (
      tester,
    ) async {
      final pill = find.byKey(const ValueKey('chat-image-timestamp-pill'));
      final pillHeights = <double>{};
      for (final type in MessageType.values) {
        for (final caption in ['', 'Image caption']) {
          await pumpMedia(
            tester,
            messageType: type,
            viewport: const Size(390, 844),
            mediaSize: const Size(228, 152),
            content: caption,
            overlayTimestampOnImage: true,
          );
          expect(pill, findsOneWidget);
          final decoration =
              tester.widget<DecoratedBox>(pill).decoration as BoxDecoration;
          expect(decoration.color!.a, closeTo(0.5, 0.01));
          final imageRect = tester.getRect(
            find.byKey(const ValueKey('portrait-media')),
          );
          final pillRect = tester.getRect(pill);
          // Sits inside the image, tucked into its bottom-end corner.
          expect(imageRect.contains(pillRect.topLeft), isTrue);
          expect(imageRect.contains(pillRect.bottomRight), isTrue);
          expect(imageRect.right - pillRect.right, inInclusiveRange(4, 10));
          expect(imageRect.bottom - pillRect.bottom, inInclusiveRange(4, 10));
          pillHeights.add(pillRect.height);

          // The time is shown once, centred in the pill; there is no footer.
          final time = find.text('Now');
          expect(time, findsOneWidget);
          expect(find.descendant(of: pill, matching: time), findsOneWidget);
          expect(tester.getCenter(time).dy, closeTo(pillRect.center.dy, 0.5));
          final hasTick = find
              .descendant(of: pill, matching: find.byType(Icon))
              .evaluate()
              .isNotEmpty;
          expect(hasTick, type == MessageType.primary);

          final bubbleRect = tester.getRect(
            find.byKey(const ValueKey('chat-bubble-surface')),
          );
          if (caption.isEmpty) {
            expect(bubbleRect.height, imageRect.height);
          } else {
            final captionRect = tester.getRect(
              find.byKey(const ValueKey('chat-media-caption-padding')),
            );
            final captionText = tester.getRect(_findMessageRichText(caption));
            // The caption row only holds the caption: no space is reserved
            // for a timestamp next to or below it.
            expect(captionRect.top, imageRect.bottom);
            expect(captionRect.bottom, bubbleRect.bottom);
            expect(
              captionRect.height - captionText.height,
              2 * ChatBubbleStyle.verticalPadding,
            );
          }
        }
      }
      // Incoming and outgoing pills share one height whether or not they
      // carry a delivery tick.
      expect(pillHeights, hasLength(1));

      await pumpMedia(
        tester,
        messageType: MessageType.primary,
        viewport: const Size(390, 844),
        mediaSize: const Size(228, 152),
        overlayTimestampOnImage: true,
        showTimestamp: false,
      );
      expect(pill, findsNothing);
      expect(find.text('Now'), findsNothing);
    });

    testWidgets('sizes media bubbles to the painted image width', (
      tester,
    ) async {
      const cases = [
        (
          name: 'phone portrait 3:4',
          viewport: Size(390, 844),
          media: Size(228, 304),
        ),
        (
          name: 'phone portrait 9:16',
          viewport: Size(390, 844),
          media: Size(171, 304),
        ),
        (
          name: 'phone landscape 16:9',
          viewport: Size(390, 844),
          media: Size(272, 153),
        ),
        (name: 'phone square', viewport: Size(390, 844), media: Size(272, 272)),
        (
          name: 'desktop portrait 3:4',
          viewport: Size(1280, 800),
          media: Size(330, 440),
        ),
        (
          name: 'desktop portrait 9:16',
          viewport: Size(1280, 800),
          media: Size(247.5, 440),
        ),
        (
          name: 'desktop landscape 16:9',
          viewport: Size(1280, 800),
          media: Size(392, 220.5),
        ),
        (
          name: 'desktop square',
          viewport: Size(1280, 800),
          media: Size(392, 392),
        ),
      ];

      for (final mediaCase in cases) {
        for (final messageType in MessageType.values) {
          await pumpMedia(
            tester,
            messageType: messageType,
            viewport: mediaCase.viewport,
            mediaSize: mediaCase.media,
          );

          final bubble = tester.getRect(
            find.byKey(const ValueKey('chat-bubble-surface')),
          );
          final media = tester.getRect(
            find.byKey(const ValueKey('portrait-media')),
          );
          final timestamp = tester.getRect(find.text('Now'));

          expect(bubble.width, media.width, reason: mediaCase.name);
          expect(timestamp.right, lessThanOrEqualTo(bubble.right));
        }
      }
    });

    testWidgets(
      'renders captions like text messages in both themes and directions',
      (tester) async {
        const caption = 'A caption';
        for (final brightness in Brightness.values) {
          for (final messageType in MessageType.values) {
            await pumpMedia(
              tester,
              messageType: messageType,
              viewport: const Size(390, 844),
              mediaSize: const Size(228, 152),
              content: caption,
              brightness: brightness,
            );

            final captionText = tester.widget<RichText>(
              _findMessageRichText(caption),
            );
            final captionPadding = tester.widget<Padding>(
              find.byKey(const ValueKey('chat-media-caption-padding')),
            );
            final media = tester.getRect(
              find.byKey(const ValueKey('portrait-media')),
            );
            final captionRect = tester.getRect(_findMessageRichText(caption));
            final timestamp = tester.getRect(find.text('Now'));

            expect(captionText.text.style, ChatBubbleStyle.textStyle);
            expect(
              captionPadding.padding,
              const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            );
            expect(captionRect.top, greaterThanOrEqualTo(media.bottom));
            expect(timestamp.left, greaterThan(captionRect.right));
            final bubble = tester.getRect(
              find.byKey(const ValueKey('chat-bubble-surface')),
            );
            // A short caption neither widens the bubble past its media nor
            // leaves the timestamp floating mid-bubble.
            expect(bubble.width, media.width);
            final timeRow = tester.getRect(
              find.ancestor(of: find.text('Now'), matching: find.byType(Row)).first,
            );
            expect(
              timeRow.right,
              closeTo(bubble.right - ChatBubbleStyle.horizontalPadding, 0.5),
            );
          }
        }
      },
    );

    testWidgets('puts a long caption timestamp on its own row', (tester) async {
      const caption =
          'A caption that is deliberately long enough to wrap onto several '
          'lines before its timestamp is rendered below the attachment.';
      await pumpMedia(
        tester,
        messageType: MessageType.secondary,
        viewport: const Size(390, 844),
        mediaSize: const Size(228, 152),
        content: caption,
      );

      final captionRect = tester.getRect(_findMessageRichText(caption));
      final timestamp = tester.getRect(find.text('Now'));
      expect(timestamp.top, greaterThan(captionRect.top + 20));
      final bubble = tester.getRect(
        find.byKey(const ValueKey('chat-bubble-surface')),
      );
      final media = tester.getRect(find.byKey(const ValueKey('portrait-media')));
      expect(bubble.width, greaterThan(media.width));
      expect(media.left, bubble.left);
      final timeRow = tester.getRect(
        find.ancestor(of: find.text('Now'), matching: find.byType(Row)).first,
      );
      expect(
        timeRow.right,
        closeTo(bubble.right - ChatBubbleStyle.horizontalPadding, 0.5),
      );
    });

    testWidgets('highlights complete group mentions in captions', (
      tester,
    ) async {
      const caption = 'Hello @Group Member and @all';
      await pumpMedia(
        tester,
        messageType: MessageType.secondary,
        viewport: const Size(390, 844),
        mediaSize: const Size(228, 152),
        content: caption,
        mentionLabels: const ['Group Member', 'all'],
      );

      final span =
          tester.widget<RichText>(_findMessageRichText(caption)).text
              as TextSpan;
      final mentions = span.children!
          .where((child) => child.style?.backgroundColor != null)
          .toList();
      expect(mentions.map((mention) => (mention as TextSpan).text), [
        '@Group Member',
        '@all',
      ]);
      expect(
        mentions.every(
          (mention) => mention.style!.fontWeight == FontWeight.w700,
        ),
        isTrue,
      );
    });

    // A 390px phone column; bubbles cap at 76% of it.
    const column = 390.0;
    const bubbleCap = column * ChatBubbleStyle.maxWidthFraction;

    Future<void> pumpMediaChild(WidgetTester tester, Widget child) {
      tester.view.physicalSize = const Size(column, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final clock = DateTime(2026, 1, 1, 12);
      return tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: Material(
              child: QaulChatBubble.media(
                message: QaulChatBubbleMessage(
                  content: '',
                  sentAt: clock,
                  receivedAt: clock,
                  status: MessageStatus.sent,
                  messageType: MessageType.primary,
                  edges: const [],
                ),
                clock: clock,
                child: child,
              ),
            ),
          ),
        ),
      );
    }

    double bubbleWidth(WidgetTester tester) => tester
        .getRect(find.byKey(const ValueKey('chat-bubble-surface')))
        .width;

    testWidgets('lets LayoutBuilder children lay out inside media bubbles', (
      tester,
    ) async {
      await pumpMediaChild(
        tester,
        LayoutBuilder(
          builder: (context, constraints) =>
              SizedBox(width: constraints.maxWidth / 2, height: 40),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(bubbleWidth(tester), closeTo(bubbleCap / 2, 0.01));
    });

    testWidgets('lets full-width rows fill the media bubble', (tester) async {
      await pumpMediaChild(
        tester,
        const Row(
          children: [
            SizedBox(width: 30, height: 30),
            Expanded(child: SizedBox(height: 30)),
          ],
        ),
      );
      expect(bubbleWidth(tester), closeTo(bubbleCap, 0.01));
    });

    testWidgets('sizes aspect-ratio media by aspect, not pixel size', (
      tester,
    ) async {
      for (final heightCap in [304.0, 120.0]) {
        await pumpMediaChild(
          tester,
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: heightCap, minWidth: 170),
            child: const AspectRatio(aspectRatio: 3 / 4),
          ),
        );
        expect(
          bubbleWidth(tester),
          closeTo((heightCap * 3 / 4).clamp(170, bubbleCap), 0.01),
          reason: 'height cap $heightCap',
        );
      }
    });
  });
}
