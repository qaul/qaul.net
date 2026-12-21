part of 'providers.dart';

/// Refreshes the signed-in account's chats and public feed, which is what
/// raises their notifications and unread badges: libqaul only answers requests.
///
/// Lives outside the widget tree so it keeps running while the app is in the
/// background, where Android's foreground service keeps the isolate alive.
final sessionPollerProvider = Provider<SessionPoller>((ref) {
  final poller = SessionPoller(ref);
  ref.onDispose(poller.stop);
  return poller;
});

class SessionPoller {
  SessionPoller(this._ref);

  static const foregroundInterval = Duration(milliseconds: 2500);

  /// Nothing on screen needs to look live, so trade latency for battery.
  static const backgroundInterval = Duration(seconds: 5);

  final Ref _ref;
  final _log = Logger('SessionPoller');

  Timer? _timer;
  bool _running = false;
  bool _polling = false;
  bool _foreground = true;

  /// Also called on every move between foreground and background.
  void start({required bool foreground}) {
    final cameToForeground = foreground && !_foreground;
    _foreground = foreground;
    if (_running && !cameToForeground) return;

    if (cameToForeground) _dismissNotificationsForVisibleTab();
    _running = true;
    // Poll right away: on resume the backlog should not wait out an interval.
    _schedule(Duration.zero);
  }

  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Each poll schedules the next one once it finishes, so a slow libqaul
  /// delays polls instead of stacking them.
  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, _tick);
  }

  Future<void> _tick() async {
    if (!_running || _polling) return;
    _polling = true;
    try {
      await _poll();
    } catch (e, st) {
      if (_running) _log.warning('poll failed', e, st);
    } finally {
      _polling = false;
      if (_running) {
        _schedule(_foreground ? foregroundInterval : backgroundInterval);
      }
    }
  }

  Future<void> _poll() async {
    // First, so results are compared against what was already announced.
    await _guarded(_ref.read(chatNotificationControllerProvider).initialize);
    if (!_running) return;
    await _guarded(_ref.read(publicNotificationControllerProvider).initialize);
    if (!_running) return;

    await Future.wait([_guarded(_pollChats), _guarded(_pollPublic)]);
  }

  /// One failing step must not cost the others their turn.
  Future<void> _guarded(Future<void> Function() step) async {
    try {
      await step();
    } catch (e, st) {
      if (_running) _log.warning('poll step failed', e, st);
    }
  }

  Future<void> _pollChats() async {
    // The chat tab shows search results instead of the room list while a
    // search is on screen; leave it undisturbed.
    final searchOnScreen =
        _foreground &&
        _ref.read(homeScreenControllerProvider) == TabType.chat &&
        _ref.read(chatRoomsSearchProvider).isActive;
    if (searchOnScreen) return;
    await _ref.read(chatRoomsStoreProvider.notifier).pollChatRoomsAndInvites();
  }

  Future<void> _pollPublic() =>
      _ref.read(feedMessageStoreProvider.notifier).refreshPublic();

  /// Coming back to a tab is the same as selecting it.
  void _dismissNotificationsForVisibleTab() {
    final DataProcessingStrategy? visible = switch (_ref.read(
      homeScreenControllerProvider,
    )) {
      TabType.chat => _ref.read(chatNotificationControllerProvider),
      TabType.public => _ref.read(publicNotificationControllerProvider),
      _ => null,
    };
    // Dismissing clears every notification of the app, so only do it when
    // this tab has some of its own.
    if (visible?.newNotificationCount.value == null) return;
    visible!.removeNotifications();
  }
}
