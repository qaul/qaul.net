import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../styles/chat_bubble_content_colors.dart';
import '../../styles/chat_bubble_selection_style.dart';
import '../../styles/qaul_color_sheet.dart';
import '../../styles/qaul_emoji.dart';
import '../../styles/qaul_spacing.dart';
import '../../styles/qaul_text_scaler.dart';
import 'chat_inline_text.dart';
import 'chat_message.dart';
import 'chat_reply_bubble_preview.dart';

// ---------------------------------------------------------------------------
// Enums
// ---------------------------------------------------------------------------

enum TailEdge { topStart, topEnd, bottomStart, bottomEnd }

enum MessageStatus { notSent, sent, read }

enum MessageType { primary, secondary }

/// Selects vertical spacing between **non-linked** bubbles only.
/// Tail shapes, timestamps, and "linked minute" rules are identical for both
/// modes — see [directChatBubblesShareMinute].
enum ChatRenderMode { direct, group }

// ---------------------------------------------------------------------------
// Public constants & style
// ---------------------------------------------------------------------------

const double kChatBubbleMaxTextScaleFactor = 1.3;

TextScaler chatBubbleTextScaler(BuildContext context) {
  final scaler = MediaQuery.textScalerOf(context);
  if (scaler is QaulTextScaler) {
    return QaulTextScaler(
      systemTextScaler: scaler.systemTextScaler.clamp(
        maxScaleFactor: kChatBubbleMaxTextScaleFactor,
      ),
      zoom: scaler.zoom,
    );
  }
  return scaler.clamp(maxScaleFactor: kChatBubbleMaxTextScaleFactor);
}

/// Overrides the gutter before received bubbles below it, for layouts that
/// put something else (a sender's avatar) between them and the column's
/// start edge.
class ChatBubbleGutter extends InheritedWidget {
  const ChatBubbleGutter({
    super.key,
    required this.start,
    required super.child,
  });

  final double start;

  /// The gutter before received bubbles: [ChatBubbleStyle.horizontalGutter]
  /// unless a [ChatBubbleGutter] above [context] says otherwise.
  static double startOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChatBubbleGutter>()?.start ??
      ChatBubbleStyle.horizontalGutter;

  @override
  bool updateShouldNotify(ChatBubbleGutter oldWidget) =>
      start != oldWidget.start;
}

class ChatBubbleStyle {
  /// The widest a bubble may be relative to the column that contains it.
  static const maxWidthFraction = 0.76;

  /// Space between a bubble and the edge of the column it sits in.
  static const horizontalGutter = kQaulPageMargin;
  static const minBubbleWidth = 32.0;

  static const horizontalPadding = 10.0;
  static const verticalPadding = 6.0;
  static const replyBubbleVerticalPadding = 10.0;
  static const gapAfterReplyPreview = 6.0;

  static const gapBetweenTextAndDate = 4.0;

  static const gapBetweenTimeAndStatusIcon = 3.0;

  static const radius = Radius.circular(10);

  static const primaryColor = Color(0xFF0288D1);
  static const primaryTimeColor = Color(0xCCFFFFFF);
  static const secondaryColor = Color(0xFF424242);

  static const textStyle = TextStyle(
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    fontSize: 16,
    fontWeight: FontWeight.w300,
    height: 1.2,
    letterSpacing: 0.1,
    color: Colors.white,
  );

  /// Matches WhatsApp's treatment of messages containing only one or two
  /// emoji: the fewer emoji there are, the larger they appear.
  /// Keeps the inherited line height: the emoji font's natural line is about
  /// 1.17em, so anything tighter pushes the glyph above the bubble padding.
  static TextStyle emojiOnlyTextStyle(int emojiCount) =>
      textStyle.copyWith(fontSize: emojiCount == 1 ? 64 : 48, letterSpacing: 0);

  static const timeStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w400,
    height: 1.2,
    letterSpacing: 0,
    color: primaryTimeColor,
  );

  /// Translucent pill that carries the timestamp over full-bleed images.
  static const imageTimestampPillColor = Color(0x80000000);
  static const imageTimestampPillRadius = BorderRadius.all(
    Radius.circular(100),
  );

  /// Distance from the image's bottom-end corner to the pill.
  static const imageTimestampPillInset = EdgeInsetsDirectional.only(
    end: 7,
    bottom: 6,
  );
  static const imageTimestampPillPadding = EdgeInsetsDirectional.fromSTEB(
    7,
    1.2,
    5,
    1.2,
  );

  /// The delivery tick in the pill matches the time's font size, so it never
  /// makes the pill taller than the time's line.
  static const imageTimestampPillIconSize = 11.0;
}

/// Returns the number of emoji in [content] when it consists exclusively of
/// one or two emoji grapheme clusters; otherwise returns null.
///
/// Emoji may contain multiple Unicode code points (for example skin tones,
/// flags, and joined sequences), so count grapheme clusters rather than
/// individual runes.
int? emojiOnlyMessageCount(String content) {
  final trimmed = content.trim();
  if (trimmed.isEmpty || trimmed != content) return null;

  final emoji = trimmed.characters.toList(growable: false);
  if (emoji.isEmpty || emoji.length > 2) return null;

  return emoji.every(_isEmojiCluster) ? emoji.length : null;
}

bool _isEmojiCluster(String cluster) {
  final runes = cluster.runes.toList(growable: false);
  if (runes.isEmpty || runes.contains(_textPresentationSelector)) return false;

  final base = runes.first;
  final rest = runes.skip(1);
  if (runes.contains(_combiningKeycap)) {
    return _isKeycapBase(base) &&
        rest.every(
          (rune) =>
              rune == _emojiPresentationSelector || rune == _combiningKeycap,
        );
  }
  if (_isRegionalIndicator(base)) {
    return runes.length == 2 && _isRegionalIndicator(runes[1]);
  }
  if (!_isInRanges(base, _extendedPictographicRanges)) return false;

  // Basic Multilingual Plane symbols such as ©, ™ and ↔ render as text
  // unless they default to emoji presentation or explicitly request it.
  final hasEmojiPresentation =
      base > 0xFFFF ||
      _isInRanges(base, _bmpEmojiPresentationRanges) ||
      rest.any(
        (rune) => rune == _emojiPresentationSelector || _isSkinTone(rune),
      );

  return hasEmojiPresentation &&
      rest.every(
        (rune) =>
            rune == _zeroWidthJoiner ||
            rune == _emojiPresentationSelector ||
            _isSkinTone(rune) ||
            _isTag(rune) ||
            _isInRanges(rune, _extendedPictographicRanges),
      );
}

