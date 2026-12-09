import 'package:flutter/material.dart';

import '../../l10n/qaul_components_l10n_ext.dart';
import '../shell/qaul_header_bar.dart';
import '../shell/qaul_header_glyphs.dart';
import '../users/qaul_avatar.dart';

const double kChatHeaderToolbarHeight = kQaulHeaderHeight;
const double kChatHeaderAvatarSize = 40;
const double _kControlTapTargetSize = 40;
// Penpot: the dots' right edge sits 18 from the screen edge, i.e. 10 inside
// the tap target given the header's 8 px trailing inset.
const double _kMenuGlyphEndInset = 10;

class ChatHeaderMenuEntry {
  const ChatHeaderMenuEntry({required this.id, required this.label});

  final String id;
  final String label;
}

class _ChatHeaderOverflowMenuButton extends StatelessWidget {
  const _ChatHeaderOverflowMenuButton({
    required this.entries,
    required this.onSelected,
  });

  final List<ChatHeaderMenuEntry> entries;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: const ValueKey('chat-header-overflow-menu'),
      tooltip: MaterialLocalizations.of(context).showMenuTooltip,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final entry in entries)
          PopupMenuItem<String>(value: entry.id, child: Text(entry.label)),
      ],
      child: const SizedBox.square(
        dimension: _kControlTapTargetSize,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: _kMenuGlyphEndInset),
            child: QaulHeaderMoreGlyph(
              key: ValueKey('chat-header-overflow-glyph'),
              color: kQaulHeaderControlColor,
            ),
          ),
        ),
      ),
    );
  }
}

class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.onBackPressed,
    this.backButtonTooltip,
    required this.avatar,
    required String displayName,
    required this.isOnline,
    required this.onlineLabel,
    required this.lastSeenLabel,
    this.showOnlineIndicatorWhenOnline = true,
    this.showBackButton = true,
    this.applyTopSafeArea = true,
    this.extraTopPadding = 0,
    this.menuEntries = const [],
    this.onMenuSelected,
  }) : _isGroup = false,
       _primaryTitle = displayName,
       _membersCount = null,
       _formatMembersCount = null;

  const ChatHeader.group({
    super.key,
    required this.onBackPressed,
    this.backButtonTooltip,
    required this.avatar,
    required String groupName,
    required int membersCount,
    String Function(int count)? formatMembersCount,
    this.showBackButton = true,
    this.applyTopSafeArea = true,
    this.extraTopPadding = 0,
    this.menuEntries = const [],
    this.onMenuSelected,
  }) : _isGroup = true,
       _primaryTitle = groupName,
       _membersCount = membersCount,
       _formatMembersCount = formatMembersCount,
       isOnline = false,
       onlineLabel = '',
       lastSeenLabel = '',
       showOnlineIndicatorWhenOnline = false;

  final VoidCallback onBackPressed;
  final String? backButtonTooltip;
  final Widget avatar;
  final bool _isGroup;
  final String _primaryTitle;
  final int? _membersCount;
  final String Function(int count)? _formatMembersCount;
  final bool isOnline;
  final String onlineLabel;
  final String lastSeenLabel;
  final bool showOnlineIndicatorWhenOnline;
  final bool showBackButton;
  final bool applyTopSafeArea;
  final double extraTopPadding;
  final List<ChatHeaderMenuEntry> menuEntries;
  final ValueChanged<String>? onMenuSelected;

  String _subtitle(BuildContext context) {
    if (_isGroup) {
      final formatMembersCount =
          _formatMembersCount ??
          (count) => qaulChatHeaderMembersCountLabel(context, count);
      return formatMembersCount(_membersCount!);
    }
    return isOnline ? onlineLabel : lastSeenLabel;
  }

  bool get _showOnlineDot =>
      !_isGroup && showOnlineIndicatorWhenOnline && isOnline;

  @override
  Widget build(BuildContext context) {
    final subtitle = _subtitle(context);
    final menu = menuEntries.isNotEmpty && onMenuSelected != null
        ? _ChatHeaderOverflowMenuButton(
            entries: menuEntries,
            onSelected: onMenuSelected!,
          )
        : null;

    return QaulHeaderBar(
      surfaceKey: const ValueKey('chat-header-surface'),
      showBackButton: showBackButton,
      onBackPressed: onBackPressed,
      backButtonKey: const ValueKey('chat-header-back-button'),
      backButtonTooltip: backButtonTooltip,
      hasSubtitle: subtitle.isNotEmpty,
      applyTopSafeArea: applyTopSafeArea,
      extraTopPadding: extraTopPadding,
      actions: [?menu],
      child: Row(
        children: [
          _AvatarWithOnlineBadge(
            showOnline: _showOnlineDot,
            child: SizedBox.square(
              key: const ValueKey('chat-header-avatar'),
              dimension: kChatHeaderAvatarSize,
              child: avatar,
            ),
          ),
          const SizedBox(width: kQaulHeaderVisualTitleGap),
          Expanded(
            child: QaulHeaderTitle(title: _primaryTitle, subtitle: subtitle),
          ),
        ],
      ),
    );
  }
}

class _AvatarWithOnlineBadge extends StatelessWidget {
  const _AvatarWithOnlineBadge({required this.showOnline, required this.child});

  final bool showOnline;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return QaulAvatarBadge(
      size: QaulAvatarSize.small,
      isVisible: showOnline,
      child: child,
    );
  }
}
