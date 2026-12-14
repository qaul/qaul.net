part of 'tab.dart';

class _Public extends BaseTab {
  const _Public({super.key, required this.disablePageViewScroll});

  final ValueNotifier<bool> disablePageViewScroll;

  @override
  _PublicState createState() => _PublicState();
}

class _PublicState extends _BaseTabState<_Public> {
  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Navigator(
      initialRoute: 'public/main',
      onGenerateRoute: (RouteSettings settings) {
        WidgetBuilder builder;
        switch (settings.name) {
          case 'public/main':
            builder = (BuildContext context) =>
                _PublicTabView(widget.disablePageViewScroll);
            break;
          default:
            throw Exception('Invalid route: ${settings.name}');
        }
        return MaterialPageRoute<void>(builder: builder, settings: settings);
      },
    );
  }
}

class _PublicTabView extends ConsumerStatefulWidget {
  const _PublicTabView(this.disablePageViewScroll);

  final ValueNotifier<bool> disablePageViewScroll;

  @override
  ConsumerState<_PublicTabView> createState() => _PublicTabViewState();
}

class _PublicTabViewState extends ConsumerState<_PublicTabView> {
  static const _pageSize = 50;
  late final ScrollController _scrollController;
  bool _isLoadingInitialPage = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentOffset = 0;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializePublicFeed();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent * 0.8) {
      _loadMore();
    }
  }

  void _updatePaginationFromResult(PaginatedPosts? result) {
    final paginationState = result?.pagination;
    if (paginationState != null) {
      setState(() => _hasMore = paginationState.hasMore);
      _currentOffset = paginationState.offset + paginationState.limit;
      return;
    }
    _currentOffset += _pageSize;
  }

  Future<void> _loadMore() async {
    if (_isLoadingInitialPage || _isLoadingMore || !_hasMore) return;

    setState(() => _isLoadingMore = true);
    try {
      final result = await ref
          .read(feedMessageStoreProvider.notifier)
          .loadMore(_currentOffset, limit: _pageSize);
      if (!mounted) return;
      _updatePaginationFromResult(result);
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _initializePublicFeed() async {
    if (!mounted) return;

    setState(() => _isLoadingInitialPage = true);
    try {
      final result = await ref
          .read(publicNotificationControllerProvider)
          .initializeWithFirstPage();
      if (!mounted) return;
      _updatePaginationFromResult(result);
    } finally {
      if (mounted) setState(() => _isLoadingInitialPage = false);
    }
  }

  Future<void> _refreshPublic() async {
    if (_isLoadingInitialPage) return;

    await ref.read(feedMessageStoreProvider.notifier).refreshPublic();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(homeScreenControllerProvider, (previous, next) {
      if (previous != TabType.public || next == TabType.public) return;
      FocusManager.instance.primaryFocus?.unfocus();
      widget.disablePageViewScroll.value = false;
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
    });

    ref.listen(feedMessageStoreProvider, (_, _) {
      final pagination = ref.read(feedMessageStoreProvider.notifier).pagination;
      if (pagination != null && !pagination.hasMore) {
        setState(() => _hasMore = false);
      }
    });

    final messages = ref.watch(feedMessageStoreProvider);
    final isInitialContentLoading = _isLoadingInitialPage && messages.isEmpty;

    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: qaulPageAppBar(
        context,
        title: l10n.publicNavButtonTooltip,
        leadingVisual: SvgPicture.asset('assets/logo/logo_small.svg'),
        leadingVisualSize: kQaulPageHeaderLogoSize,
        leadingVisualGap: kQaulPageHeaderLogoTitleGap,
        showBackButton: false,
      ),
      resizeToAvoidBottomInset: true,
      floatingActionButtonLocation: qaulFabLocation,
      floatingActionButton: QaulFAB(
        onPressed: () async {
          widget.disablePageViewScroll.value = true;
          await showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            barrierColor: Colors.transparent,
            builder: (context) {
              return Padding(
                padding: MediaQuery.of(context).viewInsets,
                child: _CreatePublicMessage(),
              );
            },
          );
          widget.disablePageViewScroll.value = false;
        },
        svgAsset: 'assets/icons/public-filled.svg',
        package: 'qaul_components',
        heroTag: 'publicTabFAB',
        tooltip: l10n.createPublicPostTooltip,
      ),
      body: CronTaskDecorator(
        schedule: const Duration(milliseconds: 2500),
        callback: () async => await _refreshPublic(),
        child: RefreshIndicator(
          onRefresh: () async => await _refreshPublic(),
          child: LoadingDecorator(
            isLoading: isInitialContentLoading || _isLoadingMore,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            child: EmptyStateTextDecorator(
              l10n.emptyPublicList,
              isEmpty: !isInitialContentLoading && messages.isEmpty,
              child: ListView.separated(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: messages.length,
                separatorBuilder: (_, _) => const Divider(height: 12.0),
                itemBuilder: (_, i) {
                  final msg = messages[i];
                  var theme = Theme.of(context).textTheme;
                  return QaulListTile.user(
                    msg.author,
                    useUserColorOnName: true,
                    isContentSelectable: true,
                    content: Text(
                      msg.content ?? '',
                      style: QaulTypography.feedBody.copyWith(
                        color: theme.bodyLarge!.color,
                      ),
                    ),
                    trailingMetadata: Text(
                      msg.sentTimestamp,
                      style: QaulTypography.listMeta.copyWith(
                        color: theme.bodySmall!.color,
                      ),
                    ),
                    nameTapRoutesToDetailsScreen: true,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SendMessageIntent extends Intent {
  const SendMessageIntent();
}

class ExitScreenIntent extends Intent {
  const ExitScreenIntent();
}

class _CreatePublicMessage extends HookConsumerWidget {
  _CreatePublicMessage();

  final _formKey = GlobalKey<FormFieldState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = useTextEditingController();
    final loading = useState(false);

    final sendMessage = useCallback(() async {
      if (!(_formKey.currentState?.validate() ?? false)) return;
      loading.value = true;
      await ref
          .read(feedMessageStoreProvider.notifier)
          .sendMessage(controller.text.trim());
      loading.value = false;
      if (!context.mounted) return;
      Navigator.pop(context); // ignore: use_build_context_synchronously
    }, [UniqueKey()]);

    final l10n = AppLocalizations.of(context)!;
    return Container(
      height: 200,
      // The send glyph's ink, not its em box, ends on the margin.
      padding: EdgeInsetsDirectional.fromSTEB(
        kQaulPageMargin,
        kQaulPageMargin,
        qaulEdgePadding(qaulIconInkInset(24, fraction: QaulGlyphInk.sendEnd)),
        kQaulPageMargin,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Colors.grey)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextFormField(
              key: _formKey,
              maxLines: 15,
              autofocus: true,
              controller: controller,
              keyboardType: TextInputType.multiline,
              style: Theme.of(context).textTheme.titleMedium,
              decoration: InputDecoration(hintText: l10n.publicNoteHintText),
              validator: (s) {
                if (s == null || s.isEmpty) {
                  return l10n.fieldRequiredErrorMessage;
                }
                return null;
              },
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, bottom: 12),
            child: GestureDetector(
              onTap: sendMessage,
              child: const Icon(Icons.send, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}
