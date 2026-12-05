part of 'chat.dart';

class AudioMessageWidget extends StatefulWidget {
  const AudioMessageWidget({
    super.key,
    required this.message,
    required this.messageWidth,
    this.isDefaultUser = false,
  });

  final types.AudioMessage message;

  final int messageWidth;

  final bool isDefaultUser;

  /// Width of an audio bubble's content for a chat column whose content may
  /// be up to [maxWidth] wide.
  static double width(double maxWidth) => maxWidth < 220 ? maxWidth : 220;

  @override
  State<AudioMessageWidget> createState() => _AudioMessageWidgetState();
}

class _AudioMessageWidgetState extends State<AudioMessageWidget> {
  final _audioPlayer = AudioPlayer()..setReleaseMode(ReleaseMode.stop);

  Duration? _position;

  Duration? _duration;

  String? audioPath;

  late StreamSubscription<void> _playerStateChangedSubscription;

  late StreamSubscription<Duration?> _durationChangedSubscription;

  late StreamSubscription<Duration> _positionChangedSubscription;

  ChatBubbleContentColors get _colors => ChatBubbleContentColors.resolve(
        Theme.of(context).brightness,
        isOutgoing: widget.isDefaultUser,
      );

  bool _isReceivingFile() {
    var isReceiving = false;
    if (widget.message.metadata?.containsKey('messageState') ?? false) {
      final s = MessageState.fromJson(widget.message.metadata!['messageState']);
      isReceiving = s == MessageState.receiving;
    }
    return isReceiving;
  }

  void _loadAudioFile() {
    final uri = widget.message.uri;
    // The bubble rebuilds on every delivery status change. Reloading the same
    // file would clear the duration, and the player doesn't report it again.
    if (uri == audioPath) return;
    audioPath = uri;
    _duration = null;
    _audioPlayer.setSource(_source);
  }

  @override
  void initState() {
    super.initState();
    _playerStateChangedSubscription =
        _audioPlayer.onPlayerComplete.listen((state) async {
      await stop();
    });
    _positionChangedSubscription = _audioPlayer.onPositionChanged.listen(
      (position) => setState(() {
        _position = position;
      }),
    );
    _durationChangedSubscription = _audioPlayer.onDurationChanged.listen(
      (duration) => setState(() {
        _duration = duration;
      }),
    );

    if (!_isReceivingFile()) {
      _loadAudioFile();
    }
  }

  @override
  void dispose() {
    _playerStateChangedSubscription.cancel();
    _positionChangedSubscription.cancel();
    _durationChangedSubscription.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AudioMessageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message == widget.message) return;
    if (!_isReceivingFile()) {
      _loadAudioFile();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors;
    final duration = _duration ?? Duration.zero;
    final seconds = duration.inSeconds;

    return Padding(
      padding: ChatBubbleContentColors.contentPadding,
      child: Row(
        children: [
          audioControls(),
          const SizedBox(width: ChatBubbleContentColors.tileGap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                audioSlider(),
                const SizedBox(height: 6),
                Text(
                  '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                  style: ChatBubbleStyle.timeStyle.copyWith(
                    color: colors.secondary,
                  ),
                  textScaler: chatBubbleTextScaler(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget audioControls() {
    final colors = _colors;
    final Widget glyph;
    if (_isReceivingFile()) {
      glyph = const Padding(
        padding: EdgeInsets.all(8.0),
        child: QaulLoadingIndicator(),
      );
    } else {
      glyph = Icon(
        _audioPlayer.state == PlayerState.playing
            ? Icons.pause
            : Icons.play_arrow,
        size: 22,
        color: colors.foreground,
      );
    }
    return ClipOval(
      child: Material(
        color: colors.controlFill,
        child: InkWell(
          onTap: _isReceivingFile()
              ? null
              : () {
                  if (_audioPlayer.state == PlayerState.playing) {
                    pause();
                  } else {
                    play();
                  }
                },
          child: SizedBox.square(
            dimension: ChatBubbleContentColors.tileSize,
            child: Center(child: glyph),
          ),
        ),
      ),
    );
  }

  Widget audioSlider() {
    final colors = _colors;
    bool canSetValue = false;
    final duration = _duration;
    final position = _position;

    if (duration != null && position != null) {
      canSetValue = position.inMilliseconds >= 0;
      canSetValue &= position.inMilliseconds < duration.inMilliseconds;
    }

    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 3,
        activeTrackColor: colors.foreground,
        inactiveTrackColor: colors.inactiveTrack,
        thumbColor: colors.foreground,
        disabledActiveTrackColor: colors.foreground,
        disabledInactiveTrackColor: colors.inactiveTrack,
        disabledThumbColor: colors.foreground,
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 6,
          disabledThumbRadius: 6,
          elevation: 0,
          pressedElevation: 0,
        ),
        overlayShape: SliderComponentShape.noOverlay,
        trackShape: const RoundedRectSliderTrackShape(),
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
      child: SizedBox(
        height: 12,
        child: Slider(
          onChanged: _isReceivingFile()
              ? null
              : (v) {
                  if (duration != null) {
                    final position = v * duration.inMilliseconds;
                    _audioPlayer.seek(Duration(milliseconds: position.round()));
                  }
                },
          value: canSetValue && duration != null && position != null
              ? position.inMilliseconds / duration.inMilliseconds
              : 0.0,
        ),
      ),
    );
  }

  Future<void> play() => _audioPlayer.play(_source);

  Future<void> pause() async {
    await _audioPlayer.pause();
    setState(() {});
  }

  Future<void> stop() async {
    await _audioPlayer.stop();
    setState(() {});
  }

  Source get _source => DeviceFileSource(audioPath!);
}
