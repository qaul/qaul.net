import 'package:flutter/material.dart';
import 'package:qaul_components/design_components/chat/qaul_chat_bubble.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../../support/widgetbook_preview.dart';

final _clock = DateTime(2026, 4, 12, 14, 30);

@widgetbook.UseCase(
  name: 'Inline formatting and links',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildInlineFormattingUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final type in MessageType.values)
          QaulChatBubble(
            message: QaulChatBubbleMessage(
              content: '*Bold* _italic_ ~struck~ `code` and https://qaul.net',
              sentAt: _clock,
              receivedAt: _clock,
              status: MessageStatus.sent,
              messageType: type,
              edges: const [],
            ),
            clock: _clock,
          ),
      ],
    ),
  );
}

@widgetbook.UseCase(
  name: 'Outgoing — sent',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildOutgoingSentUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: QaulChatBubble(
      message: QaulChatBubbleMessage(
        content: 'Out but not delivered yet',
        sentAt: _clock.subtract(const Duration(minutes: 1)),
        receivedAt: _clock.subtract(const Duration(minutes: 1)),
        status: MessageStatus.sent,
        messageType: MessageType.primary,
        edges: const [TailEdge.bottomEnd],
        senderIdBase58: 'me',
      ),
      clock: _clock,
      showTimestamp: true,
    ),
  );
}

@widgetbook.UseCase(
  name: 'Outgoing — read',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildOutgoingReadUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: QaulChatBubble(
      message: QaulChatBubbleMessage(
        content: 'Out and delivered',
        sentAt: _clock.subtract(const Duration(minutes: 12)),
        receivedAt: _clock.subtract(const Duration(minutes: 12)),
        status: MessageStatus.read,
        messageType: MessageType.primary,
        edges: const [TailEdge.bottomEnd],
        senderIdBase58: 'me',
      ),
      clock: _clock,
      showTimestamp: true,
    ),
  );
}

@widgetbook.UseCase(
  name: 'Outgoing — not sent',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildOutgoingNotSentUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: QaulChatBubble(
      message: QaulChatBubbleMessage(
        content: 'New Message not out',
        sentAt: _clock,
        receivedAt: _clock,
        status: MessageStatus.notSent,
        messageType: MessageType.primary,
        edges: const [TailEdge.bottomEnd],
        senderIdBase58: 'me',
      ),
      clock: _clock,
      showTimestamp: true,
    ),
  );
}

@widgetbook.UseCase(
  name: 'Incoming — short',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildIncomingShortUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: QaulChatBubble(
      message: QaulChatBubbleMessage(
        content: 'Hi!',
        sentAt: _clock.subtract(const Duration(minutes: 5)),
        receivedAt: _clock.subtract(const Duration(minutes: 5)),
        status: MessageStatus.sent,
        messageType: MessageType.secondary,
        edges: const [TailEdge.bottomStart],
        senderIdBase58: 'them',
      ),
      clock: _clock,
      showTimestamp: true,
    ),
  );
}

@widgetbook.UseCase(
  name: 'Incoming — long',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildIncomingLongUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: QaulChatBubble(
      message: QaulChatBubbleMessage(
        content:
            'This is a longer incoming message from the chat partner that wraps across multiple lines so the designer can validate line height, padding, and timestamp placement.',
        sentAt: _clock.subtract(const Duration(minutes: 30)),
        receivedAt: _clock.subtract(const Duration(minutes: 30)),
        status: MessageStatus.sent,
        messageType: MessageType.secondary,
        edges: const [TailEdge.bottomStart],
        senderIdBase58: 'them',
      ),
      clock: _clock,
      showTimestamp: true,
    ),
  );
}

@widgetbook.UseCase(
  name: 'Incoming — mentions',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildIncomingMentionsUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: QaulChatBubble(
      message: QaulChatBubbleMessage(
        content: 'Writing @Third Member and then addressing @all',
        sentAt: _clock.subtract(const Duration(minutes: 18)),
        receivedAt: _clock.subtract(const Duration(minutes: 18)),
        status: MessageStatus.sent,
        messageType: MessageType.secondary,
        edges: const [TailEdge.bottomStart],
        senderIdBase58: 'group-member',
        mentionLabels: const ['Group Member', 'Third Member'],
      ),
      clock: _clock,
      showTimestamp: true,
    ),
  );
}

