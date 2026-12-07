import 'package:flutter/material.dart';
import 'package:utils/utils.dart';

import '../users/qaul_avatar.dart';
import 'message_presentation_meta.dart';
import 'qaul_chat_bubble.dart';

@immutable
class QaulGroupMessageSender {
  const QaulGroupMessageSender({
    required this.idBase58,
    required this.name,
    this.isConnected = false,
  });

  final String idBase58;
  final String name;

  final bool isConnected;
}

@immutable
class MessagePresentation {
  const MessagePresentation({
    required this.messageId,
    required this.isPrimary,
    required this.sender,
    required this.meta,
    required this.bubbleDisplay,
  });

  factory MessagePresentation.fromComputation({
    required String messageId,
    required QaulGroupMessageSender? sender,
    required MessagePresentationComputation computation,
  }) {
    return MessagePresentation(
      messageId: messageId,
      isPrimary: computation.isPrimary,
      sender: sender,
      meta: computation.meta,
      bubbleDisplay: computation.bubbleDisplay,
    );
  }

  final String messageId;
  final bool isPrimary;
  final QaulGroupMessageSender? sender;
  final MessagePresentationMeta meta;
  final QaulChatBubbleDisplayItem? bubbleDisplay;
}

class ChatMessageRenderer {
  static Widget renderText({
    required MessagePresentation presentation,
    required ChatRenderMode mode,
    required DateTime clock,
    bool isSelected = false,
    double selectionInset = 0,
    double selectionOutlineOpacity = 1,
    Key? selectionKey,
    List<String> mentionLabels = const [],
    double? topSpacingOverride,
  }) {
    final display = presentation.bubbleDisplay;
    if (display == null) return const SizedBox.shrink();

    if (mode == ChatRenderMode.group && !presentation.isPrimary) {
      return GroupTextMessageItem(
        presentation: presentation,
        clock: clock,
        isSelected: isSelected,
        selectionInset: selectionInset,
        selectionOutlineOpacity: selectionOutlineOpacity,
        selectionKey: selectionKey,
        mentionLabels: mentionLabels,
        topSpacingOverride: topSpacingOverride,
      );
    }

    return DirectTextMessageItem(
      presentation: presentation,
      clock: clock,
      isSelected: isSelected,
      selectionInset: selectionInset,
      selectionOutlineOpacity: selectionOutlineOpacity,
      selectionKey: selectionKey,
      mentionLabels: mentionLabels,
      topSpacingOverride: topSpacingOverride,
    );
  }

  static Widget renderMedia({
    required Widget child,
    required MessagePresentation presentation,
    required ChatRenderMode mode,
    required DateTime clock,
    bool isSelected = false,
    List<String> mentionLabels = const [],
    double selectionInset = 0,
    double selectionOutlineOpacity = 1,
    Key? selectionKey,
    double? topSpacingOverride,
  }) {
    final display = presentation.bubbleDisplay;
    if (display == null) return child;

    final mediaBubble = QaulChatBubble.media(
      message: display.message.copyWith(mentionLabels: mentionLabels),
      clock: clock,
      showTimestamp: presentation.meta.showTimestamp,
      isSelected: isSelected,
      selectionInset: selectionInset,
      selectionOutlineOpacity: selectionOutlineOpacity,
      selectionKey: selectionKey,
      child: child,
      horizontalGutter: mode == ChatRenderMode.group && !presentation.isPrimary
          ? 0
          : ChatBubbleStyle.horizontalGutter,
    );

    if (mode != ChatRenderMode.group || presentation.isPrimary) {
      return Padding(
        padding: EdgeInsets.only(
          top: topSpacingOverride ?? presentation.meta.topSpacing,
        ),
        child: mediaBubble,
      );
    }

    return GroupMessageShell(
      marginTop: topSpacingOverride ?? presentation.meta.topSpacing,
      sender: presentation.sender,
      showSenderName: presentation.meta.showSenderName,
      showSenderAvatar: presentation.meta.showAvatar,
      child: mediaBubble,
    );
  }
}

