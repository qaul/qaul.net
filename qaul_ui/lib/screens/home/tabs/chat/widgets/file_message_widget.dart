part of 'chat.dart';

class FileMessageWidget extends StatelessWidget {
  const FileMessageWidget({
    super.key,
    required this.message,
    this.isDefaultUser = false,
  });

  final types.FileMessage message;
  final bool isDefaultUser;

  bool _isReceivingFile() {
    var isReceiving = false;
    if (message.metadata?.containsKey('messageState') ?? false) {
      final s = MessageState.fromJson(message.metadata!['messageState']);
      isReceiving = s == MessageState.receiving;
    }
    return isReceiving;
  }

  @override
  Widget build(BuildContext context) {
    final colors = ChatBubbleContentColors.resolve(
      Theme.of(context).brightness,
      isOutgoing: isDefaultUser,
    );
    final textScaler = chatBubbleTextScaler(context);
    final baseNameStyle = ChatBubbleStyle.textStyle.copyWith(
      color: colors.foreground,
    );

    return Padding(
      padding: ChatBubbleContentColors.contentPadding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: ChatBubbleContentColors.tileSize,
            height: ChatBubbleContentColors.tileSize,
            decoration: BoxDecoration(
              color: colors.controlFill,
              borderRadius: ChatBubbleContentColors.tileRadius,
            ),
            child: _isReceivingFile()
                ? const Padding(
                    padding: EdgeInsets.all(8.0),
                    child: QaulLoadingIndicator(),
                  )
                : Icon(
                    Icons.description_outlined,
                    size: 24,
                    color: colors.foreground,
                  ),
          ),
          const SizedBox(width: ChatBubbleContentColors.tileGap),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final nameStyle = DefaultTextStyle.of(
                      context,
                    ).style.merge(baseNameStyle);
                    return Text(
                      shortenFileName(
                        message.name,
                        maxWidth: constraints.maxWidth,
                        style: nameStyle,
                        textScaler: textScaler,
                        textDirection: Directionality.of(context),
                        locale: Localizations.maybeLocaleOf(context),
                      ),
                      style: nameStyle,
                      textScaler: textScaler,
                      maxLines: 1,
                      softWrap: false,
                      semanticsLabel: message.name,
                    );
                  },
                ),
                const SizedBox(height: 2),
                Text(
                  fileSize(message.size),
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
  }
}
