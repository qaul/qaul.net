import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:local_notifications/local_notifications.dart';
import 'package:logging/logging.dart';
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers.dart';

final _log = Logger('NotificationController');

class NotificationController<T> {
  NotificationController(this.ref) {
    ref.onDispose(() => _disposed = true);
  }

  @protected
  final Ref ref;

  @protected
  SharedPreferences get preferences => _preferences;
  late SharedPreferences _preferences;

  @protected
  User get localUser => _user;
  late User _user;

  bool _disposed = false;

  Future<void>? _initialization;

  /// Null while the app is backgrounded (or, on desktop, unfocused): a tab left
  /// open there is not being looked at, so its content still gets announced.
  @protected
  TabType? get currentVisibleHomeTab {
    final lifecycle = SchedulerBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return null;
    }
    return ref.read(homeScreenControllerProvider);
  }

  @protected
  @visibleForOverriding
  MapEntry<dynamic, void Function(T?, T)> get strategy =>
      throw UnimplementedError('Must be implemented by child class');

  /// The account-agnostic key this controller's cache used to live under, and
  /// the prefix its per-account keys are derived from.
  @protected
  @visibleForOverriding
  String get legacyCacheKey =>
      throw UnimplementedError('Must be implemented by child class');

  /// Unread state is per-account: sharing one key let the next account to sign
  /// in inherit the previous one's cache, and then treat all of its own
  /// content as new.
  @protected
  String get cacheKey => '$legacyCacheKey.${localUser.idBase58}';

  /// Every caller shares one run, so both the session poller and a tab can ask
  /// for it; a failed run is retried by the next call. Subclasses add their
  /// steps through [restoreCache] and [afterListening].
  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    try {
      _preferences = await SharedPreferences.getInstance();
      _user = ref.read(defaultUserProvider)!;
      await _migrateLegacyCache();
      await restoreCache();
      // Only listen once the cache is in place: an update compared against an
      // empty cache would announce everything as new.
      ref.listen(strategy.key, strategy.value);
    } catch (_) {
      _initialization = null;
      rethrow;
    }
    // Already announcing, so this failing is not a failed initialization: the
    // next poll delivers what it missed.
    try {
      await afterListening();
    } catch (e, st) {
      _log.warning('first load after initializing failed', e, st);
    }
  }

  @protected
  @visibleForOverriding
  Future<void> restoreCache() async {}

  @protected
  @visibleForOverriding
  Future<void> afterListening() async {}

  /// Hands the pre-namespacing entry to the first account that reads it (the
  /// one signed in when the app was updated) and drops the shared key, so no
  /// later session can pick it up.
  Future<void> _migrateLegacyCache() async {
    final legacy = preferences.get(legacyCacheKey);
    if (legacy == null) return;
    if (!preferences.containsKey(cacheKey)) await adoptLegacyValue(legacy);
    await preferences.remove(legacyCacheKey);
  }

  /// Writes [value], read from [legacyCacheKey], under [cacheKey].
  @protected
  @visibleForOverriding
  Future<void> adoptLegacyValue(Object value) =>
      throw UnimplementedError('Must be implemented by child class');

  @protected
  @visibleForOverriding
  void updatePersistentCachedData() =>
      throw UnimplementedError('Must be implemented by child class');

  void removeNotifications() =>
      LocalNotifications.instance.removeNotifications();
}

mixin DataProcessingStrategy<T> on NotificationController<List<T>> {
  ValueNotifier<int?> newNotificationCount = ValueNotifier(null);

  @override
  void removeNotifications() {
    newNotificationCount.value = null;
    super.removeNotifications();
  }

  Future<void> _displayQueue = Future.value();

  /// Synchronous on purpose: the store changes several times per poll, so
  /// deciding what is new across an `await` would let two passes announce the
  /// same entry.
  void execute(List<T>? previous, List<T> current) {
    final entries = Queue<T>()..addAll(entriesToBeProcessed(current));
    if (entries.isEmpty) return;

    final messages = <LocalNotification>[];
    while (entries.isNotEmpty) {
      final entry = entries.removeFirst();
      final countIncrement = notificationCountIncrement(entry);
      final message = process(entry);
      if (message == null) continue;
      newNotificationCount.value =
          (newNotificationCount.value ?? 0) + countIncrement;
      messages.add(message);
    }
    close();

    for (final message in messages) {
      _displayQueue = _displayQueue.then((_) => _display(message));
    }
  }

  Future<void> _display(LocalNotification message) async {
    if (_disposed) return;
    try {
      await LocalNotifications.instance.displayNotification(message);
    } catch (e, st) {
      _log.warning('could not display notification', e, st);
    }
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @visibleForOverriding
  Iterable<T> entriesToBeProcessed(List<T> values);

  @visibleForOverriding
  LocalNotification? process(T value);

  @visibleForOverriding
  int notificationCountIncrement(T value) => 1;

  @visibleForOverriding
  void close();
}
