part of 'tab.dart';

class _Users extends BaseTab {
  const _Users({super.key});

  @override
  _UsersState createState() => _UsersState();
}

class _UsersState extends _BaseTabState<_Users> {
  static const _pageSize = 50;
  late final ScrollController _scrollController;
  bool _isLoadingMore = false;
  bool _isSearchOpen = false;
  bool _hasScrolled = false;
  bool _hasMore = true;
  int _currentOffset = 0;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshUsers();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final scrolled = _scrollController.offset > 0;
    if (_hasScrolled != scrolled) setState(() => _hasScrolled = scrolled);
    if (_isSearchOpen && !ref.read(usersSearchProvider).isActive) return;
    if (_scrollController.position.pixels <
        _scrollController.position.maxScrollExtent * 0.8) {
      return;
    }
    final search = ref.read(usersSearchProvider);
    if (search.isActive) {
      _loadMoreSearchResults();
    } else {
      _loadMoreUsers();
    }
  }

  Future<void> _loadMoreSearchResults() async {
    final search = ref.read(usersSearchProvider);
    if (_isLoadingMore || !search.hasMore || search.isLoading) return;

    setState(() => _isLoadingMore = true);
    try {
      await ref.read(usersSearchProvider.notifier).loadMore();
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _updatePaginationFromResult(PaginatedUsers? result) {
    final paginationState = result?.pagination;
    if (paginationState != null) {
      setState(() => _hasMore = paginationState.hasMore);
      _currentOffset = paginationState.offset + paginationState.limit;
      return;
    }
    _currentOffset += _pageSize;
  }

  Future<void> _loadMoreUsers() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() => _isLoadingMore = true);
    try {
      final result = await ref
          .read(usersStoreProvider.notifier)
          .getMoreUsers(_currentOffset, limit: _pageSize);
      _updatePaginationFromResult(result);
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _refreshUsers() async {
    _currentOffset = 0;
    setState(() => _hasMore = true);
    final store = ref.read(usersStoreProvider.notifier);
    final result = await store.getUsers(offset: 0, limit: _pageSize);
    _updatePaginationFromResult(result);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    ref.listen(usersStoreProvider, (previous, next) {
      final pagination = ref.read(usersStoreProvider.notifier).pagination;
      if (pagination != null && !pagination.hasMore) {
        setState(() => _hasMore = false);
      }
    });

    final search = ref.watch(usersSearchProvider);
    final searchController = useTextEditingController();
    final isLoading =
        _isLoadingMore ||
        (search.isActive && search.isLoading && search.results.isEmpty);

    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: qaulPageAppBar(
        context,
        title: l10n.usersNavButtonTooltip,
        showBackButton: false,
        searchTooltip: l10n.searchUser,
        showShadow:
            !_isSearchOpen ||
            _hasScrolled ||
            Theme.of(context).brightness == Brightness.dark,
        onSearchPressed: () {
          setState(() {
            _isSearchOpen = !_isSearchOpen;
            _hasScrolled = false;
          });
          if (_scrollController.hasClients) _scrollController.jumpTo(0);
          if (!_isSearchOpen) {
            searchController.clear();
            ref.read(usersSearchProvider.notifier).clear();
            FocusScope.of(context).unfocus();
          }
        },
      ),
      body: Column(
        children: [
          if (_isSearchOpen)
            QaulSimpleSearchField(
              controller: searchController,
              hintText: l10n.searchUser,
              autofocus: true,
              onChanged: ref.read(usersSearchProvider.notifier).setQuery,
            ),
          Expanded(
            child: LoadingDecorator(
              isLoading: isLoading,
              child: RefreshIndicator(
                onRefresh: () async {
                  if (ref.read(usersSearchProvider).isActive) {
                    await ref.read(usersSearchProvider.notifier).refresh();
                  } else {
                    await _refreshUsers();
                  }
                },
                child: SearchUserDecorator(
                  showSearchField: false,
                  hideUnfiltered: _isSearchOpen,
                  builder: (_, users) {
                    return EmptyStateTextDecorator(
                      l10n.emptyUsersList,
                      isEmpty:
                          users.isEmpty && (!_isSearchOpen || search.isActive),
                      child: ListView.separated(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: users.length,
                        separatorBuilder: (_, _) => const Divider(height: 12.0),
                        itemBuilder: (_, i) {
                          final user = users[i];
                          var theme = Theme.of(context).textTheme;
                          var hasConnections =
                              user.availableTypes != null &&
                              user.availableTypes!.isNotEmpty;

                          var userId = Text(
                            'ID: ${user.idBase58}',
                            style: theme.bodySmall!.copyWith(fontSize: 10),
                          );
                          var content = !hasConnections
                              ? userId
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    userId,
                                    if (hasConnections) ...[
                                      const SizedBox(height: 8),
                                      _AvailableConnections(user: user),
                                    ],
                                  ],
                                );

                          return DisabledStateDecorator(
                            isDisabled: user.isBlocked ?? false,
                            ignorePointer: false,
                            child: QaulListTile.user(
                              user,
                              content: content,
                              isThreeLine: hasConnections,
                              trailingIcon: (user.isVerified ?? false)
                                  ? const Icon(Icons.verified_user, size: 24)
                                  : const SizedBox(),
                              trailingInkInset: (user.isVerified ?? false)
                                  ? qaulIconInkInset(24)
                                  : 0,
                              tapRoutesToDetailsScreen: true,
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvailableConnections extends StatelessWidget {
  const _AvailableConnections({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    const space = SizedBox(width: 4);
    return IconTheme(
      data: Theme.of(context).iconTheme.copyWith(size: 18.0),
      child: Row(
        children: [
          if (_hasInternet) ...[const Icon(CupertinoIcons.globe), space],
          if (_hasLan) ...[const Icon(Icons.wifi), space],
          if (_hasLocal) ...[const Icon(Icons.cable), space],
          if (_hasBluetooth) ...[const Icon(Icons.bluetooth)],
        ],
      ),
    );
  }

  bool get _hasBluetooth =>
      user.availableTypes!.keys.contains(ConnectionType.ble);

  bool get _hasLan => user.availableTypes!.keys.contains(ConnectionType.lan);

  bool get _hasLocal =>
      user.availableTypes!.keys.contains(ConnectionType.local);

  bool get _hasInternet =>
      user.availableTypes!.keys.contains(ConnectionType.internet);
}
