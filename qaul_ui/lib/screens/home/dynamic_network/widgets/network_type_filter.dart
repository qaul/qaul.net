part of '../dynamic_network_screen.dart';

/// The currently active filter.
final _networkTypeFilter = StateProvider((_) => NetworkTypeFilter.all);

/// The network as the view draws it, for the current filter.
final _networkTopology = Provider<NetworkTopology>((ref) {
  final filter = ref.watch(_networkTypeFilter);
  final defaultUser = ref.watch(defaultUserProvider)!;
  return NetworkTopology.fromUsers(
    defaultUser,
    ref.watch(usersStoreProvider),
    filter: filter,
  );
});

class _NetworkTypeFilterToolbar extends HookConsumerWidget {
  const _NetworkTypeFilterToolbar();

  static const _buttonSize = 40.0;
  static const _padding = 4.0;
  static const _margin = 16.0;

  /// Height the toolbar takes, with its margin.
  static const height = _buttonSize + 2 * (_padding + _margin);

  static final List<NetworkTypeFilter> availableFilters = [
    if (Platform.isAndroid || Platform.isLinux) NetworkTypeFilter.bluetooth,
    NetworkTypeFilter.lan,
    NetworkTypeFilter.internet,
    NetworkTypeFilter.all,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(_networkTypeFilter);

    Color bgColorFor(NetworkTypeFilter t) {
      return filter == t ? Colors.lightBlue : Colors.blueGrey.shade200;
    }

    final buttons = List.generate(availableFilters.length, (i) {
      final filter = availableFilters[i];
      return filterButton(
        context,
        filter: filter,
        backgroundColor: bgColorFor(filter),
        onTap: () => ref.read(_networkTypeFilter.notifier).state = filter,
      );
    }).intersperse(const SizedBox(width: 8)).toList();

    return Container(
      padding: const EdgeInsets.all(_padding),
      margin: const EdgeInsets.all(_margin),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(200.0),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: buttons),
    );
  }

  Widget filterButton(
    BuildContext context, {
    required NetworkTypeFilter filter,
    required Color backgroundColor,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: labelFor(filter, context: context),
        child: CircleAvatar(
          radius: _buttonSize / 2,
          foregroundColor: Colors.white,
          backgroundColor: backgroundColor,
          child: iconFor(filter, context: context),
        ),
      ),
    );
  }

  Widget iconFor(NetworkTypeFilter filter, {required BuildContext context}) {
    switch (filter) {
      case NetworkTypeFilter.bluetooth:
        return const Icon(Icons.bluetooth);
      case NetworkTypeFilter.lan:
        return const Icon(Icons.wifi);
      case NetworkTypeFilter.internet:
        return const Icon(CupertinoIcons.globe);
      case NetworkTypeFilter.all:
        return SvgPicture.asset(
          'assets/icons/network-outlined.svg',
          package: 'qaul_components',
          colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcATop),
        );
    }
  }

  String labelFor(NetworkTypeFilter filter, {required BuildContext context}) {
    switch (filter) {
      case NetworkTypeFilter.bluetooth:
        return 'Bluetooth';
      case NetworkTypeFilter.lan:
        return 'LAN';
      case NetworkTypeFilter.internet:
        return 'Internet';
      case NetworkTypeFilter.all:
        return AppLocalizations.of(context)!.allConnectionsFilterLabel;
    }
  }
}