class DirectTextMessageItem extends StatelessWidget {
  const DirectTextMessageItem({
    super.key,
    required this.presentation,
    required this.clock,
    this.isSelected = false,
    this.selectionInset = 0,
    this.selectionOutlineOpacity = 1,
    this.selectionKey,
    this.mentionLabels = const [],
    this.topSpacingOverride,
  });

  final MessagePresentation presentation;
  final DateTime clock;
  final bool isSelected;
  final double selectionInset;
  final double selectionOutlineOpacity;
  final Key? selectionKey;
  final List<String> mentionLabels;
  final double? topSpacingOverride;

  @override
  Widget build(BuildContext context) {
    final display = presentation.bubbleDisplay!;
    return Padding(
      padding: EdgeInsets.only(
        top: topSpacingOverride ?? presentation.meta.topSpacing,
      ),
      child: QaulChatBubble(
        message: display.message.copyWith(mentionLabels: mentionLabels),
        clock: clock,
        showTimestamp: presentation.meta.showTimestamp,
        isSelected: isSelected,
        selectionInset: selectionInset,
        selectionOutlineOpacity: selectionOutlineOpacity,
        selectionKey: selectionKey,
      ),
    );
  }
}

class GroupTextMessageItem extends StatelessWidget {
  const GroupTextMessageItem({
    super.key,
    required this.presentation,
    required this.clock,
    this.isSelected = false,
    this.selectionInset = 0,
    this.selectionOutlineOpacity = 1,
    this.selectionKey,
    this.mentionLabels = const [],
    this.topSpacingOverride,
  });

  final MessagePresentation presentation;
  final DateTime clock;
  final bool isSelected;
  final double selectionInset;
  final double selectionOutlineOpacity;
  final Key? selectionKey;
  final List<String> mentionLabels;
  final double? topSpacingOverride;

  @override
  Widget build(BuildContext context) {
    final display = presentation.bubbleDisplay!;
    final sender = presentation.sender;
    final senderNameColor = sender == null
        ? null
        : colorGenerationStrategy(sender.idBase58);
    final bubbleMessage = presentation.meta.showSenderName && sender != null
        ? display.message.copyWith(
            senderDisplayName: sender.name,
            senderDisplayNameColor: senderNameColor,
          )
        : display.message;

    return GroupMessageShell(
      marginTop: topSpacingOverride ?? presentation.meta.topSpacing,
      sender: sender,
      showSenderName: false,
      showSenderAvatar: presentation.meta.showAvatar,
      child: QaulChatBubble(
        message: bubbleMessage.copyWith(mentionLabels: mentionLabels),
        clock: clock,
        showTimestamp: presentation.meta.showTimestamp,
        isSelected: isSelected,
        selectionInset: selectionInset,
        selectionOutlineOpacity: selectionOutlineOpacity,
        selectionKey: selectionKey,
        horizontalGutter: 0,
      ),
    );
  }
}

class GroupMessageShell extends StatelessWidget {
  const GroupMessageShell({
    super.key,
    required this.marginTop,
    required this.sender,
    required this.showSenderName,
    required this.showSenderAvatar,
    required this.child,
  });

  final double marginTop;
  final QaulGroupMessageSender? sender;
  final bool showSenderName;
  final bool showSenderAvatar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textScaler = chatBubbleTextScaler(context);
    final senderNameColor = sender == null
        ? null
        : colorGenerationStrategy(sender!.idBase58);
    return Padding(
      padding: EdgeInsetsDirectional.only(top: marginTop, start: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: 40,
            child: showSenderAvatar && sender != null
                ? Align(
                    alignment: Alignment.bottomCenter,
                    child: GroupSenderAvatar(sender: sender!),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showSenderName && sender != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      sender!.name,
                      style: kGroupSenderNameTextStyle.copyWith(
                        color: senderNameColor,
                      ),
                      textScaler: textScaler,
                    ),
                  ),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GroupSenderAvatar extends StatelessWidget {
  const GroupSenderAvatar({super.key, required this.sender});

  final QaulGroupMessageSender sender;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: QaulAvatarBadge(
        size: QaulAvatarSize.tiny,
        isVisible: sender.isConnected,
        child: QaulAvatar(
          name: sender.name,
          id: sender.idBase58,
          size: QaulAvatarSize.tiny,
        ),
      ),
    );
  }
}
