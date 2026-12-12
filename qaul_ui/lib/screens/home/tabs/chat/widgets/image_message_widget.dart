part of 'chat.dart';

class ImageMessageWidget extends StatefulWidget {
  const ImageMessageWidget({
    super.key,
    required this.message,
    required this.messageWidth,
    this.isDefaultUser = false,
  });

  final types.ImageMessage message;

  final int messageWidth;

  final bool isDefaultUser;

  /// Notifies when an image's size has been measured, which can change what
  /// [rendersFullBleed] returns for its message.
  static Listenable get measuredSizeChanges => _measuredSizes;
  static final _measuredSizes = _MeasuredImageSizes();

  /// Whether [message] renders as an edge-to-edge photo, as opposed to the
  /// receiving spinner, the unknown-size placeholder or the file-style tile
  /// used for extreme aspect ratios. Only edge-to-edge photos can carry their
  /// timestamp in a pill over the image.
  ///
  /// Messages usually arrive without a width and height, so until the image
  /// has been decoded this is false; listen to [measuredSizeChanges] to learn
  /// when it may have changed.
  static bool rendersFullBleed(types.ImageMessage message) {
    if (_isReceiving(message.metadata)) return false;
    final aspectRatio = _knownSize(message).aspectRatio;
    return aspectRatio >= 0.1 && aspectRatio <= 10;
  }

  static Size _knownSize(types.ImageMessage message) {
    final size = Size(message.width ?? 0, message.height ?? 0);
    if (!size.isEmpty) return size;
    return _measuredSizes[message.uri] ?? Size.zero;
  }

  static bool _isReceiving(Map<String, dynamic>? metadata) {
    if (!(metadata?.containsKey('messageState') ?? false)) return false;
    final state = MessageState.fromJson(metadata!['messageState']);
    return state == MessageState.receiving;
  }

  @override
  State<ImageMessageWidget> createState() => _ImageMessageWidgetState();
}

class _ImageMessageWidgetState extends State<ImageMessageWidget> {
  ImageProvider? _image;
  ImageStream? _stream;

  Size get _size => ImageMessageWidget._knownSize(widget.message);

  bool _isReceivingImage() =>
      ImageMessageWidget._isReceiving(widget.message.metadata);

  @override
  void initState() {
    super.initState();

    if (_isReceivingImage()) return;
    _image = Conditional().getProvider(widget.message.uri);
  }

  @override
  void didUpdateWidget(old) {
    super.didUpdateWidget(old);
    if (_image == null && !_isReceivingImage()) {
      _image = Conditional().getProvider(widget.message.uri);
      _getImage();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_size.isEmpty && _image != null) {
      _getImage();
    }
  }

  void _getImage() {
    final oldImageStream = _stream;
    _stream = _image?.resolve(createLocalImageConfiguration(context));
    if (_stream?.key == oldImageStream?.key) {
      return;
    }
    final listener = ImageStreamListener(_updateImage);
    oldImageStream?.removeListener(listener);
    _stream?.addListener(listener);
  }

  void _updateImage(ImageInfo info, bool _) {
    setState(() {
      ImageMessageWidget._measuredSizes.record(
        widget.message.uri,
        Size(info.image.width.toDouble(), info.image.height.toDouble()),
      );
    });
  }

  @override
  void dispose() {
    _stream?.removeListener(ImageStreamListener(_updateImage));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ChatBubbleContentColors.resolve(
      Theme.of(context).brightness,
      isOutgoing: widget.isDefaultUser,
    );
    final textScaler = chatBubbleTextScaler(context);

    Widget image;
    if (_isReceivingImage()) {
      image = Container(
        height: 80,
        width: 80,
        padding: const EdgeInsets.all(20),
        child: const QaulLoadingIndicator(),
      );
    } else if (_size.aspectRatio == 0) {
      image = SizedBox(height: _size.height, width: _size.width);
    } else if (!ImageMessageWidget.rendersFullBleed(widget.message)) {
      image = Padding(
        padding: ChatBubbleContentColors.contentPadding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: ChatBubbleContentColors.tileRadius,
              child: SizedBox.square(
                dimension: ChatBubbleContentColors.tileSize,
                child: Image(fit: BoxFit.cover, image: _image!),
              ),
            ),
            const SizedBox(width: ChatBubbleContentColors.tileGap),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.message.name,
                    style: ChatBubbleStyle.textStyle.copyWith(
                      color: colors.foreground,
                    ),
                    textScaler: textScaler,
                    textWidthBasis: TextWidthBasis.longestLine,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    fileSize(widget.message.size.truncate()),
                    style: ChatBubbleStyle.timeStyle.copyWith(
                      color: colors.secondary,
                    ),
                    textScaler: textScaler,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      image = Container(
        constraints: BoxConstraints(
          maxHeight: widget.messageWidth.toDouble(),
          minWidth: 170,
        ),
        child: AspectRatio(
          aspectRatio: _size.aspectRatio > 0 ? _size.aspectRatio : 1,
          child: Image(
            fit: BoxFit.contain,
            image: _image!,
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [image]);
  }
}

/// Image sizes measured after decoding, by image URI, for messages that
/// arrived without a width and height.
class _MeasuredImageSizes extends ChangeNotifier {
  final _sizes = <String, Size>{};

  Size? operator [](String uri) => _sizes[uri];

  void record(String uri, Size size) {
    if (_sizes[uri] == size) return;
    _sizes[uri] = size;
    // An image already in the cache decodes while its bubble is being built;
    // listeners can only rebuild once that build is over.
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => notifyListeners());
    } else {
      notifyListeners();
    }
  }
}