const _zeroWidthJoiner = 0x200D;
const _combiningKeycap = 0x20E3;
const _textPresentationSelector = 0xFE0E;
const _emojiPresentationSelector = 0xFE0F;

bool _isKeycapBase(int rune) =>
    rune == 0x23 || rune == 0x2A || (rune >= 0x30 && rune <= 0x39);

bool _isRegionalIndicator(int rune) => rune >= 0x1F1E6 && rune <= 0x1F1FF;

bool _isSkinTone(int rune) => rune >= 0x1F3FB && rune <= 0x1F3FF;

bool _isTag(int rune) => rune >= 0xE0020 && rune <= 0xE007F;

bool _isInRanges(int rune, List<(int, int)> ranges) =>
    ranges.any((range) => rune >= range.$1 && rune <= range.$2);

/// Extended_Pictographic code points from Unicode's emoji-data.txt.
const _extendedPictographicRanges = <(int, int)>[
  (0x00A9, 0x00A9),
  (0x00AE, 0x00AE),
  (0x203C, 0x203C),
  (0x2049, 0x2049),
  (0x2122, 0x2122),
  (0x2139, 0x2139),
  (0x2194, 0x2199),
  (0x21A9, 0x21AA),
  (0x231A, 0x231B),
  (0x2328, 0x2328),
  (0x2388, 0x2388),
  (0x23CF, 0x23CF),
  (0x23E9, 0x23F3),
  (0x23F8, 0x23FA),
  (0x24C2, 0x24C2),
  (0x25AA, 0x25AB),
  (0x25B6, 0x25B6),
  (0x25C0, 0x25C0),
  (0x25FB, 0x25FE),
  (0x2600, 0x2605),
  (0x2607, 0x2612),
  (0x2614, 0x2685),
  (0x2690, 0x2705),
  (0x2708, 0x2712),
  (0x2714, 0x2714),
  (0x2716, 0x2716),
  (0x271D, 0x271D),
  (0x2721, 0x2721),
  (0x2728, 0x2728),
  (0x2733, 0x2734),
  (0x2744, 0x2744),
  (0x2747, 0x2747),
  (0x274C, 0x274C),
  (0x274E, 0x274E),
  (0x2753, 0x2755),
  (0x2757, 0x2757),
  (0x2763, 0x2767),
  (0x2795, 0x2797),
  (0x27A1, 0x27A1),
  (0x27B0, 0x27B0),
  (0x27BF, 0x27BF),
  (0x2934, 0x2935),
  (0x2B05, 0x2B07),
  (0x2B1B, 0x2B1C),
  (0x2B50, 0x2B50),
  (0x2B55, 0x2B55),
  (0x3030, 0x3030),
  (0x303D, 0x303D),
  (0x3297, 0x3297),
  (0x3299, 0x3299),
  (0x1F000, 0x1F0FF),
  (0x1F10D, 0x1F10F),
  (0x1F12F, 0x1F12F),
  (0x1F16C, 0x1F171),
  (0x1F17E, 0x1F17F),
  (0x1F18E, 0x1F18E),
  (0x1F191, 0x1F19A),
  (0x1F1AD, 0x1F1E5),
  (0x1F201, 0x1F20F),
  (0x1F21A, 0x1F21A),
  (0x1F22F, 0x1F22F),
  (0x1F232, 0x1F23A),
  (0x1F23C, 0x1F23F),
  (0x1F249, 0x1F3FA),
  (0x1F400, 0x1F53D),
  (0x1F546, 0x1F64F),
  (0x1F680, 0x1F6FF),
  (0x1F774, 0x1F77F),
  (0x1F7D5, 0x1F7FF),
  (0x1F80C, 0x1F80F),
  (0x1F848, 0x1F84F),
  (0x1F85A, 0x1F85F),
  (0x1F888, 0x1F88F),
  (0x1F8AE, 0x1F8FF),
  (0x1F90C, 0x1F93A),
  (0x1F93C, 0x1F945),
  (0x1F947, 0x1FAFF),
  (0x1FC00, 0x1FFFD),
];

/// Basic Multilingual Plane code points with Emoji_Presentation=Yes.
const _bmpEmojiPresentationRanges = <(int, int)>[
  (0x231A, 0x231B),
  (0x23E9, 0x23EC),
  (0x23F0, 0x23F0),
  (0x23F3, 0x23F3),
  (0x25FD, 0x25FE),
  (0x2614, 0x2615),
  (0x2648, 0x2653),
  (0x267F, 0x267F),
  (0x2693, 0x2693),
  (0x26A1, 0x26A1),
  (0x26AA, 0x26AB),
  (0x26BD, 0x26BE),
  (0x26C4, 0x26C5),
  (0x26CE, 0x26CE),
  (0x26D4, 0x26D4),
  (0x26EA, 0x26EA),
  (0x26F2, 0x26F3),
  (0x26F5, 0x26F5),
  (0x26FA, 0x26FA),
  (0x26FD, 0x26FD),
  (0x2705, 0x2705),
  (0x270A, 0x270B),
  (0x2728, 0x2728),
  (0x274C, 0x274C),
  (0x274E, 0x274E),
  (0x2753, 0x2755),
  (0x2757, 0x2757),
  (0x2795, 0x2797),
  (0x27B0, 0x27B0),
  (0x27BF, 0x27BF),
  (0x2B1B, 0x2B1C),
  (0x2B50, 0x2B50),
  (0x2B55, 0x2B55),
];

// ---------------------------------------------------------------------------
// QaulChatBubbleMessage
// ---------------------------------------------------------------------------

