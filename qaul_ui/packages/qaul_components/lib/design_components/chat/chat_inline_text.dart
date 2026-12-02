import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'chat_inline_formatting.dart';
import 'chat_mentions.dart';

class _LinkSpan extends TextSpan {
  const _LinkSpan({required this.url, required super.text, super.style});

  final String url;
}

/// Creates the same spans for measuring and rendering the message.
TextSpan buildChatInlineTextSpan({
  required String text,
  required TextStyle style,
  Iterable<String> mentionLabels = const [],
  Color? mentionBackgroundColor,
}) {
  final parts = parseChatInlineFormatting(text);
  if (parts.length == 1 &&
      !parts.first.bold &&
      !parts.first.italic &&
      !parts.first.strike &&
      !parts.first.code &&
      parts.first.url == null) {
    return buildChatMentionTextSpan(
      text: text,
      style: style,
      mentionLabels: mentionLabels,
      mentionBackgroundColor: mentionBackgroundColor,
    );
  }
  return TextSpan(
    style: style,
    children: [
      for (final part in parts)
        if (part.url != null)
          _LinkSpan(
            url: part.url!,
            text: part.text,
            style: style.copyWith(
              fontWeight: part.bold ? FontWeight.bold : null,
              fontStyle: part.italic ? FontStyle.italic : null,
              decoration: part.strike
                  ? TextDecoration.combine([
                      TextDecoration.underline,
                      TextDecoration.lineThrough,
                    ])
                  : TextDecoration.underline,
              color: (style.color ?? Colors.white).computeLuminance() > 0.5
                  ? const Color(0xFFB3E5FC)
                  : const Color(0xFF005A9C),
            ),
          )
        else
          buildChatMentionTextSpan(
            text: part.text,
            style: style.copyWith(
              fontWeight: part.bold ? FontWeight.bold : null,
              fontStyle: part.italic ? FontStyle.italic : null,
              decoration: part.strike ? TextDecoration.lineThrough : null,
              fontFamily: part.code ? 'monospace' : null,
              backgroundColor: part.code ? const Color(0x33000000) : null,
            ),
            mentionLabels: part.code ? const [] : mentionLabels,
            mentionBackgroundColor: mentionBackgroundColor,
          ),
    ],
  );
}

/// Owns link recognizers so they are disposed when the message is removed.
class ChatInlineRichText extends StatefulWidget {
  const ChatInlineRichText({
    super.key,
    required this.text,
    required this.textScaler,
    this.textAlign = TextAlign.start,
    this.textWidthBasis = TextWidthBasis.parent,
    this.onOpenLink,
  });

  final InlineSpan text;
  final TextScaler textScaler;
  final TextAlign textAlign;
  final TextWidthBasis textWidthBasis;
  final ValueChanged<Uri>? onOpenLink;

  @override
  State<ChatInlineRichText> createState() => _ChatInlineRichTextState();
}

class _ChatInlineRichTextState extends State<ChatInlineRichText> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  TextSpan _interactiveSpan(TextSpan span) {
    TapGestureRecognizer? recognizer;
    if (span is _LinkSpan) {
      final url = span.url;
      recognizer = TapGestureRecognizer()
        ..onTap = () {
          final uri = Uri.tryParse(
            url.toLowerCase().startsWith('www.') ? 'https://$url' : url,
          );
          if (uri == null || uri.host.isEmpty) return;
          if (widget.onOpenLink != null) {
            widget.onOpenLink!(uri);
          } else {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        };
      _recognizers.add(recognizer);
    }
    return TextSpan(
      text: span.text,
      style: span.style,
      recognizer: recognizer,
      mouseCursor: recognizer == null ? null : SystemMouseCursors.click,
      children: span.children
          ?.map((child) => _interactiveSpan(child as TextSpan))
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
    final span = _interactiveSpan(widget.text as TextSpan);
    return GestureDetector(
      // Compete with a link tap on long press; the message's pointer listener
      // still receives the gesture and opens its context menu.
      onLongPress: _recognizers.isEmpty ? null : () {},
      child: RichText(
        text: span,
        textScaler: widget.textScaler,
        textAlign: widget.textAlign,
        textWidthBasis: widget.textWidthBasis,
      ),
    );
  }
}
