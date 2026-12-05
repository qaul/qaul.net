import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'chat_inline_formatting.dart';
import 'chat_mentions.dart';

/// Link colour on a chat bubble. Outgoing links stay white (underlined),
/// because no tint keeps enough contrast on the blue bubble.
Color chatLinkColor(Brightness brightness, {required bool isOutgoing}) {
  if (isOutgoing) return Colors.white;
  return brightness == Brightness.dark
      ? const Color(0xFF8AD4FF)
      : const Color(0xFF005A9C);
}

/// Subtle background behind `code` on a chat bubble.
Color chatInlineCodeBackground(
  Brightness brightness, {
  required bool isOutgoing,
}) {
  if (!isOutgoing && brightness == Brightness.dark) {
    return const Color(0x33FFFFFF);
  }
  return const Color(0x26000000);
}

/// Monospace fonts for `code`. "monospace" only resolves on Android and
/// Linux, so name the platform fonts too.
const _monospaceFonts = ['Menlo', 'Consolas', 'Courier New', 'Courier'];

/// Opens links tapped in chat bubbles below it. Without one, links are
/// styled but not tappable.
class ChatLinkHandler extends InheritedWidget {
  const ChatLinkHandler({
    super.key,
    required this.onOpenLink,
    required super.child,
  });

  final ValueChanged<Uri> onOpenLink;

  static ValueChanged<Uri>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChatLinkHandler>()?.onOpenLink;

  @override
  bool updateShouldNotify(ChatLinkHandler oldWidget) =>
      onOpenLink != oldWidget.onOpenLink;
}

/// Message text with inline formatting, links and mentions, and the colours
/// to draw them with. Builds the same spans for measuring and rendering.
@immutable
class ChatInlineText {
  const ChatInlineText({
    required this.text,
    required this.style,
    required this.linkColor,
    required this.codeBackgroundColor,
    this.mentionLabels = const [],
    this.mentionBackgroundColor,
  });

  /// Text on a chat bubble, with the bubble's colours.
  factory ChatInlineText.bubble({
    required String text,
    required TextStyle style,
    required Brightness brightness,
    required bool isOutgoing,
    Iterable<String> mentionLabels = const [],
  }) {
    return ChatInlineText(
      text: text,
      style: style,
      linkColor: chatLinkColor(brightness, isOutgoing: isOutgoing),
      codeBackgroundColor: chatInlineCodeBackground(
        brightness,
        isOutgoing: isOutgoing,
      ),
      mentionLabels: mentionLabels,
      mentionBackgroundColor: chatMentionBubbleBackground(brightness),
    );
  }

  final String text;
  final TextStyle style;
  final Color linkColor;
  final Color codeBackgroundColor;
  final Iterable<String> mentionLabels;
  final Color? mentionBackgroundColor;

  /// The spans for [text]. [linkRecognizer] gives the recognizer for the
  /// [linkIndex]th link; leave it null when only measuring.
  TextSpan toSpan({
    GestureRecognizer? Function(int linkIndex, Uri link)? linkRecognizer,
  }) {
    final segments = parseChatInlineFormatting(text);
    if (segments.length == 1 && segments.first.isPlain) {
      return _mentions(text, style);
    }
    var linkIndex = 0;
    return TextSpan(
      style: style,
      children: [
        for (final segment in segments)
          if (segment.link case final link?)
            _link(segment, linkRecognizer?.call(linkIndex++, link))
          else
            _mentions(
              segment.text,
              _styled(segment.styles),
              enabled: !segment.styles.contains(ChatInlineStyle.code),
            ),
      ],
    );
  }

  TextSpan _link(ChatInlineSegment segment, GestureRecognizer? recognizer) {
    final style = _styled(segment.styles);
    return TextSpan(
      text: segment.text,
      recognizer: recognizer,
      mouseCursor: recognizer == null ? null : SystemMouseCursors.click,
      style: style.copyWith(
        color: linkColor,
        decorationColor: linkColor,
        decoration: TextDecoration.combine([
          TextDecoration.underline,
          if (style.decoration case final decoration?) decoration,
        ]),
      ),
    );
  }

  TextSpan _mentions(String text, TextStyle style, {bool enabled = true}) {
    return buildChatMentionTextSpan(
      text: text,
      style: style,
      mentionLabels: enabled ? mentionLabels : const [],
      mentionBackgroundColor: mentionBackgroundColor,
    );
  }

  TextStyle _styled(Set<ChatInlineStyle> styles) {
    if (styles.isEmpty) return style;
    final code = styles.contains(ChatInlineStyle.code);
    return style.copyWith(
      fontWeight: styles.contains(ChatInlineStyle.bold)
          ? FontWeight.bold
          : null,
      fontStyle: styles.contains(ChatInlineStyle.italic)
          ? FontStyle.italic
          : null,
      decoration: styles.contains(ChatInlineStyle.strike)
          ? TextDecoration.lineThrough
          : null,
      fontFamily: code ? 'monospace' : null,
      fontFamilyFallback: code
          ? [..._monospaceFonts, ...?style.fontFamilyFallback]
          : null,
      backgroundColor: code ? codeBackgroundColor : null,
    );
  }
}

/// Renders [ChatInlineText] and opens its links through the nearest
/// [ChatLinkHandler].
class ChatInlineRichText extends StatefulWidget {
  const ChatInlineRichText({
    super.key,
    required this.text,
    required this.textScaler,
    this.textAlign = TextAlign.left,
    this.textWidthBasis = TextWidthBasis.longestLine,
  });

  final ChatInlineText text;
  final TextScaler textScaler;
  final TextAlign textAlign;
  final TextWidthBasis textWidthBasis;

  @override
  State<ChatInlineRichText> createState() => _ChatInlineRichTextState();
}

class _ChatInlineRichTextState extends State<ChatInlineRichText> {
  /// Reused across builds: disposing a recognizer would drop a tap that is
  /// in progress, and the bubble rebuilds while it is pressed.
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _recognizer(
    int index,
    Uri link,
    ValueChanged<Uri> openLink,
  ) {
    while (_recognizers.length <= index) {
      _recognizers.add(TapGestureRecognizer());
    }
    return _recognizers[index]..onTap = () => openLink(link);
  }

  @override
  Widget build(BuildContext context) {
    final openLink = ChatLinkHandler.maybeOf(context);
    var hasLinks = false;
    final span = widget.text.toSpan(
      linkRecognizer: openLink == null
          ? null
          : (index, link) {
              hasLinks = true;
              return _recognizer(index, link, openLink);
            },
    );
    final text = RichText(
      text: span,
      textScaler: widget.textScaler,
      textAlign: widget.textAlign,
      textWidthBasis: widget.textWidthBasis,
    );
    if (!hasLinks) return text;
    // Wins the long press over a link's tap. The message's pointer listener
    // still sees the press and opens its context menu.
    return GestureDetector(
      onLongPress: () {},
      excludeFromSemantics: true,
      child: text,
    );
  }
}
