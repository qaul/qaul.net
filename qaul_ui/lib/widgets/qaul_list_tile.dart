part of 'widgets.dart';

class QaulListTile extends StatelessWidget {
  const QaulListTile._({
    super.key,
    this.user,
    this.room,
    this.content,
    this.trailingIcon,
    this.trailingMetadata,
    this.trailingInkInset = 0,
    this.onTap,
    this.useUserColorOnName = false,
    this.tapRoutesToDetailsScreen = false,
    this.nameTapRoutesToDetailsScreen = false,
    this.avatarTapRoutesToDetailsScreen = true,
    this.isContentSelectable = false,
    this.unreadCount,
  })  : assert(trailingIcon == null || trailingMetadata == null),
        assert(user != null || room != null);

  factory QaulListTile.user(
    User user, {
    Key? key,
    Widget? content,
    Widget? trailingIcon,
    Widget? trailingMetadata,
    double trailingInkInset = 0,
    VoidCallback? onTap,
    bool isThreeLine = false,
    bool useUserColorOnName = false,
    bool tapRoutesToDetailsScreen = false,
    bool nameTapRoutesToDetailsScreen = false,
    bool avatarTapRoutesToDetailsScreen = true,
    bool isContentSelectable = false,
    int? unreadCount,
  }) {
    return QaulListTile._(
      user: user,
      key: key,
      content: content,
      trailingIcon: trailingIcon,
      trailingMetadata: trailingMetadata,
      trailingInkInset: trailingInkInset,
      onTap: onTap,
      tapRoutesToDetailsScreen: tapRoutesToDetailsScreen,
      nameTapRoutesToDetailsScreen: nameTapRoutesToDetailsScreen,
      avatarTapRoutesToDetailsScreen: avatarTapRoutesToDetailsScreen,
      useUserColorOnName: useUserColorOnName,
      isContentSelectable: isContentSelectable,
      unreadCount: unreadCount,
    );
  }

  factory QaulListTile.group(
    ChatRoom room, {
    Key? key,
    Widget? content,
    Widget? trailingIcon,
    Widget? trailingMetadata,
    double trailingInkInset = 0,
    VoidCallback? onTap,
    bool isThreeLine = false,
    bool useUserColorOnName = false,
    int? unreadCount,
  }) {
    return QaulListTile._(
      room: room,
      key: key,
      content: content,
      trailingIcon: trailingIcon,
      trailingMetadata: trailingMetadata,
      trailingInkInset: trailingInkInset,
      onTap: onTap,
      useUserColorOnName: useUserColorOnName,
      tapRoutesToDetailsScreen: false,
      avatarTapRoutesToDetailsScreen: false,
      unreadCount: unreadCount,
    );
  }

  final User? user;

  final ChatRoom? room;

  final Widget? content;

  final Widget? trailingIcon;

  final Widget? trailingMetadata;

  /// Space between the trailing widget's box and its ink on the end side (a
  /// glyph's margin, an icon button's padding): the tile's end padding gives
  /// way to it so that the ink ends on the margin.
  final double trailingInkInset;

  /// Override the behavior of tapping this tile, regardless of the value of [tapRoutesToDetailsScreen]
  final VoidCallback? onTap;

  /// If set to [true], when [onTap] is [null], tapping on the [QaulListTile]
  /// will open the [UserDetailsScreen] for this [user].
  ///
  /// Set to [false] to disable this behavior.
  final bool tapRoutesToDetailsScreen;

  final bool nameTapRoutesToDetailsScreen;

  final bool avatarTapRoutesToDetailsScreen;

  final bool useUserColorOnName;

  final bool isContentSelectable;

  final int? unreadCount;

  Color get _userColor => colorGenerationStrategy(user!.idBase58);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;

    final username = Text(
      user?.name ?? room?.name ?? 'Undefined Name',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.bodyLarge!.copyWith(
        fontWeight: FontWeight.bold,
        color: useUserColorOnName ? _userColor : theme.bodyLarge!.color,
      ),
    );

    Widget title = trailingIcon != null
        ? username
        : Row(
            textBaseline: TextBaseline.alphabetic,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            children: [
              Expanded(child: username),
              if (trailingMetadata != null) trailingMetadata!,
            ],
          );

    final onTapFallback = !tapRoutesToDetailsScreen
        ? null
        : () => _navigateToUserDetailsScreen(context, user!);

    final onNameTapFallback = !nameTapRoutesToDetailsScreen
        ? null
        : () => _navigateToUserDetailsScreen(context, user!);

    final onAvatarTapFallback = !avatarTapRoutesToDetailsScreen
        ? null
        : () => _navigateToUserDetailsScreen(context, user!);

    Widget leading =
        user != null ? QaulAvatar.small(user: user) : QaulAvatar.groupSmall();

    if (onAvatarTapFallback != null) {
      leading = GestureDetector(onTap: onAvatarTapFallback, child: leading);
    }

    final uc = unreadCount;
    if (uc != null && uc > 0) {
      final label = uc > 99 ? '99+' : '$uc';
      leading = Badge(
        showBadge: true,
        badgeAnimation: const BadgeAnimation.slide(toAnimate: false),
        badgeStyle: const BadgeStyle(
          badgeColor: Colors.lightBlue,
          elevation: 0,
        ),
        badgeContent: Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        position: BadgePosition.topEnd(top: -4, end: -4),
        child: leading,
      );
    }

    Widget tileTitle = title;
    if (onNameTapFallback != null) {
      tileTitle = GestureDetector(
        onTap: onNameTapFallback,
        child: title,
      );
    }

    Widget? contentWidget = content;
    if (content != null && isContentSelectable) {
      contentWidget = SelectionArea(child: content!);
    }
    if (contentWidget != null && trailingMetadata != null) {
      // The content runs under the trailing metadata; only the metadata's
      // glyph may reach into the end padding.
      contentWidget = Padding(
        padding: EdgeInsetsDirectional.only(end: trailingInkInset),
        child: contentWidget,
      );
    }

    return InkWell(
      onTap: onTap ?? onTapFallback,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: qc.kQaulPageMargin,
          end: qc.qaulEdgePadding(trailingInkInset),
          top: 8,
          bottom: 8,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            leading,
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  tileTitle,
                  if (contentWidget != null) ...[
                    const SizedBox(height: 4),
                    contentWidget,
                  ]
                ],
              ),
            ),
            trailingIcon ?? const SizedBox(),
          ],
        ),
      ),
    );
  }

  void _navigateToUserDetailsScreen(BuildContext c, User? u) {
    if (u == null) return;
    Navigator.push(
        c, MaterialPageRoute(builder: (_) => UserDetailsScreen(user: u)));
  }
}