@widgetbook.UseCase(name: 'Media — separated bubbles', type: QaulChatBubble)
Widget buildMediaSeparatedBubblesUseCase(BuildContext context) {
  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QaulChatBubble(
          message: QaulChatBubbleMessage(
            content: 'A plain text message for comparison',
            sentAt: _clock.subtract(const Duration(minutes: 3)),
            receivedAt: _clock.subtract(const Duration(minutes: 3)),
            status: MessageStatus.read,
            messageType: MessageType.primary,
            edges: const [TailEdge.bottomEnd],
            senderIdBase58: 'me',
          ),
          clock: _clock,
        ),
        const SizedBox(height: kChatBubbleSeparatedGap),
        QaulChatBubble.media(
          message: QaulChatBubbleMessage(
            content: 'A short file caption',
            sentAt: _clock.subtract(const Duration(minutes: 2)),
            receivedAt: _clock.subtract(const Duration(minutes: 2)),
            status: MessageStatus.read,
            messageType: MessageType.primary,
            edges: const [TailEdge.bottomEnd],
            senderIdBase58: 'me',
          ),
          clock: _clock,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.description, color: Colors.white, size: 40),
                const SizedBox(width: 12),
                Text(
                  'report.pdf',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: kChatBubbleSeparatedGap),
        QaulChatBubble.media(
          message: QaulChatBubbleMessage(
            content:
                'A longer image caption that wraps onto more than one line, '
                'with the timestamp in a pill over the image.',
            sentAt: _clock.subtract(const Duration(minutes: 1)),
            receivedAt: _clock.subtract(const Duration(minutes: 1)),
            status: MessageStatus.sent,
            messageType: MessageType.primary,
            edges: const [TailEdge.bottomEnd],
            senderIdBase58: 'me',
          ),
          clock: _clock,
          overlayTimestampOnImage: true,
          child: Container(
            height: 160,
            color: Colors.white.withValues(alpha: 0.12),
            alignment: Alignment.center,
            child: const Icon(Icons.image, color: Colors.white, size: 44),
          ),
        ),
      ],
    ),
  );
}

@widgetbook.UseCase(name: 'Media — image timestamp pill', type: QaulChatBubble)
Widget buildMediaImageTimestampPillUseCase(BuildContext context) {
  QaulChatBubbleMessage message(MessageType type, {String caption = ''}) {
    final isOutgoing = type == MessageType.primary;
    return QaulChatBubbleMessage(
      content: caption,
      sentAt: _clock.subtract(const Duration(hours: 2)),
      receivedAt: _clock.subtract(const Duration(hours: 2)),
      status: MessageStatus.read,
      messageType: type,
      edges: [isOutgoing ? TailEdge.bottomEnd : TailEdge.bottomStart],
      senderIdBase58: isOutgoing ? 'me' : 'chat-partner',
    );
  }

  Widget photo(List<Color> colors) => SizedBox(
    width: 228,
    height: 152,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
    ),
  );

  const lightPhoto = [Color(0xFFFFF3E0), Color(0xFFFFFFFF)];
  const darkPhoto = [Color(0xFF4FC3F7), Color(0xFF1A237E)];

  return widgetbookChatComponentFrame(
    context,
    alignment: Alignment.centerLeft,
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QaulChatBubble.media(
            message: message(MessageType.secondary),
            clock: _clock,
            overlayTimestampOnImage: true,
            child: photo(lightPhoto),
          ),
          const SizedBox(height: kChatBubbleSeparatedGap),
          QaulChatBubble.media(
            message: message(MessageType.primary),
            clock: _clock,
            overlayTimestampOnImage: true,
            child: photo(darkPhoto),
          ),
          const SizedBox(height: kChatBubbleSeparatedGap),
          QaulChatBubble.media(
            message: message(
              MessageType.secondary,
              caption: 'Sunset over the lake yesterday',
            ),
            clock: _clock,
            overlayTimestampOnImage: true,
            child: photo(darkPhoto),
          ),
          const SizedBox(height: kChatBubbleSeparatedGap),
          QaulChatBubble.media(
            message: message(
              MessageType.primary,
              caption: 'Sunset over the lake yesterday',
            ),
            clock: _clock,
            overlayTimestampOnImage: true,
            child: photo(lightPhoto),
          ),
        ],
      ),
    ),
  );
}

class _LongPressSelectionPreview extends StatefulWidget {
  const _LongPressSelectionPreview();

  @override
  State<_LongPressSelectionPreview> createState() =>
      _LongPressSelectionPreviewState();
}

class _LongPressSelectionPreviewState
    extends State<_LongPressSelectionPreview> {
  var _isSelected = false;

  @override
  Widget build(BuildContext context) {
    return widgetbookChatComponentFrame(
      context,
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        key: const ValueKey('widgetbook-pressable-chat-bubble'),
        behavior: HitTestBehavior.opaque,
        onLongPress: () => setState(() => _isSelected = true),
        onTap: _isSelected ? () => setState(() => _isSelected = false) : null,
        child: QaulChatBubble(
          message: QaulChatBubbleMessage(
            content: 'Another answer',
            sentAt: _clock.subtract(const Duration(minutes: 1)),
            receivedAt: _clock.subtract(const Duration(minutes: 1)),
            status: MessageStatus.sent,
            messageType: MessageType.secondary,
            edges: const [],
            senderIdBase58: 'group-member-2',
            senderDisplayName: 'Groupmember 2',
            senderDisplayNameColor: const Color(0xFFFF9800),
          ),
          clock: _clock,
          showTimestamp: true,
          isSelected: _isSelected,
        ),
      ),
    );
  }
}

@widgetbook.UseCase(
  name: 'Interactive — long press',
  type: QaulChatBubble,
  path: 'design_components/chat/bubble',
)
Widget buildInteractiveLongPressUseCase(BuildContext context) {
  return const _LongPressSelectionPreview();
}
