import 'package:flutter/material.dart';
import 'package:utils/utils.dart';

/// Display-only data rendered above the chat composer.
@immutable
class ChatFooterPreviewData {
  const ChatFooterPreviewData({
    required this.title,
    required this.content,
    this.leading,
    this.titleIsFileName = false,
  });

  final String title;

  /// Shortens the title in the middle so a file extension stays visible.
  final bool titleIsFileName;
  final String content;
  final Widget? leading;
}

/// A dismissible preview shown above the chat composer.
///
/// This component is controlled by its parent and can represent a reply,
/// attachment, or another pending chat action.
class ChatFooterPreview extends StatelessWidget {
  const ChatFooterPreview({
    super.key,
    required this.data,
    required this.onDismiss,
    this.dismissTooltip,
    this.dismissKey,
    this.surfaceKey,
  });

  final ChatFooterPreviewData data;
  final VoidCallback? onDismiss;
  final String? dismissTooltip;
  final Key? dismissKey;
  final Key? surfaceKey;

  static const _darkBackground = Color(0xFF2D2D2D);
  static const _lightBackground = Color(0xFFE5E5EA);
  static const _darkText = Colors.white;
  static const _lightText = Color(0xFF252525);
  static const _closeColor = Color(0xFF999999);
  static const _horizontalPadding = 12.0;
  static const _verticalPadding = 8.0;
  static const _radius = 4.0;
  static const _closeTapTarget = 40.0;
  static const _closeGlyphSize = Size(15, 15.24);
  static const _closeGlyphTop = 10.0;
  static const _closeGlyphEnd = 11.0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? _darkText : _lightText;

    return DecoratedBox(
      key: surfaceKey ?? const ValueKey('chat-footer-preview'),
      decoration: BoxDecoration(
        color: isDark ? _darkBackground : _lightBackground,
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: _horizontalPadding,
              end: _closeTapTarget,
              top: _verticalPadding,
              bottom: _verticalPadding,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (data.leading case final leading?) ...[
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: SizedBox.square(
                      dimension: 32,
                      child: Center(child: leading),
                    ),
                  ),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PreviewTitle(
                        title: data.title.trim(),
                        isFileName: data.titleIsFileName,
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.content.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          height: 1.2,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          PositionedDirectional(
            top: 0,
            end: 0,
            child: _DismissButton(
              key: dismissKey ?? const ValueKey('dismiss-chat-footer-preview'),
              tooltip:
                  dismissTooltip ??
                  MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: onDismiss,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewTitle extends StatelessWidget {
  const _PreviewTitle({
    required this.title,
    required this.isFileName,
    required this.style,
  });

  final String title;
  final bool isFileName;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (!isFileName) {
      return Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScaler = MediaQuery.textScalerOf(context);
        final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
        return Text(
          shortenFileName(
            title,
            maxWidth: constraints.maxWidth,
            style: effectiveStyle,
            textScaler: textScaler,
            textDirection: Directionality.of(context),
            locale: Localizations.maybeLocaleOf(context),
          ),
          semanticsLabel: title,
          maxLines: 1,
          softWrap: false,
          style: effectiveStyle,
          textScaler: textScaler,
        );
      },
    );
  }
}

/// The thin cross from the Penpot "Close - Cross" shape, inside a 40 px tap
/// target anchored to the preview's top-end corner.
class _DismissButton extends StatelessWidget {
  const _DismissButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Tooltip(
        message: tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkResponse(
            onTap: onPressed,
            radius: ChatFooterPreview._closeTapTarget / 2,
            child: const SizedBox.square(
              dimension: ChatFooterPreview._closeTapTarget,
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    top: ChatFooterPreview._closeGlyphTop,
                    end: ChatFooterPreview._closeGlyphEnd,
                  ),
                  child: CustomPaint(
                    size: ChatFooterPreview._closeGlyphSize,
                    painter: _CrossPainter(ChatFooterPreview._closeColor),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 0.4;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.square
      ..isAntiAlias = true;
    canvas
      ..drawLine(
        const Offset(inset, inset),
        Offset(size.width - inset, size.height - inset),
        paint,
      )
      ..drawLine(
        Offset(size.width - inset, inset),
        Offset(inset, size.height - inset),
        paint,
      );
  }

  @override
  bool shouldRepaint(_CrossPainter oldDelegate) => oldDelegate.color != color;
}
