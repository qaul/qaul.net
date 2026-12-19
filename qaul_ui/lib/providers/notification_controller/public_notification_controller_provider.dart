part of '../providers.dart';

final publicNotificationControllerProvider =
    Provider((ref) => PublicNotificationController(ref));

class PublicNotificationController
    extends NotificationController<List<FeedMessage>>
    with DataProcessingStrategy<FeedMessage> {
  // ignore: use_super_parameters
  PublicNotificationController(Ref ref) : super(ref);

  int _lastIndex = -1;

  /// False until this account's feed has been seen once: what it holds then is
  /// history, so it sets the starting index instead of being announced.
  bool _hasBaseline = false;

  /// Loaded by [initialize], kept for the first tab that asks.
  PaginatedPosts? _firstPage;

  final _log = Logger('PublicNotificationController');

  @override
  String get legacyCacheKey =>
      'publicNotificationControllerLastPostIndexDataKey';

  @override
  Future<void> adoptLegacyValue(Object value) =>
      preferences.setInt(cacheKey, value as int);

  @override
  MapEntry<dynamic, void Function(List<FeedMessage>?, List<FeedMessage>)>
      get strategy => MapEntry(feedMessageStoreProvider, execute);

  @override
  Future<void> restoreCache() async {
    _hasBaseline = preferences.containsKey(cacheKey);
    _lastIndex = _hasBaseline ? preferences.getInt(cacheKey)! : -1;
  }

  @override
  Future<void> afterListening() async {
    _firstPage = await _loadFirstPage();
    _log.config('Initialized:\n\t· Last Post Index: $_lastIndex');
  }

  Future<PaginatedPosts?> initializeWithFirstPage() async {
    await initialize();
    final firstPage = _firstPage;
    _firstPage = null;
    return firstPage ?? _loadFirstPage();
  }

  Future<PaginatedPosts?> _loadFirstPage() async {
    final result = await ref
        .read(qaulWorkerProvider)
        .requestPublicMessages(offset: 0, limit: 50);
    if (result != null) {
      if (!_hasBaseline) _adoptBaseline(result.posts.map((p) => p.index));
      await ref.read(feedMessageStoreProvider.notifier).applyPaginatedPosts(result);
    }
    return result;
  }

  void _adoptBaseline(Iterable<int?> indexes) {
    _hasBaseline = true;
    _lastIndex = indexes.fold(_lastIndex, (last, i) => max(last, i ?? 0));
    updatePersistentCachedData();
  }

  @override
  void updatePersistentCachedData() => preferences.setInt(cacheKey, _lastIndex);

  // ***************************************************************************
  // DataProcessingStrategy<FeedMessage> Mixin
  // ***************************************************************************
  @override
  Iterable<FeedMessage> entriesToBeProcessed(List<FeedMessage> values) {
    if (!_hasBaseline) {
      // The first page failed to load, so this is the first sight of the feed.
      if (values.isNotEmpty) _adoptBaseline(values.map((f) => f.index));
      return [];
    }
    var newPosts = values.where((f) => (f.index ?? 1) > _lastIndex).toList();
    if (UserPrefsHelper.instance.notifyOnlyForVerifiedUsers) {
      final verifiedIds = ref
          .read(usersStoreProvider)
          .where((u) => u.isVerified ?? false)
          .map((e) => e.id);
      newPosts = newPosts
          .where((post) =>
              post.senderId != null &&
              verifiedIds.where((id) => id.equals(post.senderId!)).isNotEmpty)
          .toList();
    }
    if (newPosts.isEmpty) return [];
    _log.fine('Public posts updated. New ones are: $newPosts');
    _updateCachedIndex([...newPosts]);
    return newPosts;
  }

  void _updateCachedIndex(List<FeedMessage> newPosts) {
    var maxIndex = newPosts.map((e) => e.index ?? 0).reduce(max);
    if (maxIndex > _lastIndex) {
      _log.finer('updating last public post index to $maxIndex');
      _lastIndex = maxIndex;
      updatePersistentCachedData();
    }
  }

  @override
  LocalNotification? process(FeedMessage value) {
    if (currentVisibleHomeTab == TabType.public) {
      _log.finer('currently in Public tab, filtering notifications');
      return null;
    }
    if (!UserPrefsHelper.instance.publicTabNotificationsEnabled) {
      _log.finer('public notifications disabled, filtering notifications');
      return null;
    }
    if (_lastMessageIsFromLocalUser(value)) {
      _log.finer('message $value is from local user, filtering notification');
      return null;
    }
    return LocalNotification(
      id: value.hashCode,
      title: 'New Public Post:',
      body: value.content!,
      payload: 'qaul://public',
    );
  }

  bool _lastMessageIsFromLocalUser(FeedMessage post) =>
      post.senderId != null && post.senderId!.equals(localUser.id);

  @override
  void close() => updatePersistentCachedData();
}
