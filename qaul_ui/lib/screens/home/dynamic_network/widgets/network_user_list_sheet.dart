part of '../dynamic_network_screen.dart';

class _NetworkListEntry {
  const _NetworkListEntry({
    required this.via,
    required this.onTap,
    this.user,
    this.trailing,
  });

  /// `null` for a neighbour with no visible user.
  final User? user;
  final String via;
  final String? trailing;
  final VoidCallback onTap;
}

/// The neighbours the "+N" badge on the ring around me stands for.
class _NetworkUserListSheet extends StatelessWidget {
  const _NetworkUserListSheet({required this.entries, this.onClosePressed});

  final List<_NetworkListEntry> entries;
  final VoidCallback? onClosePressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.5;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20.0),
      padding: const EdgeInsets.only(top: 16.0),
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20.0)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: GestureDetector(
              onTap: onClosePressed,
              child: const Icon(Icons.close_rounded),
            ),
          ),
          const SizedBox(height: 4),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 8),
              itemCount: entries.length,
              itemBuilder: (context, index) => _row(context, entries[index]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, _NetworkListEntry entry) {
    final theme = Theme.of(context).textTheme;
    final trailing = entry.trailing == null
        ? null
        : Text(entry.trailing!, style: theme.bodySmall);

    final user = entry.user;
    if (user != null) {
      return QaulListTile.user(
        user,
        onTap: entry.onTap,
        trailingMetadata: trailing,
        avatarTapRoutesToDetailsScreen: false,
      );
    }

    // A neighbour without a visible user has no name to show, only its id.
    final outline = Theme.of(context).colorScheme.outline;
    return InkWell(
      onTap: entry.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: outline, width: 2),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Text(
                entry.via,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.bodySmall,
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }
}