class QaulChatBubbleMessage extends ChatMessage {
  const QaulChatBubbleMessage({
    super.key,
    required this.content,
    required this.sentAt,
    required this.receivedAt,
    required this.status,
    required this.messageType,
    required this.edges,
    this.clock,
    this.showTimestamp = true,
    this.senderIdBase58,
    this.senderDisplayName,
    this.senderDisplayNameColor,
    this.replyPreview,
    this.mentionLabels = const [],
  });

  final String content;
  final DateTime sentAt;
  final DateTime receivedAt;
  final MessageStatus status;
  final MessageType messageType;
  final List<TailEdge> edges;
  final DateTime? clock;
  final bool showTimestamp;
  final String? senderIdBase58;
  final String? senderDisplayName;
  final Color? senderDisplayNameColor;
  final ChatReplyPreviewData? replyPreview;
  final List<String> mentionLabels;

  QaulChatBubbleMessage copyWith({
    Key? key,
    String? content,
    DateTime? sentAt,
    DateTime? receivedAt,
    MessageStatus? status,
    MessageType? messageType,
    List<TailEdge>? edges,
    DateTime? clock,
    bool? showTimestamp,
    String? senderIdBase58,
    String? senderDisplayName,
    Color? senderDisplayNameColor,
    ChatReplyPreviewData? replyPreview,
    List<String>? mentionLabels,
  }) {
    return QaulChatBubbleMessage(
      key: key ?? this.key,
      content: content ?? this.content,
      sentAt: sentAt ?? this.sentAt,
      receivedAt: receivedAt ?? this.receivedAt,
      status: status ?? this.status,
      messageType: messageType ?? this.messageType,
      edges: edges ?? this.edges,
      clock: clock ?? this.clock,
      showTimestamp: showTimestamp ?? this.showTimestamp,
      senderIdBase58: senderIdBase58 ?? this.senderIdBase58,
      senderDisplayName: senderDisplayName ?? this.senderDisplayName,
      senderDisplayNameColor:
          senderDisplayNameColor ?? this.senderDisplayNameColor,
      replyPreview: replyPreview ?? this.replyPreview,
      mentionLabels: mentionLabels ?? this.mentionLabels,
    );
  }

  @override
  Widget build(BuildContext context) {
    return QaulChatBubble(
      message: this,
      clock: clock ?? DateTime.now(),
      showTimestamp: showTimestamp,
    );
  }
}

// ---------------------------------------------------------------------------
// Time label (pure: depends only on message + clock)
// ---------------------------------------------------------------------------

int _daysBetween(DateTime from, DateTime to) {
  final fromDate = DateTime(from.year, from.month, from.day);
  final toDate = DateTime(to.year, to.month, to.day);
  return toDate.difference(fromDate).inDays;
}

/// Formats the timestamp line for a bubble. Same [message] and [clock]
/// always produce the same string (no hidden [DateTime.now]).
String formatQaulChatBubbleTime(QaulChatBubbleMessage message, DateTime clock) {
  final isPrimary = message.messageType == MessageType.primary;
  final baseTime = isPrimary ? message.sentAt : message.receivedAt;
  final diffFromClock = clock.difference(baseTime);

  String timeLabel;
  if (diffFromClock.inMinutes < 1) {
    timeLabel = 'Now';
  } else if (diffFromClock.inMinutes < 60) {
    timeLabel = '${diffFromClock.inMinutes} min';
  } else {
    final h = baseTime.hour.toString().padLeft(2, '0');
    final m = baseTime.minute.toString().padLeft(2, '0');
    timeLabel = '$h:$m';
  }

  if (message.status != MessageStatus.read) return timeLabel;

  final days = _daysBetween(message.sentAt, message.receivedAt);
  if (days < 1) return timeLabel;

  if (isPrimary) {
    final dayText = days == 1 ? '1 day' : '$days days';
    return '$timeLabel + $dayText';
  } else {
    final dayText = days == 1 ? '1 day ago' : '$days days ago';
    return '$timeLabel $dayText';
  }
}

// ---------------------------------------------------------------------------
// QaulChatBubble widget
// ---------------------------------------------------------------------------

class QaulChatBubble extends StatelessWidget {
  /// Key of the painted bubble, so callers can anchor overlays to it.
  static const surfaceKey = ValueKey('chat-bubble-surface');

  const QaulChatBubble({
    super.key,
    required this.message,
    required this.clock,
    this.showTimestamp = true,
    this.isSelected = false,
    this.selectionInset = 0,
    this.selectionOutlineOpacity = 1,
    this.selectionKey,
  });

  final QaulChatBubbleMessage message;

  /// Reference instant for relative labels ("Now", "N min"). Pass a fixed
  /// value in tests; in the app, typically [DateTime.now] at the call site.
  final DateTime clock;

  final bool showTimestamp;
  final bool isSelected;

  /// Fixed visual inset applied while the message is held for selection.
  final double selectionInset;

  /// Opacity of the selection outline.
  final double selectionOutlineOpacity;

  /// Key on the unscaled bubble, so the selection gesture can measure it.
  final Key? selectionKey;

