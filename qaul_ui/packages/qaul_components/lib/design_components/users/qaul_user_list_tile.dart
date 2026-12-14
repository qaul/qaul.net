import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../styles/qaul_color_sheet.dart';
import '../../styles/qaul_typography.dart';

/// Delivery indicator for the last outgoing text message.
enum QaulUserListDeliveryStatus { none, sending, sent, delivered }

/// A text-only user or conversation tile. The parent owns spacing between tiles.
class QaulUserListTile extends StatelessWidget {
  const QaulUserListTile({
    super.key,
    required this.avatar,
    required this.name,
    required this.message,
    required this.date,
    this.sender,
    this.unreadLabel,
    this.deliveryStatus = QaulUserListDeliveryStatus.none,
    this.selected = false,
    this.onTap,
  });

  /// An avatar supplied by the caller, including its online indicator if needed.
  final Widget avatar;
  final String name;
  final String message;
  final String date;
  final String? sender;

  /// A formatted, localized unread count. Takes precedence over delivery status.
  final String? unreadLabel;
  final QaulUserListDeliveryStatus deliveryStatus;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = QaulColorSheet(Theme.of(context).brightness);
    final foreground = colors.incomingChatBubbleText;
    final muted = colors.incomingChatBubbleTimestamp;
    final hasUnread = unreadLabel != null && unreadLabel!.isNotEmpty;
    const nameStyle = TextStyle(
      fontFamily: kQaulFontFamily,
      fontSize: 16,
      fontWeight: FontWeight.w500,
      height: 1.25,
    );
    const messageStyle = TextStyle(
      fontFamily: kQaulFontFamily,
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 20 / 14,
    );
    const dateStyle = TextStyle(
      fontFamily: kQaulFontFamily,
      fontSize: 12,
      height: 1.25,
    );

    return Material(
      color: selected ? colors.surfaceContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: selected ? const EdgeInsets.all(6) : EdgeInsets.zero,
          child: Semantics(
            selected: selected,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final available = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : 360.0;
                final leadingWidth = math.min(60.0, available);
                final trailingWidth = math.min(
                  90.0,
                  math.max(0.0, available - leadingWidth) * 0.4,
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: leadingWidth,
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: avatar,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 28,
                            child: Align(
                              alignment: AlignmentDirectional.topStart,
                              child: Text(
                                name,
                                style: nameStyle.copyWith(color: foreground),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          Text.rich(
                            TextSpan(
                              style: messageStyle.copyWith(color: foreground),
                              children: [
                                if (sender != null && sender!.isNotEmpty)
                                  TextSpan(
                                    text: '$sender: ',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                TextSpan(text: message),
                              ],
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: trailingWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 28,
                            child: Align(
                              alignment: AlignmentDirectional.topEnd,
                              child: Text(
                                date,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: dateStyle.copyWith(
                                  color: muted,
                                  fontWeight: hasUnread
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ),
                          if (hasUnread)
                            _UnreadBadge(label: unreadLabel!)
                          else if (deliveryStatus !=
                              QaulUserListDeliveryStatus.none)
                            _DeliveryIndicator(
                              status: deliveryStatus,
                              color: muted,
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('user-list-unread-badge'),
    constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
    padding: const EdgeInsets.symmetric(horizontal: 5),
    decoration: BoxDecoration(
      color: const Color(0xFF00AEEF),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 1,
      style: const TextStyle(
        fontFamily: kQaulFontFamily,
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        height: 20 / 12,
      ),
    ),
  );
}

class _DeliveryIndicator extends StatelessWidget {
  const _DeliveryIndicator({required this.status, required this.color});
  final QaulUserListDeliveryStatus status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (status == QaulUserListDeliveryStatus.sending) {
      return SizedBox.square(
        key: const ValueKey('user-list-delivery-sending'),
        dimension: 20,
        child: CustomPaint(painter: _PendingIndicatorPainter(color)),
      );
    }
    return Container(
      key: const ValueKey('user-list-delivery-status'),
      width: 24,
      height: 20,
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(
        status == QaulUserListDeliveryStatus.delivered
            ? Icons.done_all
            : Icons.done,
        color: color,
        size: 16,
      ),
    );
  }
}

class _PendingIndicatorPainter extends CustomPainter {
  const _PendingIndicatorPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final rect = (Offset.zero & size).deflate(1);
    for (var i = 0; i < 8; i++) {
      canvas.drawArc(rect, i * math.pi / 4, math.pi / 8, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PendingIndicatorPainter oldDelegate) =>
      color != oldDelegate.color;
}