  static Widget media({
    Key? key,
    Key? selectionKey,
    required QaulChatBubbleMessage message,
    required DateTime clock,
    required Widget child,
    bool overlayTimestampOnImage = false,
    bool showTimestamp = true,
    bool isSelected = false,
    double selectionInset = 0,
    double selectionOutlineOpacity = 1,
  }) {
    return _QaulChatBubbleSurface(
      key: key,
      selectionKey: selectionKey,
      selectionInset: selectionInset,
      selectionOutlineOpacity: selectionOutlineOpacity,
      message: message,
      clock: clock,
      overlayTimestampOnImage: overlayTimestampOnImage,
      showTimestamp: showTimestamp,
      isSelected: isSelected,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = QaulColorSheet(Theme.of(context).brightness);
    final isPrimary = message.messageType == MessageType.primary;
    final backgroundColor = isPrimary
        ? ChatBubbleStyle.primaryColor
        : sheet.incomingChatBubble;
    final textColor = isPrimary ? Colors.white : sheet.incomingChatBubbleText;
    final timeStyle = ChatBubbleStyle.timeStyle.copyWith(
      color: isPrimary
          ? ChatBubbleStyle.primaryTimeColor
          : sheet.incomingChatBubbleTimestamp,
    );

    final borderRadius = _chatBubbleBorderRadius(message.edges);
    final selectionStyle = ChatBubbleSelectionStyle.resolve(
      Theme.of(context).brightness,
      isOutgoing: isPrimary,
    );
    final outlineOpacity = isSelected ? selectionOutlineOpacity : 0.0;

    final timeLabel = formatQaulChatBubbleTime(message, clock);
    final textScaler = chatBubbleTextScaler(context);
    final statusIconSize = textScaler.scale(14);
    final statusIcon = _buildChatBubbleStatusIcon(
      message.status,
      textColor,
      statusIconSize,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxBubbleWidth =
            constraints.maxWidth * ChatBubbleStyle.maxWidthFraction;
        final maxTextWidth =
            maxBubbleWidth - ChatBubbleStyle.horizontalPadding * 2;
        final gutter = isPrimary
            ? ChatBubbleStyle.horizontalGutter
            : ChatBubbleGutter.startOf(context);

        return Padding(
          // Sent bubbles sit at the end of the column, received ones at the
          // start; the whole conversation mirrors in RTL.
          padding: EdgeInsetsDirectional.only(
            start: isPrimary ? 0 : gutter,
            end: isPrimary ? gutter : 0,
          ),
          child: Align(
            alignment: isPrimary
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: _FixedInsetScale(
              inset: selectionInset,
              child: KeyedSubtree(
                key: selectionKey,
                child: _SelectionShadow(
                  shadow: selectionStyle.shadowAt(outlineOpacity),
                  borderRadius: borderRadius,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: ChatBubbleStyle.minBubbleWidth,
                      maxWidth: maxBubbleWidth,
                    ),
                    child: DecoratedBox(
                      key: QaulChatBubble.surfaceKey,
                      decoration: BoxDecoration(
                        color: backgroundColor,
                        borderRadius: borderRadius,
                        border: selectionStyle.border(outlineOpacity),
                      ),
                      child: Padding(
                        key: const ValueKey('chat-bubble-padding'),
                        padding: EdgeInsets.symmetric(
                          horizontal: ChatBubbleStyle.horizontalPadding,
                          vertical: message.replyPreview == null
                              ? ChatBubbleStyle.verticalPadding
                              : ChatBubbleStyle.replyBubbleVerticalPadding,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxTextWidth),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final content = message.content.trim();
                              final emojiCount = emojiOnlyMessageCount(content);
                              final messageTextStyle = emojiCount == null
                                  ? ChatBubbleStyle.textStyle.copyWith(
                                      color: textColor,
                                    )
                                  : ChatBubbleStyle.emojiOnlyTextStyle(
                                      emojiCount,
                                    ).copyWith(color: textColor);
                              final messageText = ChatInlineText.bubble(
                                text: content,
                                style: messageTextStyle,
                                brightness: Theme.of(context).brightness,
                                isOutgoing: isPrimary,
                                mentionLabels: message.mentionLabels,
                              );
                              final messageSpan = messageText.toSpan();
                              final messageWidget = ChatInlineRichText(
                                text: messageText,
                                textScaler: textScaler,
                              );
                              const gap = ChatBubbleStyle.gapBetweenTextAndDate;
                              final timeLabelPainter = TextPainter(
                                text: TextSpan(
                                  text: timeLabel,
                                  style: timeStyle,
                                ),
                                textDirection: TextDirection.ltr,
                                textScaler: textScaler,
                              );
                              timeLabelPainter.layout();
                              var timeBlockWidth =
                                  timeLabelPainter.width +
                                  ChatBubbleStyle.gapBetweenTimeAndStatusIcon;
                              if (isPrimary && statusIcon != null) {
                                timeBlockWidth += statusIconSize;
                              }
                              final maxMessageWidth =
                                  (constraints.maxWidth - gap - timeBlockWidth)
                                      .clamp(0.0, double.infinity);

                              final painter = TextPainter(
                                text: messageSpan,
                                textDirection: TextDirection.ltr,
                                textScaler: textScaler,
                              );
                              painter.layout(maxWidth: maxMessageWidth);
                              final lineHeight =
                                  textScaler.scale(messageTextStyle.fontSize!) *
                                  (messageTextStyle.height ?? 1.2);
                              // Emoji-only messages always stack the timestamp underneath
                              // so the enlarged emoji never shares a line with it.
                              final fitsOnOneLine =
                                  emojiCount == null &&
                                  painter.height <= lineHeight * 1.1;

                              final timeRow = Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    timeLabel,
                                    style: timeStyle,
                                    textScaler: textScaler,
                                  ),
                                  const SizedBox(
                                    width: ChatBubbleStyle
                                        .gapBetweenTimeAndStatusIcon,
                                  ),
                                  if (isPrimary && statusIcon != null)
                                    statusIcon,
                                ],
                              );

                              final replyPreview = message.replyPreview;
                              Widget messageContent;
                              if (!showTimestamp) {
                                messageContent = messageWidget;
                              } else if (fitsOnOneLine && replyPreview != null) {
                                messageContent = Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: messageWidget,
                                    ),
                                    const SizedBox(width: gap),
                                    timeRow,
                                  ],
                                );
                              } else if (fitsOnOneLine) {
                                messageContent = Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: messageWidget,
                                    ),
                                    const SizedBox(width: gap),
                                    timeRow,
                                  ],
                                );
                              } else if (replyPreview != null) {
                                messageContent = Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    messageWidget,
                                    Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          top: gap,
                                        ),
                                        child: timeRow,
                                      ),
                                    ),
                                  ],
                                );
                              } else {
                                // Message stays start-aligned; the timestamp always sits at
                                // the end, regardless of which side the bubble is on.
                                final stackedPainter = TextPainter(
                                  text: messageSpan,
                                  textDirection: TextDirection.ltr,
                                  textScaler: textScaler,
                                  textWidthBasis: TextWidthBasis.longestLine,
                                )..layout(maxWidth: constraints.maxWidth);
                                final stackedWidth =
                                    stackedPainter.width > timeBlockWidth
                                    ? stackedPainter.width
                                    : timeBlockWidth;
                                stackedPainter.dispose();
                                messageContent = SizedBox(
                                  width: stackedWidth.ceilToDouble(),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      messageWidget,
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerEnd,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            top: gap,
                                          ),
                                          child: timeRow,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              final hasSenderDisplayName =
                                  message.senderDisplayName != null &&
                                  message.senderDisplayName!.isNotEmpty;

                              if (!hasSenderDisplayName &&
                                  replyPreview == null) {
                                return messageContent;
                              }

                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (hasSenderDisplayName)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Text(
                                        message.senderDisplayName!,
                                        style: kGroupSenderNameTextStyle.copyWith(
                                          color:
                                              message.senderDisplayNameColor ==
                                                  null
                                              ? textColor.withValues(
                                                  alpha: 0.85,
                                                )
                                              : readableOn(
                                                  message
                                                      .senderDisplayNameColor!,
                                                  backgroundColor,
                                                ),
                                        ),
                                        textScaler: textScaler,
                                      ),
                                    ),
                                  if (replyPreview != null)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: ChatBubbleStyle
                                            .gapAfterReplyPreview,
                                      ),
                                      child: SizedBox(
                                        width: double.infinity,
                                        child: ChatReplyBubblePreview(
                                          data: replyPreview,
                                          isOutgoing: isPrimary,
                                          textScaler: textScaler,
                                        ),
                                      ),
                                    ),
                                  messageContent,
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QaulChatBubbleSurface extends StatelessWidget {
  const _QaulChatBubbleSurface({
    super.key,
    required this.message,
    required this.clock,
    required this.child,
    required this.overlayTimestampOnImage,
    required this.showTimestamp,
    required this.isSelected,
    required this.selectionInset,
    required this.selectionOutlineOpacity,
    this.selectionKey,
  });

  final QaulChatBubbleMessage message;
  final DateTime clock;
  final Widget child;
  final bool overlayTimestampOnImage;
  final bool showTimestamp;
  final bool isSelected;
  final double selectionInset;
  final double selectionOutlineOpacity;
  final Key? selectionKey;

  @override
  Widget build(BuildContext context) {
    final isPrimary = message.messageType == MessageType.primary;
    final sheet = QaulColorSheet(Theme.of(context).brightness);
    final textColor = isPrimary ? Colors.white : sheet.incomingChatBubbleText;
    final backgroundColor = isPrimary
        ? ChatBubbleStyle.primaryColor
        : sheet.incomingChatBubble;
    final timeStyle = ChatBubbleStyle.timeStyle.copyWith(
      color: isPrimary
          ? ChatBubbleStyle.primaryTimeColor
          : sheet.incomingChatBubbleTimestamp,
    );
    final borderRadius = _chatBubbleBorderRadius(message.edges);
    final selectionStyle = ChatBubbleSelectionStyle.resolve(
      Theme.of(context).brightness,
      isOutgoing: isPrimary,
    );
    final outlineOpacity = isSelected ? selectionOutlineOpacity : 0.0;

    final textScaler = chatBubbleTextScaler(context);
    final statusIconSize = textScaler.scale(14);
    final statusIcon = _buildChatBubbleStatusIcon(
      message.status,
      textColor,
      statusIconSize,
    );
    final timeLabel = formatQaulChatBubbleTime(message, clock);

    final timeRow = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(timeLabel, style: timeStyle, textScaler: textScaler),
        const SizedBox(width: ChatBubbleStyle.gapBetweenTimeAndStatusIcon),
        if (isPrimary && statusIcon != null) statusIcon,
      ],
    );

    final hasCaption = message.content.trim().isNotEmpty;
    final showPillTimestamp = showTimestamp && overlayTimestampOnImage;
    final showFooterTimestamp = showTimestamp && !overlayTimestampOnImage;
    const captionPadding = EdgeInsets.symmetric(
      horizontal: ChatBubbleStyle.horizontalPadding,
      vertical: ChatBubbleStyle.verticalPadding,
    );

    Widget buildMediaContent(double maxBubbleWidth) {
      final Widget content;
      final image = showPillTimestamp
          ? Stack(
              children: [
                child,
                PositionedDirectional(
                  end: ChatBubbleStyle.imageTimestampPillInset.end,
                  bottom: ChatBubbleStyle.imageTimestampPillInset.bottom,
                  child: _ImageTimestampPill(
                    timeLabel: timeLabel,
                    status: isPrimary ? message.status : null,
                    textScaler: textScaler,
                  ),
                ),
              ],
            )
          : child;
      if (hasCaption) {
        // The media keeps its own width; the bubble grows only as far as the
        // caption needs, up to the bubble max.
        content = _MediaCaptionColumn(
          captionWidth:
              _QaulMediaCaption.naturalWidth(
                context,
                message: message,
                clock: clock,
                showTimestamp: showFooterTimestamp,
                maxWidth: maxBubbleWidth - captionPadding.horizontal,
              ) +
              captionPadding.horizontal,
          media: image,
          caption: Padding(
            key: const ValueKey('chat-media-caption-padding'),
            padding: captionPadding,
            child: _QaulMediaCaption(
              message: message,
              clock: clock,
              showTimestamp: showFooterTimestamp,
            ),
          ),
        );
      } else {
        content = Column(
          mainAxisSize: MainAxisSize.min,
          // No stretch/IntrinsicWidth: the column is as wide as its widest
          // child, so aspect-ratio media hugs the image while full-width rows
          // still fill the bubble.
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            image,
            if (showFooterTimestamp)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 10, 6),
                child: timeRow,
              ),
          ],
        );
      }
      return ClipRRect(
        borderRadius: borderRadius.resolve(Directionality.of(context)),
        child: content,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxBubbleWidth =
            constraints.maxWidth * ChatBubbleStyle.maxWidthFraction;
        final gutter = isPrimary
            ? ChatBubbleStyle.horizontalGutter
            : ChatBubbleGutter.startOf(context);

        return Padding(
          // Sent bubbles sit at the end of the column, received ones at the
          // start; the whole conversation mirrors in RTL.
          padding: EdgeInsetsDirectional.only(
            start: isPrimary ? 0 : gutter,
            end: isPrimary ? gutter : 0,
          ),
          child: Align(
            alignment: isPrimary
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: _FixedInsetScale(
              inset: selectionInset,
              child: KeyedSubtree(
                key: selectionKey,
                child: _SelectionShadow(
                  shadow: selectionStyle.shadowAt(outlineOpacity),
                  borderRadius: borderRadius,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: ChatBubbleStyle.minBubbleWidth,
                      maxWidth: maxBubbleWidth,
                    ),
                    child: Container(
                      key: QaulChatBubble.surfaceKey,
                      decoration: BoxDecoration(
                        color: backgroundColor,
                        borderRadius: borderRadius,
                      ),
                      foregroundDecoration: outlineOpacity > 0
                          ? BoxDecoration(
                              borderRadius: borderRadius,
                              border: selectionStyle.border(outlineOpacity),
                            )
                          : null,
                      child: buildMediaContent(maxBubbleWidth),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Display item & layout constants
// ---------------------------------------------------------------------------

const double kChatBubbleLinkedGap = 4.0;

const double kChatBubbleSeparatedGap = 12.0;

const double kChatMediaTextGap = 8.0;

const TextStyle kGroupSenderNameTextStyle = TextStyle(
  fontFamily: 'Roboto',
  fontSize: 11,
  fontWeight: FontWeight.w400,
  height: 1.25,
  letterSpacing: 0.5,
);

/// Renders an attachment caption with the same typography, mention treatment,
/// text-scaling cap, and timestamp layout as an ordinary text bubble.
class _QaulMediaCaption extends StatelessWidget {
  const _QaulMediaCaption({
    required this.message,
    required this.clock,
    required this.showTimestamp,
  });

  final QaulChatBubbleMessage message;
  final DateTime clock;
  final bool showTimestamp;

  /// Width the caption needs within [maxWidth], so the bubble only grows as
  /// far as its caption requires.
  static double naturalWidth(
    BuildContext context, {
    required QaulChatBubbleMessage message,
    required DateTime clock,
    required bool showTimestamp,
    required double maxWidth,
  }) {
    final metrics = _QaulMediaCaptionMetrics(
      context,
      message: message,
      clock: clock,
      maxWidth: maxWidth,
    );
    if (!showTimestamp) return metrics.textWidth.ceilToDouble();
    if (metrics.fitsOnOneLine) {
      return (metrics.textWidth +
              ChatBubbleStyle.gapBetweenTextAndDate +
              metrics.timeBlockWidth)
          .ceilToDouble();
    }
    return math.max(metrics.textWidth, metrics.timeBlockWidth).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final isPrimary = message.messageType == MessageType.primary;
    final sheet = QaulColorSheet(Theme.of(context).brightness);
    final textColor = isPrimary ? Colors.white : sheet.incomingChatBubbleText;
    final timeStyle = ChatBubbleStyle.timeStyle.copyWith(
      color: isPrimary
          ? ChatBubbleStyle.primaryTimeColor
          : sheet.incomingChatBubbleTimestamp,
    );
    final textScaler = chatBubbleTextScaler(context);
    final timeLabel = formatQaulChatBubbleTime(message, clock);
    final statusIcon = _buildChatBubbleStatusIcon(
      message.status,
      textColor,
      textScaler.scale(14),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = ChatBubbleStyle.gapBetweenTextAndDate;
        final metrics = _QaulMediaCaptionMetrics(
          context,
          message: message,
          clock: clock,
          maxWidth: constraints.maxWidth,
        );

        final timeRow = Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(timeLabel, style: timeStyle, textScaler: textScaler),
            const SizedBox(width: ChatBubbleStyle.gapBetweenTimeAndStatusIcon),
            if (isPrimary && statusIcon != null) statusIcon,
          ],
        );
        final caption = ChatInlineRichText(
          text: metrics.text,
          textScaler: textScaler,
        );

        if (!showTimestamp) {
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: caption,
          );
        }
        if (metrics.fitsOnOneLine) {
          // The caption takes the remaining width so the time sits at the end
          // of the bubble, however wide the media makes it.
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: caption),
              const SizedBox(width: gap),
              timeRow,
            ],
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            caption,
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.only(top: gap),
                child: timeRow,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Text measurements shared by [_QaulMediaCaption]'s layout and its natural
/// width, so the bubble width and the rendered caption always agree.
class _QaulMediaCaptionMetrics {
  factory _QaulMediaCaptionMetrics(
    BuildContext context, {
    required QaulChatBubbleMessage message,
    required DateTime clock,
    required double maxWidth,
  }) {
    final isPrimary = message.messageType == MessageType.primary;
    final sheet = QaulColorSheet(Theme.of(context).brightness);
    final textColor = isPrimary ? Colors.white : sheet.incomingChatBubbleText;
    final timeStyle = ChatBubbleStyle.timeStyle.copyWith(
      color: isPrimary
          ? ChatBubbleStyle.primaryTimeColor
          : sheet.incomingChatBubbleTimestamp,
    );
    final textScaler = chatBubbleTextScaler(context);
    final content = message.content.trim();
    final emojiCount = emojiOnlyMessageCount(content);
    final textStyle = emojiCount == null
        ? ChatBubbleStyle.textStyle.copyWith(color: textColor)
        : ChatBubbleStyle.emojiOnlyTextStyle(emojiCount).copyWith(
            color: textColor,
          );
    final text = ChatInlineText.bubble(
      text: content,
      style: textStyle,
      brightness: Theme.of(context).brightness,
      isOutgoing: isPrimary,
      mentionLabels: message.mentionLabels,
    );
    final span = text.toSpan();

    final statusIconSize = textScaler.scale(14);
    final timePainter = TextPainter(
      text: TextSpan(
        text: formatQaulChatBubbleTime(message, clock),
        style: timeStyle,
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    var timeBlockWidth =
        timePainter.width + ChatBubbleStyle.gapBetweenTimeAndStatusIcon;
    timePainter.dispose();
    if (isPrimary &&
        _buildChatBubbleStatusIcon(message.status, textColor, statusIconSize) !=
            null) {
      timeBlockWidth += statusIconSize;
    }

    final inlineWidth =
        (maxWidth - ChatBubbleStyle.gapBetweenTextAndDate - timeBlockWidth)
            .clamp(0.0, double.infinity);
    final inlinePainter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: inlineWidth);
    final lineHeight =
        textScaler.scale(textStyle.fontSize!) * (textStyle.height ?? 1.2);
    final fitsOnOneLine =
        emojiCount == null && inlinePainter.height <= lineHeight * 1.1;
    final inlineTextWidth = inlinePainter.width;
    inlinePainter.dispose();

    var textWidth = inlineTextWidth;
    if (!fitsOnOneLine) {
      final stackedPainter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        textWidthBasis: TextWidthBasis.longestLine,
      )..layout(maxWidth: maxWidth);
      textWidth = stackedPainter.width;
      stackedPainter.dispose();
    }

    return _QaulMediaCaptionMetrics._(
      text: text,
      fitsOnOneLine: fitsOnOneLine,
      textWidth: textWidth,
      timeBlockWidth: timeBlockWidth,
    );
  }

  const _QaulMediaCaptionMetrics._({
    required this.text,
    required this.fitsOnOneLine,
    required this.textWidth,
    required this.timeBlockWidth,
  });

  final ChatInlineText text;
  final bool fitsOnOneLine;
  final double textWidth;
  final double timeBlockWidth;
}

/// Stacks media above its caption. The media keeps its own width; the box is
/// as wide as the wider of the media and [captionWidth], and the caption is
/// laid out at that full width so its timestamp lands at the bubble's end.
class _MediaCaptionColumn extends MultiChildRenderObjectWidget {
  _MediaCaptionColumn({
    required this.captionWidth,
    required Widget media,
    required Widget caption,
  }) : super(children: [media, caption]);

  final double captionWidth;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMediaCaptionColumn(
        captionWidth: captionWidth,
        textDirection: Directionality.of(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMediaCaptionColumn renderObject,
  ) {
    renderObject
      ..captionWidth = captionWidth
      ..textDirection = Directionality.of(context);
  }
}

class _MediaCaptionParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderMediaCaptionColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MediaCaptionParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MediaCaptionParentData> {
  _RenderMediaCaptionColumn({
    required double captionWidth,
    required TextDirection textDirection,
  }) : _captionWidth = captionWidth,
       _textDirection = textDirection;

  double _captionWidth;
  set captionWidth(double value) {
    if (value == _captionWidth) return;
    _captionWidth = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  RenderBox get _media => firstChild!;
  RenderBox get _caption => childAfter(firstChild!)!;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MediaCaptionParentData) {
      child.parentData = _MediaCaptionParentData();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(_media.getMinIntrinsicWidth(double.infinity), _captionWidth);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(_media.getMaxIntrinsicWidth(double.infinity), _captionWidth);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _media.getMinIntrinsicHeight(width) +
      _caption.getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _media.getMaxIntrinsicHeight(width) +
      _caption.getMaxIntrinsicHeight(width);

  @override
  void performLayout() {
    final media = _media;
    final caption = _caption;
    media.layout(constraints.loosen(), parentUsesSize: true);
    final width = constraints.constrainWidth(
      math.max(media.size.width, _captionWidth),
    );
    caption.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);

    (media.parentData! as _MediaCaptionParentData).offset = Offset(
      _textDirection == TextDirection.rtl ? width - media.size.width : 0,
      0,
    );
    (caption.parentData! as _MediaCaptionParentData).offset = Offset(
      0,
      media.size.height,
    );
    size = constraints.constrain(
      Size(width, media.size.height + caption.size.height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class QaulChatBubbleDisplayItem {
  const QaulChatBubbleDisplayItem({
    required this.message,
    required this.showTimestamp,
    required this.marginTop,
  });

  final QaulChatBubbleMessage message;
  final bool showTimestamp;
  final double marginTop;
}

// ---------------------------------------------------------------------------
// Public helpers
// ---------------------------------------------------------------------------

bool directChatBubblesShareMinute(
  QaulChatBubbleMessage a,
  QaulChatBubbleMessage b,
) {
  if (a.messageType != b.messageType) return false;

  if (a.senderIdBase58 != null &&
      b.senderIdBase58 != null &&
      a.senderIdBase58 != b.senderIdBase58) {
    return false;
  }

  final ta = a.sentAt;
  final tb = b.sentAt;

  return ta.year == tb.year &&
      ta.month == tb.month &&
      ta.day == tb.day &&
      ta.hour == tb.hour &&
      ta.minute == tb.minute;
}

/// Alias for [directChatBubblesShareMinute] (historical name).
bool isChatBubbleLinked(QaulChatBubbleMessage a, QaulChatBubbleMessage b) =>
    directChatBubblesShareMinute(a, b);

// ---------------------------------------------------------------------------
// Private helpers
// ---------------------------------------------------------------------------

BorderRadiusDirectional _chatBubbleBorderRadius(List<TailEdge> edges) {
  final edgeSet = edges.toSet();
  return BorderRadiusDirectional.only(
    topStart: edgeSet.contains(TailEdge.topStart)
        ? Radius.zero
        : ChatBubbleStyle.radius,
    topEnd: edgeSet.contains(TailEdge.topEnd)
        ? Radius.zero
        : ChatBubbleStyle.radius,
    bottomStart: edgeSet.contains(TailEdge.bottomStart)
        ? Radius.zero
        : ChatBubbleStyle.radius,
    bottomEnd: edgeSet.contains(TailEdge.bottomEnd)
        ? Radius.zero
        : ChatBubbleStyle.radius,
  );
}

/// The timestamp (and, for outgoing messages, the delivery tick) drawn over the
/// bottom-end corner of a full-bleed image.
class _ImageTimestampPill extends StatelessWidget {
  const _ImageTimestampPill({
    required this.timeLabel,
    required this.status,
    required this.textScaler,
  });

  final String timeLabel;

  /// Null for incoming messages, which carry no delivery tick.
  final MessageStatus? status;
  final TextScaler textScaler;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    final statusIcon = status == null
        ? null
        : _buildChatBubbleStatusIcon(
            status,
            Colors.white,
            textScaler.scale(ChatBubbleStyle.imageTimestampPillIconSize),
          );
    return DecoratedBox(
      key: const ValueKey('chat-image-timestamp-pill'),
      decoration: const BoxDecoration(
        color: ChatBubbleStyle.imageTimestampPillColor,
        borderRadius: ChatBubbleStyle.imageTimestampPillRadius,
      ),
      child: Padding(
        padding: ChatBubbleStyle.imageTimestampPillPadding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              timeLabel,
              style: ChatBubbleStyle.timeStyle,
              textScaler: textScaler,
            ),
            if (statusIcon != null) ...[
              const SizedBox(
                width: ChatBubbleStyle.gapBetweenTimeAndStatusIcon,
              ),
              statusIcon,
            ],
          ],
        ),
      ),
    );
  }
}

Widget? _buildChatBubbleStatusIcon(
  MessageStatus status,
  Color textColor,
  double iconSize,
) {
  switch (status) {
    case MessageStatus.notSent:
      return null;

    case MessageStatus.sent:
      return Icon(
        Icons.check,
        size: iconSize,
        color: textColor.withValues(alpha: 0.8),
      );

    case MessageStatus.read:
      return Icon(
        Icons.done_all,
        size: iconSize,
        color: textColor.withValues(alpha: 0.9),
      );
  }
}

/// Paints its child inset by a fixed number of logical pixels while preserving
/// the child's layout size. This keeps the selection feedback consistent for
/// short and long messages alike.
class _FixedInsetScale extends SingleChildRenderObjectWidget {
  const _FixedInsetScale({required this.inset, required super.child});

  final double inset;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFixedInsetScale(inset: inset);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderFixedInsetScale renderObject,
  ) {
    renderObject.inset = inset;
  }
}

class _RenderFixedInsetScale extends RenderProxyBox {
  _RenderFixedInsetScale({required double inset}) : _inset = inset;

  double _inset;

  set inset(double value) {
    if (_inset == value) return;
    _inset = value;
    markNeedsPaint();
  }

  /// Smallest scale applied, so tiny bubbles don't shrink out of proportion.
  static const _minScale = 0.9;

  // Scales both axes by the same factor, so the longer side loses `inset` on
  // each end and the bubble keeps its aspect ratio instead of being squashed.
  Matrix4 _transformFor(Size size) {
    final longestSide = size.longestSide;
    final scale = (1 - _inset * 2 / longestSide).clamp(_minScale, 1.0);
    final origin = size.center(Offset.zero);
    return Matrix4.identity()
      ..translateByDouble(origin.dx, origin.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-origin.dx, -origin.dy, 0, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || size.isEmpty) return;
    if (_inset == 0) {
      context.paintChild(child, offset);
      return;
    }
    context.pushTransform(
      needsCompositing,
      offset,
      _transformFor(size),
      (context, offset) => context.paintChild(child, offset),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null || size.isEmpty) return false;
    return result.addWithPaintTransform(
      transform: _transformFor(size),
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }
}

List<TailEdge> tailEdgesForPrimary(bool hasPreviousLinked, bool hasNextLinked) {
  if (!hasPreviousLinked && !hasNextLinked) return const [TailEdge.bottomEnd];

  if (hasPreviousLinked && hasNextLinked) {
    return const [TailEdge.topEnd, TailEdge.bottomEnd];
  }

  if (!hasPreviousLinked && hasNextLinked) return const [TailEdge.bottomEnd];

  return const [TailEdge.topEnd];
}

List<TailEdge> tailEdgesForSecondary(
  bool hasPreviousLinked,
  bool hasNextLinked,
) {
  if (!hasPreviousLinked && !hasNextLinked) {
    return const [TailEdge.bottomStart];
  }

  if (hasPreviousLinked && hasNextLinked) {
    return const [TailEdge.topStart, TailEdge.bottomStart];
  }

  if (!hasPreviousLinked && hasNextLinked) {
    return const [TailEdge.bottomStart];
  }

  return const [TailEdge.topStart];
}

/// Paints the light-mode selection shadow of a chat bubble.
///
/// Chat rows clip their content (flutter_chat_ui wraps each one in a
/// [SizeTransition]), which would cut off a shadow drawn inside the bubble.
/// The shadow is therefore painted on the overlay, following the bubble.
class _SelectionShadow extends StatefulWidget {
  const _SelectionShadow({
    required this.shadow,
    required this.borderRadius,
    required this.child,
  });

  final BoxShadow? shadow;
  final BorderRadiusGeometry borderRadius;
  final Widget child;

  @override
  State<_SelectionShadow> createState() => _SelectionShadowState();
}

class _SelectionShadowState extends State<_SelectionShadow> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    if (widget.shadow != null) _portal.show();
  }

  @override
  void didUpdateWidget(_SelectionShadow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldShow = widget.shadow != null;
    if (shouldShow == _portal.isShowing) return;
    // The portal can't be toggled while the tree is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (widget.shadow != null) == _portal.isShowing) return;
      widget.shadow != null ? _portal.show() : _portal.hide();
    });
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) {
        final shadow = widget.shadow;
        if (shadow == null) return const SizedBox.shrink();
        return CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _SelectionShadowPainter(
                link: _link,
                shadow: shadow,
                borderRadius: widget.borderRadius.resolve(
                  Directionality.of(context),
                ),
              ),
            ),
          ),
        );
      },
      child: CompositedTransformTarget(link: _link, child: widget.child),
    );
  }
}

class _SelectionShadowPainter extends CustomPainter {
  _SelectionShadowPainter({
    required this.link,
    required this.shadow,
    required this.borderRadius,
  });

  final LayerLink link;
  final BoxShadow shadow;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final bubbleSize = link.leaderSize;
    if (bubbleSize == null || bubbleSize.isEmpty) return;
    final bubble = borderRadius.toRRect(Offset.zero & bubbleSize);
    final reach = shadow.blurRadius * 2 + shadow.offset.distance;
    // Only the part outside the bubble, so it doesn't darken the bubble.
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(bubble.outerRect.inflate(reach))
          ..addRRect(bubble),
      )
      ..drawRRect(
        bubble.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_SelectionShadowPainter oldDelegate) =>
      shadow != oldDelegate.shadow ||
      borderRadius != oldDelegate.borderRadius ||
      link != oldDelegate.link;
}
