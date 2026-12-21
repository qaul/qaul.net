import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:audioplayers/audioplayers.dart';
import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show kPrimaryButton, kSecondaryMouseButton, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_types/flutter_chat_types.dart' as types;
import 'package:flutter_chat_ui/flutter_chat_ui.dart'
    show
        Chat,
        DefaultChatTheme,
        EmojiEnlargementBehavior,
        ImageGallery,
        ImageGalleryOptions,
        InputOptions,
        SendButtonVisibilityMode,
        SystemMessage,
        TextMessage;
// ImageGallery exposes PreviewImage in its API but does not export the type.
// ignore: implementation_imports
import 'package:flutter_chat_ui/src/models/preview_image.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart' show StateProvider;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:mime/mime.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' hide context, Context;
import 'package:path_provider/path_provider.dart';
import 'package:photo_view/photo_view.dart' show PhotoViewComputedScale;
import 'package:qaul_components/qaul_components.dart' hide QaulAvatar;
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:utils/utils.dart';

import '../../../../../../decorators/cron_task_decorator.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../stores/stores.dart';
import '../../../../../providers/providers.dart';
import '../../../../../utils.dart';
import '../../../../../widgets/widgets.dart';
import '../../../user_details_screen.dart';
import '../../tab.dart';
import 'conditional/conditional.dart';
import 'message_share_service.dart';

part 'audio_message_widget.dart';

part 'audio_recording.dart';

part 'custom_input.dart';

part 'file_message_widget.dart';

part 'group_settings.dart';

part 'forward_recipient_selector.dart';

part 'image_message_widget.dart';

part 'message_info.dart';

part 'chat_timeline_projection.dart';

typedef OnSendPressed = void Function(String rawText);

/// flutter_chat_ui expands this ratio by 6% for chats without avatars. Keep
/// its outer constraint as wide as the message column so the component owns
/// the shared 76% bubble cap for text, media, and replies.
const _kChatMessageWidthRatio = 0.94;

int _chatContentWidth(int messageColumnWidth) =>
    (messageColumnWidth * ChatBubbleStyle.maxWidthFraction).floor();

/// Image and audio widgets size their height and controls from their
/// messageWidth; keep that at the pre-column-rule maximum so wide desktop panes
/// widen bubbles without making photos taller than the chat.
const kChatMediaMaxExtent = 440;

@visibleForTesting
int chatMediaExtent(int contentWidth) =>
    contentWidth < kChatMediaMaxExtent ? contentWidth : kChatMediaMaxExtent;

class ForwardAttachment {
  const ForwardAttachment({
    required this.path,
    required this.name,
    this.description,
  });

  final String path;
  final String name;
  final String? description;
}

class _PendingFilePreview {
  const _PendingFilePreview({
    required this.file,
    required this.displayName,
    required this.sizeLabel,
  });

  final File file;
  final String displayName;
  final String sizeLabel;
}

class _ForwardDraft {
  const _ForwardDraft({required this.roomIdBase58, required this.text});

  final String roomIdBase58;
  final String text;
}

final _pendingForwardDraftProvider = StateProvider<_ForwardDraft?>((_) => null);

class _ForwardRecipientSelection {
  const _ForwardRecipientSelection({required this.room, this.attachment});

  final ChatRoom room;
  final ForwardAttachment? attachment;
}

final _log = Logger('ChatScreen');

ChatRenderMode resolveChatRenderMode(ChatRoom room) =>
    room.isGroupChatRoom ? ChatRenderMode.group : ChatRenderMode.direct;

const _kChatRouteName = '/chat';

const _kForwardRecipientRouteName = '/chat/forward';

void _markChatRoomOpened(WidgetRef ref, ChatRoom room) {
  final openedRoom = room.unreadCount > 0
      ? room.copyWith(unreadCount: 0)
      : room;
  final chatRoomsState = ref.read(chatRoomsProvider.notifier);
  if (chatRoomsState.contains(room)) {
    chatRoomsState.replacePreservingOrder(openedRoom);
  }
  ref.read(currentOpenChatRoom.notifier).state = openedRoom;
}

Future<void> openChat(
  ChatRoom room, {
  required WidgetRef ref,
  required BuildContext context,
  required User user,
  User? otherUser,
  String? initialMessageText,
}) async {
  _markChatRoomOpened(ref, room);

  final isMobile =
      Platform.isIOS ||
      Platform.isAndroid ||
      MediaQuery.of(context).size.width < Responsiveness.kTabletBreakpoint;
  if (!isMobile) {
    ref.read(homeScreenControllerProvider.notifier).goToTab(TabType.chat);
    return;
  }

  final route = MaterialPageRoute(
    builder: (context) => ChatScreen(
      room,
      user,
      otherUser: otherUser,
      initialMessageText: initialMessageText,
    ),
    settings: const RouteSettings(name: _kChatRouteName),
  );
  // Public owns a nested Navigator. In the compact layout the conversation
  // must be above HomeScreen itself, otherwise the bottom navigation bar
  // remains visible below the chat footer.
  await Navigator.of(context, rootNavigator: true).push(route);
}

class ChatScreen extends StatefulHookConsumerWidget {
  const ChatScreen(
    this.room,
    this.user, {
    super.key,
    this.otherUser,
    this.initialMessageText,
    this.initialForwardAttachment,
    this.messageShareService,
  });

  final ChatRoom room;

  /// The default user
  final User user;

  /// Someone the default user is having a conversation with. Leave null if group chat
  final User? otherUser;

  final String? initialMessageText;

  /// Attachment waiting for the user confirmation after forwarding.
  final ForwardAttachment? initialForwardAttachment;

  /// Overrides system sharing in tests.
  final MessageShareService? messageShareService;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();

  @visibleForTesting
  static String translateGroupEventMessage(
    GroupEventContent message,
    User author, {
    required AppLocalizations l10n,
    ChatRoom? room,
  }) {
    if (message.type == GroupEventContentType.none) {
      return '';
    }

    if (message.type == GroupEventContentType.created) {
      return l10n.groupStateEventCreated;
    } else if (message.type == GroupEventContentType.closed) {
      return l10n.groupStateEventClosed;
    } else {
      String event = '';
      switch (message.type) {
        case GroupEventContentType.invited:
          event = l10n.groupEventInvited(author.name);
          break;
        case GroupEventContentType.inviteAccepted:
          event = l10n.groupEventInviteAccepted(author.name);
          break;
        case GroupEventContentType.joined:
          // Only show "joined" message for users who actually accepted invitations
          // Don't show for users who only had pending invites
          if (room != null) {
            final roomUser = room.members.firstWhereOrNull(
              (member) => member.id.equals(author.id),
            );
            if (roomUser?.invitationState == InvitationState.sent) {
              // User only had a pending invite, don't show "joined" message
              event = '';
            } else {
              event = l10n.groupEventJoined(author.name);
            }
          } else {
            event = l10n.groupEventJoined(author.name);
          }
          break;
        case GroupEventContentType.left:
          // Only show "left" message for users who were actually in the group
          // Don't show for users who only had pending invites
          if (room != null) {
            final roomUser = room.members.firstWhereOrNull(
              (member) => member.id.equals(author.id),
            );
            if (roomUser?.invitationState == InvitationState.sent) {
              // User only had a pending invite, don't show "left" message
              event = '';
            } else {
              event = l10n.groupEventLeft(author.name);
            }
          } else {
            event = l10n.groupEventLeft(author.name);
          }
          break;
        case GroupEventContentType.removed:
          event = l10n.groupEventRemoved(author.name);
          break;
        case GroupEventContentType.none:
        case GroupEventContentType.created:
        case GroupEventContentType.closed:
          break;
      }

      return event;
    }
  }
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with SingleTickerProviderStateMixin {
  ChatRoom get room => widget.room;

  User get user => widget.user;

  User? get otherUser => widget.otherUser;

  User? _directChatPeer(ChatRoom forRoom) {
    if (resolveChatRenderMode(forRoom) == ChatRenderMode.group) return null;
    final users = ref.watch(usersStoreProvider);
    final peer =
        otherUser ??
        forRoom.members.firstWhereOrNull(
          (member) => member.idBase58 != user.idBase58,
        );
    if (peer == null) return null;
    return users.firstWhereOrNull(
          (candidate) => candidate.idBase58 == peer.idBase58,
        ) ??
        peer;
  }

  final Map<String, String> _overflowMenuOptions = {};
  Map<String, MessagePresentation> _messagePresentations = {};
  Map<String, Message> _domainMessagesById = {};
  ChatRenderMode _chatRenderMode = ChatRenderMode.direct;
  String? _initialComposerText;
  _PendingFilePreview? _pendingFilePreview;
  String? _activeRoomIdBase58;
  String? _forwardDraftRoomIdBase58;
  final _selectedContextMenuMessageIdNotifier = ValueNotifier<String?>(null);
  String? _activeMessageSelectionGestureId;
  OverlayEntry? _copyFeedbackEntry;
  Timer? _copyFeedbackTimer;
  late final AnimationController _copyFeedbackFadeController;
  int _copyRequestVersion = 0;

  bool get _isDesktopPlatform =>
      Platform.isLinux || Platform.isMacOS || Platform.isWindows;

  bool get _canShareFromContextMenu => !_isDesktopPlatform;

  void _openDesktopImageGallery(
    types.ImageMessage selected,
    List<types.Message> messages,
  ) {
    // Messages are newest-first; the gallery pages oldest to newest, as
    // flutter_chat_ui's built-in gallery does on mobile.
    final images = messages.reversed
        .whereType<types.ImageMessage>()
        .where((message) => !_isReceivingAttachment(message))
        .toList();
    final index = images.indexWhere((message) => message.id == selected.id);
    if (index < 0) return;
    final controller = PageController(initialPage: index);
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: false,
      builder: (dialogContext) => Material(
        color: Colors.black,
        child: ImageGallery(
          images: [
            for (final image in images)
              PreviewImage(id: image.id, uri: image.uri),
          ],
          pageController: controller,
          // flutter_chat_ui's defaults for its built-in gallery.
          options: ImageGalleryOptions(
            minScale: PhotoViewComputedScale.contained,
            maxScale: PhotoViewComputedScale.covered,
          ),
          onClosePressed: () => Navigator.of(dialogContext).pop(),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  void _handleMessageLongPress(
    BuildContext messageContext,
    types.Message message,
  ) {
    // flutter_chat_ui owns an outer GestureDetector with a fixed 500 ms long
    // press. The bubble's listener below controls the live interaction; keep
    // this callback for programmatic callers and ignore it during that hold.
    if (_activeMessageSelectionGestureId == message.id) return;
    unawaited(_openMessageContextMenu(messageContext, message));
  }

  Future<void> _openMessageContextMenu(
    BuildContext messageContext,
    types.Message message, {
    Rect? scaledMessageRect,
  }) async {
    final text = message is types.TextMessage ? message.text : null;
    final attachment = switch (message) {
      types.FileMessage() => (name: message.name, uri: message.uri),
      types.ImageMessage() => (name: message.name, uri: message.uri),
      types.AudioMessage() => (name: message.name, uri: message.uri),
      types.VideoMessage() => (name: message.name, uri: message.uri),
      _ => null,
    };
    if (text == null && attachment == null) return;
    final messageInfo = _domainMessagesById[message.id];
    final rawMessageRect =
        scaledMessageRect ?? _messageRectInOverlay(messageContext);
    final overlayBox =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()
            as RenderBox?;
    final viewport = overlayBox == null ? null : Offset.zero & overlayBox.size;
    final messageRect = rawMessageRect == null || viewport == null
        ? rawMessageRect
        : rawMessageRect.intersect(viewport);
    // Open on the side of the chat the bubble sits on, which holds for sent
    // and received messages in any text direction and in split view.
    final referenceRect = _rectInOverlay(context.findRenderObject());
    final alignRight =
        messageRect == null ||
        referenceRect == null ||
        messageRect.center.dx >= referenceRect.center.dx;
    _setSelectedContextMenuMessageId(message.id);

    await showDialog<void>(
      context: context,
      useSafeArea: false,
      barrierColor: Colors.transparent,
      builder: (dialogContext) {
        final menu = GestureDetector(
          onTap: () {},
          child: ChatMessageContextMenu(
            elements: text == null
                ? _buildAttachmentContextMenuElements(
                    onCopy: () => _copyAttachment(
                      dialogContext,
                      messageContext,
                      attachment!,
                    ),
                    onSave: _isReceivingAttachment(message)
                        ? null
                        : () => _saveAttachment(dialogContext, attachment!),
                    onForward: _isReceivingAttachment(message)
                        ? null
                        : () {
                            Navigator.pop(dialogContext);
                            _setSelectedContextMenuMessageId(null);
                            _openForwardRecipientSelector(
                              attachment: ForwardAttachment(
                                path: attachment!.uri,
                                name: attachment.name,
                                description:
                                    message.metadata?['description'] as String?,
                              ),
                            );
                          },
                    onShare: _isReceivingAttachment(message)
                        ? null
                        : () => _shareAttachment(
                            dialogContext,
                            messageContext,
                            attachment!,
                          ),
                    onInfo: messageInfo == null
                        ? null
                        : () => _openMessageInfo(
                            dialogContext,
                            messageInfo,
                            message.author.firstName ??
                                AppLocalizations.of(context)!.unknown,
                          ),
                  )
                : _buildForwardContextMenuElements(
                    onForward: () {
                      Navigator.pop(dialogContext);
                      _setSelectedContextMenuMessageId(null);
                      _openForwardRecipientSelector(text: text);
                    },
                    onCopy: () =>
                        _copyMessage(dialogContext, messageContext, text),
                    onShare: () =>
                        _shareMessage(dialogContext, messageContext, text),
                    onInfo: messageInfo == null
                        ? null
                        : () => _openMessageInfo(
                            dialogContext,
                            messageInfo,
                            message.author.firstName ??
                                AppLocalizations.of(context)!.unknown,
                          ),
                  ),
          ),
        );

        return GestureDetector(
          onTap: () {
            Navigator.pop(dialogContext);
          },
          child: Material(
            color: Colors.transparent,
            child: messageRect == null
                ? Center(child: menu)
                : CustomSingleChildLayout(
                    delegate: _MessageContextMenuLayoutDelegate(
                      messageRect: messageRect,
                      alignRight: alignRight,
                      viewportPadding:
                          MediaQuery.paddingOf(dialogContext) +
                          const EdgeInsets.all(kQaulPageMargin),
                    ),
                    child: menu,
                  ),
          ),
        );
      },
    );
    if (!mounted) return;
    _setSelectedContextMenuMessageId(null);
  }

  void _setSelectedContextMenuMessageId(String? messageId) {
    _selectedContextMenuMessageIdNotifier.value = messageId;
  }

  List<ChatMessageContextMenuElement> _buildForwardContextMenuElements({
    required VoidCallback onForward,
    required VoidCallback onCopy,
    required VoidCallback onShare,
    VoidCallback? onInfo,
  }) {
    return [
      if (onInfo != null)
        ChatMessageContextMenuAction(
          id: 'info',
          label: 'Info',
          iconAsset: ChatMessageContextMenuIcons.info,
          onPressed: onInfo,
        ),
      ChatMessageContextMenuAction.forward(onPressed: onForward),
      if (_canShareFromContextMenu)
        ChatMessageContextMenuAction(
          id: 'share',
          label: AppLocalizations.of(context)!.share,
          iconAsset: ChatMessageContextMenuIcons.share,
          onPressed: onShare,
        ),
      ChatMessageContextMenuAction(
        id: 'copy',
        label: AppLocalizations.of(context)!.copy,
        iconAsset: ChatMessageContextMenuIcons.copy,
        onPressed: onCopy,
      ),
    ];
  }

  List<ChatMessageContextMenuElement> _buildAttachmentContextMenuElements({
    required VoidCallback onCopy,
    VoidCallback? onSave,
    VoidCallback? onForward,
    VoidCallback? onShare,
    VoidCallback? onInfo,
  }) {
    return [
      if (onForward != null)
        ChatMessageContextMenuAction.forward(onPressed: onForward),
      if (onSave != null)
        ChatMessageContextMenuAction(
          id: 'save',
          label: AppLocalizations.of(context)!.save,
          iconAsset: ChatMessageContextMenuIcons.download,
          onPressed: onSave,
        ),
      if (onInfo != null)
        ChatMessageContextMenuAction(
          id: 'info',
          label: 'Info',
          iconAsset: ChatMessageContextMenuIcons.info,
          onPressed: onInfo,
        ),
      if (_canShareFromContextMenu && onShare != null)
        ChatMessageContextMenuAction(
          id: 'share',
          label: AppLocalizations.of(context)!.share,
          iconAsset: ChatMessageContextMenuIcons.share,
          onPressed: onShare,
        ),
      ChatMessageContextMenuAction(
        id: 'copy',
        label: AppLocalizations.of(context)!.copy,
        iconAsset: ChatMessageContextMenuIcons.copy,
        onPressed: onCopy,
      ),
    ];
  }

  Future<void> _openForwardRecipientSelector({
    String? text,
    ForwardAttachment? attachment,
  }) async {
    final defaultUser = ref.read(defaultUserProvider);
    if (defaultUser == null) return;

    final isMobile =
        Platform.isIOS ||
        Platform.isAndroid ||
        MediaQuery.of(context).size.width < Responsiveness.kTabletBreakpoint;
    final selection = await Navigator.push<_ForwardRecipientSelection>(
      context,
      MaterialPageRoute(
        builder: (_) => _ForwardRecipientSelectorScreen(
          defaultUser: defaultUser,
          forwardedText: text,
          forwardedAttachment: attachment,
        ),
        settings: const RouteSettings(name: _kForwardRecipientRouteName),
      ),
    );
    if (isMobile || !mounted || selection?.attachment == null) return;

    // The recipient selector must finish popping before opening the send
    // confirmation. Otherwise its route can dismiss the confirmation too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showForwardedAttachmentDraft(selection!.room, selection.attachment!);
    });
  }

  void _consumeForwardDraft(ChatRoom room) {
    final initialAttachment = widget.initialForwardAttachment;
    if (initialAttachment != null &&
        _forwardDraftRoomIdBase58 != room.idBase58) {
      _initialComposerText = widget.initialMessageText;
      _forwardDraftRoomIdBase58 = room.idBase58;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showForwardedAttachmentDraft(room, initialAttachment);
      });
      return;
    }

    final pending = ref.read(_pendingForwardDraftProvider);
    if (pending != null && pending.roomIdBase58 == room.idBase58) {
      _initialComposerText = pending.text;
      _forwardDraftRoomIdBase58 = room.idBase58;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(_pendingForwardDraftProvider) == pending) {
          ref.read(_pendingForwardDraftProvider.notifier).state = null;
        }
      });
      return;
    }

    if (_forwardDraftRoomIdBase58 == room.idBase58) return;

    _initialComposerText = widget.initialMessageText;
    _forwardDraftRoomIdBase58 = widget.initialMessageText == null
        ? null
        : room.idBase58;
  }

  void _showForwardedAttachmentDraft(
    ChatRoom room,
    ForwardAttachment attachment,
  ) {
    if (room.idBase58 != _activeRoomIdBase58) {
      _log.warning('Not attaching a forwarded file to a different chat');
      return;
    }
    final file = File(attachment.path);
    if (!file.existsSync()) {
      _log.warning('Could not forward an attachment that is not local');
      return;
    }
    _showFilePreview(
      file,
      displayName: attachment.name,
      initialDescription: attachment.description,
    );
  }

  void _handleClick(String value) {
    switch (value) {
      case 'groupSettings':
        _openGroupSettings();
        break;
    }
  }

  void _openGroupSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _GroupSettingsPage(room)),
    );
  }

  void _openUserDetails(User user) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserDetailsScreen(user: user)),
    );
  }

  void _showFilePreview(
    File file, {
    String? displayName,
    String? initialDescription,
  }) {
    if (!file.existsSync()) {
      _log.warning('Could not preview an attachment that is not local');
      return;
    }

    setState(() {
      _pendingFilePreview = _PendingFilePreview(
        file: file,
        displayName: displayName ?? basename(file.path),
        sizeLabel: fileSize(file.lengthSync()),
      );
      // Only a forwarded caption replaces the composer text; a draft typed
      // before picking the file stays and becomes the caption.
      if (initialDescription != null && initialDescription.isNotEmpty) {
        _initialComposerText = initialDescription;
      }
    });
  }

  void _dismissFilePreview() {
    setState(() => _pendingFilePreview = null);
  }

  Future<void> _openPhotoPicker(ChatRoom room) async {
    File? file;
    if (Platform.isAndroid || Platform.isIOS) {
      final result = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1024.0,
        maxHeight: 1024.0,
        imageQuality: 60,
      );
      if (result != null) file = File(result.path);
    } else {
      final result = await FilePicker.platform.pickFiles(type: FileType.image);
      if (result?.files.single.path != null) {
        file = File(result!.files.single.path!);
      }
    }

    if (file == null || !mounted) return;
    _showFilePreview(file);
  }

  Future<void> _openAttachmentPicker(ChatRoom room) async {
    final result = await FilePicker.platform.pickFiles();
    if (result?.files.single.path == null || !mounted) return;
    _showFilePreview(File(result!.files.single.path!));
  }

  void _openAudioRecorder(ChatRoom room) {
    showModalBottomSheet(
      context: context,
      enableDrag: false,
      isDismissible: false,
      builder: (_) {
        return _RecordAudioDialog(
          room: room,
          onSendPressed: (file, description) {
            final worker = ref.read(qaulWorkerProvider);
            worker.sendFile(
              pathName: file.path,
              conversationId: room.conversationId,
              description: description.text,
            );
          },
        );
      },
    );
  }

  Future<void> _copyMessage(
    BuildContext dialogContext,
    BuildContext messageContext,
    String text,
  ) async {
    final requestVersion = ++_copyRequestVersion;
    _clearCopyFeedback();
    final messageRect = _messageRectInOverlay(messageContext);
    Navigator.pop(dialogContext);

    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted ||
        requestVersion != _copyRequestVersion ||
        messageRect == null) {
      return;
    }

    _showCopyFeedback(messageRect);
  }

  Future<void> _shareMessage(
    BuildContext dialogContext,
    BuildContext messageContext,
    String text,
  ) async {
    final shareOrigin = _shareOriginInOverlay(messageContext);
    Navigator.pop(dialogContext);

    if (text.trim().isEmpty) return;

    try {
      await (widget.messageShareService ?? const SystemMessageShareService())
          .shareText(text: text, sharePositionOrigin: shareOrigin);
    } on Object catch (error, stackTrace) {
      _log.warning('Could not open the system share sheet', error, stackTrace);
    }
  }

  Future<void> _shareAttachment(
    BuildContext dialogContext,
    BuildContext messageContext,
    ({String name, String uri}) attachment,
  ) async {
    final shareOrigin = _shareOriginInOverlay(messageContext);
    Navigator.pop(dialogContext);

    try {
      await (widget.messageShareService ?? const SystemMessageShareService())
          .shareFile(
            filePath: attachment.uri,
            fileName: attachment.name,
            sharePositionOrigin: shareOrigin,
          );
    } on Object catch (error, stackTrace) {
      _log.warning('Could not share attachment', error, stackTrace);
    }
  }

  Future<void> _copyAttachment(
    BuildContext dialogContext,
    BuildContext messageContext,
    ({String name, String uri}) attachment,
  ) async {
    final requestVersion = ++_copyRequestVersion;
    _clearCopyFeedback();
    final messageRect = _messageRectInOverlay(messageContext);
    Navigator.pop(dialogContext);

    try {
      await (widget.messageShareService ?? const SystemMessageShareService())
          .copyFile(filePath: attachment.uri, fileName: attachment.name);
    } on Object catch (error, stackTrace) {
      _log.warning('Could not copy attachment', error, stackTrace);
      return;
    }

    if (!mounted ||
        requestVersion != _copyRequestVersion ||
        messageRect == null) {
      return;
    }
    _showCopyFeedback(messageRect);
  }

  Future<void> _saveAttachment(
    BuildContext dialogContext,
    ({String name, String uri}) attachment,
  ) async {
    Navigator.pop(dialogContext);
    final l10n = AppLocalizations.of(context)!;

    String? feedback;
    try {
      final outcome =
          await (widget.messageShareService ??
                  const SystemMessageShareService())
              .saveFile(filePath: attachment.uri, fileName: attachment.name);
      if (outcome == AttachmentSaveOutcome.saved) {
        feedback = l10n.attachmentSaved;
      }
    } on Object catch (error, stackTrace) {
      _log.warning('Could not save attachment', error, stackTrace);
      feedback = l10n.attachmentSaveFailed;
    }
    if (feedback == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(feedback)));
  }

  void _openMessageInfo(
    BuildContext dialogContext,
    Message message,
    String senderName,
  ) {
    Navigator.pop(dialogContext);
    _setSelectedContextMenuMessageId(null);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        barrierColor: Colors.transparent,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => _MessageInfoSheet(
          message: message,
          senderName: senderName,
          onClosePressed: () => Navigator.pop(sheetContext),
        ),
      );
    });
  }

  /// The long-pressed context is the full-width message row, so anchor to
  /// the bubble inside it; fall back to the row if there is none.
  Rect? _messageRectInOverlay(BuildContext messageContext) => _rectInOverlay(
    _bubbleRenderObject(messageContext) ?? messageContext.findRenderObject(),
  );

  RenderObject? _bubbleRenderObject(BuildContext messageContext) {
    RenderObject? bubble;
    void visit(Element element) {
      if (bubble != null) return;
      if (element.widget.key == QaulChatBubble.surfaceKey) {
        bubble = element.renderObject;
        return;
      }
      element.visitChildren(visit);
    }

    messageContext.visitChildElements(visit);
    return bubble;
  }

  Rect? _rectInOverlay(RenderObject? renderObject) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (renderObject is! RenderBox ||
        overlayBox == null ||
        !renderObject.attached) {
      return null;
    }

    return renderObject.localToGlobal(Offset.zero, ancestor: overlayBox) &
        renderObject.size;
  }

  /// The iPad share popover rejects origins that are empty or extend past the
  /// screen, so clip the message to its visible part.
  Rect? _shareOriginInOverlay(BuildContext messageContext) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null || !overlayBox.hasSize) return null;

    final screenRect = Offset.zero & overlayBox.size;
    final visibleRect = _messageRectInOverlay(
      messageContext,
    )?.intersect(screenRect);
    if (visibleRect != null &&
        visibleRect.width > 0 &&
        visibleRect.height > 0) {
      return visibleRect;
    }

    return Rect.fromCenter(center: screenRect.center, width: 1, height: 1);
  }

  void _showCopyFeedback(Rect messageRect) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null) return;

    _clearCopyFeedback();

    const feedbackWidth = 140.0;
    const feedbackHeight = 52.0;
    const viewportPadding = kQaulPageMargin;
    final left = (messageRect.right - feedbackWidth)
        .clamp(
          viewportPadding,
          overlayBox.size.width - feedbackWidth - viewportPadding,
        )
        .toDouble();
    final top = (messageRect.top + (messageRect.height - feedbackHeight) / 2)
        .clamp(
          viewportPadding,
          overlayBox.size.height - feedbackHeight - viewportPadding,
        )
        .toDouble();

    _copyFeedbackEntry = OverlayEntry(
      builder: (context) => Positioned(
        left: left,
        top: top,
        child: IgnorePointer(
          child: FadeTransition(
            key: const ValueKey('copy-feedback-fade'),
            opacity: _copyFeedbackFadeController,
            child: const _CopyFeedbackToast(),
          ),
        ),
      ),
    );
    overlay.insert(_copyFeedbackEntry!);
    _copyFeedbackTimer = Timer(const Duration(seconds: 2), () {
      final entry = _copyFeedbackEntry;
      _copyFeedbackFadeController.reverse().whenComplete(() {
        if (_copyFeedbackEntry != entry) return;
        _copyFeedbackEntry?.remove();
        _copyFeedbackEntry = null;
      });
    });
  }

  void _clearCopyFeedback() {
    _copyFeedbackTimer?.cancel();
    _copyFeedbackEntry?.remove();
    _copyFeedbackEntry = null;
    _copyFeedbackFadeController
      ..stop()
      ..value = 1;
  }

  void _invalidateCopyFeedback() {
    _copyRequestVersion++;
    _clearCopyFeedback();
  }

  @override
  void dispose() {
    _clearCopyFeedback();
    _copyFeedbackFadeController.dispose();
    _selectedContextMenuMessageIdNotifier.dispose();
    super.dispose();
  }

  Widget _buildChatHeader({
    required ChatRoom room,
    required AppLocalizations l10n,
    required User? directPeer,
    required VoidCallback closeChat,
    required bool showBackButton,
  }) {
    final menuEntries = [
      for (final option in _overflowMenuOptions.entries)
        ChatHeaderMenuEntry(id: option.key, label: option.value),
    ];

    if (_chatRenderMode == ChatRenderMode.group) {
      return ChatHeader.group(
        onBackPressed: closeChat,
        backButtonTooltip: l10n.backButtonTooltip,
        avatar: QaulAvatar.groupSmall(),
        groupName: room.name ?? 'Group',
        membersCount: room.members.length,
        showBackButton: showBackButton,
        menuEntries: menuEntries,
        onMenuSelected: _handleClick,
      );
    }

    return ChatHeader(
      onBackPressed: closeChat,
      backButtonTooltip: l10n.backButtonTooltip,
      showBackButton: showBackButton,
      avatar: Semantics(
        button: directPeer != null,
        label: directPeer?.name,
        child: InkResponse(
          onTap: directPeer == null ? null : () => _openUserDetails(directPeer),
          radius: 24,
          child: QaulAvatar.small(user: directPeer),
        ),
      ),
      displayName: directPeer?.name ?? room.name ?? l10n.unknown,
      isOnline: false,
      onlineLabel: '',
      lastSeenLabel: '',
    );
  }

  void _scheduleUpdateCurrentOpenChat() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(currentOpenChatRoom.notifier).state = room;
        ref.read(qaulWorkerProvider).getChatRoomMessages(room.conversationId);
      });

  @override
  void initState() {
    super.initState();
    _copyFeedbackFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: 1,
    );
    _activeRoomIdBase58 = room.idBase58;
    _consumeForwardDraft(room);
    _scheduleUpdateCurrentOpenChat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMenuOptionsBasedOnRoomType(resolveChatRenderMode(room));
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room == room) return;
    if (oldWidget.room.idBase58 != room.idBase58) {
      _invalidateCopyFeedback();
    }
    _consumeForwardDraft(room);
    _updateMenuOptionsBasedOnRoomType(resolveChatRenderMode(room));
    _scheduleUpdateCurrentOpenChat();
  }

  /// Resolves this screen's room when chat routes can be stacked.
  ///
  /// [currentOpenChatRoom] may belong to another chat stacked above this one,
  /// so it is only used when it matches this screen's room. A brand-new direct
  /// chat is not in [chatRoomsProvider] until the room list is polled again,
  /// and its messages are only merged into [currentOpenChatRoom] until then.
  ChatRoom _resolveStackedRoom({
    required List<ChatRoom> rooms,
    required ChatRoom? currentRoom,
  }) {
    final roomId = widget.room.idBase58;
    final listedRoom = rooms.firstWhereOrNull(
      (item) => item.idBase58 == roomId,
    );
    final openRoom = currentRoom?.idBase58 == roomId ? currentRoom : null;

    if (listedRoom == null) return openRoom ?? widget.room;
    // A room that just appeared in the list has no messages until the next
    // message fetch; keep showing the ones already loaded for the open room.
    if (listedRoom.messages == null && openRoom?.messages != null) {
      return listedRoom.copyWith(
        lastMessageIndex: openRoom!.lastMessageIndex,
        messages: openRoom.messages,
      );
    }
    return listedRoom;
  }

  @override
  Widget build(BuildContext context) {
    final isMobileChat =
        Platform.isIOS ||
        Platform.isAndroid ||
        MediaQuery.of(context).size.width < Responsiveness.kTabletBreakpoint;
    final currentRoom = ref.watch(currentOpenChatRoom);
    final rooms = ref.watch(chatRoomsProvider);
    final room = isMobileChat
        ? _resolveStackedRoom(rooms: rooms, currentRoom: currentRoom)
        : currentRoom;

    if (room == null) {
      return Scaffold(body: const QaulLoadingIndicator());
    }

    if (_activeRoomIdBase58 != room.idBase58) {
      _invalidateCopyFeedback();
      _activeRoomIdBase58 = room.idBase58;
      _pendingFilePreview = null;
      _consumeForwardDraft(room);
    }

    final refreshCurrentRoom = useCallback(() async {
      if (!mounted) return;
      final worker = ref.read(qaulWorkerProvider);
      worker.getChatRoomMessages(
        room.conversationId,
        lastIndex: room.lastMessageIndex ?? 1,
      );
    }, [room]);

    final closeChat = useCallback(() {
      if (!mounted) return;
      ref.read(currentOpenChatRoom.notifier).state = null;
      if (_kChatRouteName == ModalRoute.of(context)?.settings.name) {
        Navigator.pop(context);
      }
    }, [room]);

    final sendMessage = useCallback((types.PartialText msg) {
      if (!mounted) return;
      final filePreview = _pendingFilePreview;
      if (filePreview == null && msg.text.trim().isEmpty) return;
      setState(() {
        _initialComposerText = null;
        _forwardDraftRoomIdBase58 = null;
        _pendingFilePreview = null;
      });
      final worker = ref.read(qaulWorkerProvider);
      if (filePreview != null) {
        worker.sendFile(
          pathName: filePreview.file.path,
          conversationId: room.conversationId,
          description: msg.text,
        );
      } else {
        worker.sendMessage(room.conversationId, msg.text);
      }
    }, [room, _pendingFilePreview]);

    final l10n = AppLocalizations.of(context)!;
    final directPeer = _directChatPeer(room);
    final chatBackgroundColor = Theme.of(context).scaffoldBackgroundColor;
    final showBackButton = isMobileChat;
    _chatRenderMode = resolveChatRenderMode(room);
    final isLoadingMessages = room.messages == null;
    final chatMessages = isLoadingMessages
        ? const <types.Message>[]
        : messages(room, l10n: l10n, renderMode: _chatRenderMode)!;
    final dateDividerTextStyle = chatDateDividerTextStyle(context);

    return Scaffold(
      backgroundColor: chatBackgroundColor,
      resizeToAvoidBottomInset: true,
      // Laid out bottom-up so the list paints first and the header's shadow
      // is drawn over it, while the header keeps its own (zoom-aware) height.
      body: Column(
        verticalDirection: VerticalDirection.up,
        children: [
          Expanded(
            child: CronTaskDecorator(
              callback: () => refreshCurrentRoom(),
              schedule: const Duration(milliseconds: 300),
              child: SafeArea(
                top: false,
                bottom: false,
                child: Chat(
                  key: ValueKey(
                    'chat-list-${room.idBase58}-${isLoadingMessages ? 'loading' : 'loaded'}',
                  ),
                  showUserAvatars: false,
                  showUserNames: false,
                  messageWidthRatio: _kChatMessageWidthRatio,
                  user: user.toInternalUser(),
                  useTopSafeAreaInset: false,
                  dateHeaderThreshold: const Duration(days: 365).inMilliseconds,
                  groupMessagesThreshold: const Duration(
                    days: 365,
                  ).inMilliseconds,
                  messages: chatMessages,
                  disableImageGallery: _isDesktopPlatform,
                  onSendPressed: sendMessage,
                  inputOptions: const InputOptions(
                    sendButtonVisibilityMode: SendButtonVisibilityMode.always,
                  ),
                  avatarBuilder: (id) {
                    var user = room.members.firstWhereOrNull(
                      (u) => id.id == u.idBase58,
                    );
                    if (user == null) return const SizedBox();
                    return QaulAvatar.small(user: user, badgeEnabled: false);
                  },
                  emptyState: isLoadingMessages
                      ? const Center(child: QaulLoadingIndicator())
                      : Center(child: Text(l10n.chatEmptyState)),
                  bubbleBuilder:
                      (
                        child, {
                        required message,
                        required nextMessageInGroup,
                      }) => _bubbleBuilder(
                        child,
                        message: message,
                        nextMessageInGroup: nextMessageInGroup,
                        followsDateHeader: _messageFollowsDateHeader(
                          message,
                          chatMessages,
                        ),
                      ),
                  systemMessageBuilder: _buildSystemMessage,
                  customBottomWidget: _ChatTextFooter(
                    key: ValueKey(room.idBase58),
                    isDisabled: room.status != ChatRoomStatus.active,
                    disabledMessage:
                        room.status != ChatRoomStatus.inviteAccepted
                        ? null
                        : 'Please wait for the admin to confirm your acceptance to send messages',
                    hintText: _chatRenderMode == ChatRenderMode.group
                        ? l10n.groupChatMessageHint
                        : l10n.privateMessageHint,
                    mentionSuggestions: _chatRenderMode == ChatRenderMode.group
                        ? [
                            for (final member in room.members)
                              if (member.idBase58 != user.idBase58 &&
                                  member.name.trim().isNotEmpty)
                                ChatMentionSuggestion(
                                  id: member.idBase58,
                                  label: member.name,
                                ),
                            const ChatMentionSuggestion(
                              id: 'all',
                              label: 'all',
                              isEveryone: true,
                            ),
                          ]
                        : const [],
                    initialText: _initialComposerText,
                    preview: _pendingFilePreview == null
                        ? null
                        : ChatFooterPreviewData(
                            title: _pendingFilePreview!.displayName,
                            titleIsFileName: true,
                            content: _pendingFilePreview!.sizeLabel,
                            leading: const Icon(
                              Icons.insert_drive_file_outlined,
                              size: 24,
                            ),
                          ),
                    onDismissPreview: _pendingFilePreview == null
                        ? null
                        : _dismissFilePreview,
                    previewDismissTooltip: l10n.removeAttachment,
                    allowEmptySend: _pendingFilePreview != null,
                    onSendPressed: sendMessage,
                    onSendAudioPressed: Platform.isLinux
                        ? null
                        : () => _openAudioRecorder(room),
                    onPickImagePressed: () => _openPhotoPicker(room),
                    onAttachmentPressed: () => _openAttachmentPicker(room),
                  ),
                  onMessageLongPress: _handleMessageLongPress,
                  onMessageTap: (context, message) async {
                    if (_isDesktopPlatform && message is types.ImageMessage) {
                      _openDesktopImageGallery(message, chatMessages);
                      return;
                    }
                    if (message is! types.FileMessage ||
                        _isReceivingFile(message)) {
                      return;
                    }
                    if (Platform.isIOS || Platform.isAndroid) {
                      OpenFilex.open(message.uri);
                      return;
                    }

                    final file = Uri.file(message.uri);

                    final parentDirectory = File.fromUri(file).parent.uri;

                    for (final uri in [file, parentDirectory]) {
                      if (await canLaunchUrl(uri)) {
                        launchUrl(uri);
                        return;
                      }
                    }
                  },
                  textMessageBuilder:
                      (
                        message, {
                        required int messageWidth,
                        required bool showName,
                      }) {
                        return TextMessage(
                          message: message,
                          usePreviewData: true,
                          hideBackgroundOnEmojiMessages: true,
                          showName: false,
                          emojiEnlargementBehavior:
                              EmojiEnlargementBehavior.multi,
                        );
                      },
                  fileMessageBuilder: (message, {required int messageWidth}) {
                    final contentWidth = _chatContentWidth(messageWidth);
                    return ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: contentWidth.toDouble(),
                      ),
                      child: FileMessageWidget(
                        message: message,
                        isDefaultUser: message.author.id == user.idBase58,
                      ),
                    );
                  },
                  imageMessageBuilder: (message, {required int messageWidth}) {
                    final contentWidth = _chatContentWidth(messageWidth);
                    return ImageMessageWidget(
                      message: message,
                      messageWidth: chatMediaExtent(contentWidth),
                      isDefaultUser: message.author.id == user.idBase58,
                    );
                  },
                  audioMessageBuilder: (message, {required int messageWidth}) {
                    final contentWidth = _chatContentWidth(messageWidth);
                    return SizedBox(
                      width: AudioMessageWidget.width(contentWidth.toDouble()),
                      child: AudioMessageWidget(
                        message: message,
                        messageWidth: chatMediaExtent(contentWidth),
                        isDefaultUser: message.author.id == user.idBase58,
                      ),
                    );
                  },
                  customDateHeaderText: (dt) => DateFormat(
                    'EEEE, MMMM d, yyyy',
                    'en',
                  ).format(dt.toLocal()),
                  dateHeaderBuilder: (header) => Padding(
                    padding: _dateHeaderPadding(header.dateTime, chatMessages),
                    child: Center(
                      child: Text(header.text, style: dateDividerTextStyle),
                    ),
                  ),
                  theme: DefaultChatTheme(
                    userAvatarNameColors: [
                      colorGenerationStrategy(
                        directPeer?.idBase58 ??
                            otherUser?.idBase58 ??
                            room.idBase58,
                      ),
                    ],
                    backgroundColor: chatBackgroundColor,
                    messageMaxWidth: double.infinity,
                    messageInsetsVertical: 0,
                    messageInsetsHorizontal: 0,
                    bubbleMargin: EdgeInsets.zero,
                    sentMessageBodyTextStyle: const TextStyle(
                      fontSize: 17,
                      color: Colors.white,
                    ),
                    receivedMessageBodyTextStyle: const TextStyle(
                      fontSize: 17,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ),
          ),
          _buildChatHeader(
            room: room,
            l10n: l10n,
            directPeer: directPeer,
            closeChat: closeChat,
            showBackButton: showBackButton,
          ),
        ],
      ),
    );
  }

  User _author(Message e, AppLocalizations l10n) {
    if (e.senderId.equals(user.id)) return user;
    final store = ref.read(usersStoreProvider.notifier);
    return store.findMemberInRoom(e.senderId, room) ??
        User(name: l10n.unknown, id: e.senderId);
  }

  EdgeInsets _dateHeaderPadding(
    DateTime date,
    List<types.Message> chatMessages,
  ) {
    final messageIndex = chatMessages.indexWhere(
      (message) => message.createdAt == date.millisecondsSinceEpoch,
    );
    if (messageIndex == -1) {
      return const EdgeInsets.symmetric(vertical: 12);
    }

    // flutter_chat_ui inserts the first date header immediately before the
    // oldest message, without its normal MessageSpacer.
    if (messageIndex == chatMessages.length - 1) {
      return const EdgeInsets.only(bottom: 12);
    }

    final message = chatMessages[messageIndex];
    final previousMessage = chatMessages[messageIndex + 1];
    final hasPreviousMessageSpacer =
        previousMessage.type != types.MessageType.system &&
        (previousMessage.author.id != message.author.id ||
            (message.createdAt! - previousMessage.createdAt!) >
                const Duration(days: 365).inMilliseconds);

    // A date header follows a package-generated spacer only when the author
    // changes (or the gap exceeds the grouping threshold). Compensate for
    // that spacer so the visible gap to the previous bubble is always 12px.
    return EdgeInsets.only(top: hasPreviousMessageSpacer ? 0 : 12, bottom: 12);
  }

  List<types.Message>? messages(
    ChatRoom room, {
    required AppLocalizations l10n,
    required ChatRenderMode renderMode,
  }) {
    final projection = buildChatTimelineProjection(
      room: room,
      signedInUser: user,
      l10n: l10n,
      renderMode: renderMode,
      ref: ref,
      resolveAuthor: _author,
    );
    if (projection == null) {
      _domainMessagesById = {};
      return null;
    }
    _messagePresentations = projection.presentations;
    _domainMessagesById = {
      for (final message in room.messages!) message.messageIdBase58: message,
    };
    return projection.internalMessages;
  }

  /// Renders group system messages. Joins and rename notices decode back to a
  /// design-system meta model; everything else falls back to centered text.
  Widget _buildSystemMessage(types.SystemMessage message) {
    final Widget child;
    switch (_decodeMetaMessage(message)) {
      case GroupJoinMetaChatMessage(:final userName, :final joinedSuffix):
        child = GroupJoinMetaMessage(
          userName: userName,
          joinedSuffix: joinedSuffix,
        );
      case DuplicateUsernameMetaChatMessage(
        :final prefix,
        :final emphasizedName,
        :final actionLabel,
      ):
        child = DuplicateUsernameMetaMessage(
          prefix: prefix,
          emphasizedName: emphasizedName,
          actionLabel: actionLabel,
          onEditPressed: _chatRenderMode == ChatRenderMode.group
              ? _openGroupSettings
              : null,
        );
      default:
        return SystemMessage(message: message.text);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: child,
    );
  }

  Widget _bubbleBuilder(
    Widget child, {
    required types.Message message,
    required bool nextMessageInGroup,
    required bool followsDateHeader,
  }) {
    if (message.type == types.MessageType.custom) {
      return Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 6),
        margin: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey, width: 0.5),
          borderRadius: const BorderRadius.all(Radius.circular(20)),
        ),
        child: child,
      );
    }

    final presentation = _messagePresentations[message.id];
    if (presentation == null) return child;

    final bubble = _MessageSelectionGesture(
      message: message,
      onGestureStarted: () => _activeMessageSelectionGestureId = message.id,
      onGestureFinished: () {
        if (_activeMessageSelectionGestureId == message.id) {
          _activeMessageSelectionGestureId = null;
        }
      },
      onMenuRequested: (bubbleContext, messageRect) => _openMessageContextMenu(
        bubbleContext,
        message,
        scaledMessageRect: messageRect,
      ),
      builder: (selectionInset, selectionOutlineOpacity, selectionKey) =>
          ValueListenableBuilder<String?>(
            valueListenable: _selectedContextMenuMessageIdNotifier,
            builder: (context, selectedMessageId, _) {
              // The gesture fades the outline in while holding and out after the
              // menu closes. While the menu is open (also when it was opened
              // without a press, e.g. by an accessibility action) it is fully shown.
              final outlineOpacity = message.id == selectedMessageId
                  ? 1.0
                  : selectionOutlineOpacity;
              final isSelected = outlineOpacity > 0;
              if (message is types.TextMessage) {
                return ChatMessageRenderer.renderText(
                  presentation: presentation,
                  mode: _chatRenderMode,
                  clock: DateTime.now(),
                  mentionLabels: _chatRenderMode == ChatRenderMode.group
                      ? ['all', ...room.members.map((member) => member.name)]
                      : const [],
                  isSelected: isSelected,
                  topSpacingOverride: followsDateHeader ? 0 : null,
                  selectionInset: selectionInset,
                  selectionOutlineOpacity: outlineOpacity,
                  selectionKey: selectionKey,
                );
              }

              // An image's timestamp moves into a pill over it once the image
              // is known to render edge to edge, often only after decoding.
              return ListenableBuilder(
                listenable: ImageMessageWidget.measuredSizeChanges,
                builder: (context, _) => ChatMessageRenderer.renderMedia(
                  child: child,
                  overlayTimestampOnImage:
                      message is types.ImageMessage &&
                      ImageMessageWidget.rendersFullBleed(message),
                  presentation: presentation,
                  mode: _chatRenderMode,
                  clock: DateTime.now(),
                  isSelected: isSelected,
                  mentionLabels: _chatRenderMode == ChatRenderMode.group
                      ? ['all', ...room.members.map((member) => member.name)]
                      : const [],
                  topSpacingOverride: followsDateHeader ? 0 : null,
                  selectionInset: selectionInset,
                  selectionOutlineOpacity: outlineOpacity,
                  selectionKey: selectionKey,
                ),
              );
            },
          ),
    );
    return ChatLinkHandler(onOpenLink: _openLink, child: bubble);
  }

  void _openLink(Uri link) {
    launchUrl(link, mode: LaunchMode.externalApplication).then(
      (opened) {
        if (!opened) _log.warning('Could not open link $link');
      },
      onError: (Object error, StackTrace stackTrace) {
        _log.warning('Could not open link $link', error, stackTrace);
      },
    );
  }

  bool _messageFollowsDateHeader(
    types.Message message,
    List<types.Message> chatMessages,
  ) {
    final messageIndex = chatMessages.indexWhere(
      (candidate) => candidate.id == message.id,
    );
    if (messageIndex == -1 || message.createdAt == null) return false;

    // flutter_chat_ui adds a header before the oldest message and before a
    // newer message when it is separated from the previous one by a day.
    if (messageIndex == chatMessages.length - 1) return true;

    final previousMessage = chatMessages[messageIndex + 1];
    if (previousMessage.createdAt == null) return false;

    final messageDate = DateTime.fromMillisecondsSinceEpoch(message.createdAt!);
    final previousDate = DateTime.fromMillisecondsSinceEpoch(
      previousMessage.createdAt!,
    );
    return messageDate.day != previousDate.day ||
        message.createdAt! - previousMessage.createdAt! >=
            const Duration(days: 365).inMilliseconds;
  }

  bool _isReceivingFile(types.FileMessage message) {
    return _isReceivingAttachment(message);
  }

  bool _isReceivingAttachment(types.Message message) {
    var isReceiving = false;
    if (message.metadata?.containsKey('messageState') ?? false) {
      final s = MessageState.fromJson(message.metadata!['messageState']);
      isReceiving = s == MessageState.receiving;
    }
    return isReceiving;
  }

  void _updateMenuOptionsBasedOnRoomType(ChatRenderMode mode) {
    var l10n = AppLocalizations.of(context)!;
    if (mode == ChatRenderMode.group && _overflowMenuOptions.isEmpty) {
      _overflowMenuOptions.addAll({'groupSettings': l10n.groupSettings});
    }
    if (mode == ChatRenderMode.direct && _overflowMenuOptions.isNotEmpty) {
      _overflowMenuOptions.clear();
    }
  }
}

class _MessageSelectionGesture extends StatefulWidget {
  const _MessageSelectionGesture({
    required this.message,
    required this.builder,
    required this.onGestureStarted,
    required this.onGestureFinished,
    required this.onMenuRequested,
  });

  static const _holdDelay = Duration(milliseconds: 200);
  static const _holdDuration = Duration(milliseconds: 600);
  static const _pressDuration = Duration(milliseconds: 200);
  static const _clickPressDuration = Duration(milliseconds: 100);
  static const _returnDuration = Duration(milliseconds: 200);
  static const _outlineFadeOutDuration = Duration(milliseconds: 150);
  static const _selectedInset = 4.0;

  final types.Message message;
  final Widget Function(
    double selectionInset,
    double selectionOutlineOpacity,
    GlobalKey selectionKey,
  )
  builder;
  final VoidCallback onGestureStarted;
  final VoidCallback onGestureFinished;
  final Future<void> Function(BuildContext context, Rect? messageRect)
  onMenuRequested;

  @override
  State<_MessageSelectionGesture> createState() =>
      _MessageSelectionGestureState();
}

class _MessageSelectionGestureState extends State<_MessageSelectionGesture>
    with TickerProviderStateMixin {
  final _selectionKey = GlobalKey();
  Timer? _pressDelayTimer;
  Timer? _menuTimer;
  Offset? _pointerOrigin;

  /// How far the bubble is pressed in, from 0 (rest) to 1 (fully inset).
  late final AnimationController _pressController;

  /// Opacity of the selection outline.
  late final AnimationController _outlineController;

  bool _menuIsOpen = false;

  /// Whether [_pressController] is running the bounce back to rest.
  bool _returningToRest = false;

  bool get _supportsHaptics => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: _MessageSelectionGesture._pressDuration,
    );
    _outlineController = AnimationController(
      vsync: this,
      duration: _MessageSelectionGesture._pressDuration,
      reverseDuration: _MessageSelectionGesture._outlineFadeOutDuration,
    );
  }

  @override
  void dispose() {
    _pressDelayTimer?.cancel();
    _menuTimer?.cancel();
    _pressController.dispose();
    _outlineController.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_menuIsOpen) return;

    final isSecondaryMouseClick =
        event.kind == PointerDeviceKind.mouse &&
        (event.buttons & kSecondaryMouseButton) != 0;
    if (isSecondaryMouseClick) {
      widget.onGestureStarted();
      _openMenu(fromClick: true);
      return;
    }

    if ((event.buttons & kPrimaryButton) == 0) return;
    _cancelPendingSelection();
    _pointerOrigin = event.position;
    widget.onGestureStarted();
    _pressDelayTimer = Timer(_MessageSelectionGesture._holdDelay, () {
      if (_pointerOrigin == null || _menuIsOpen) return;
      _returningToRest = false;
      _pressController.forward();
      _outlineController.forward();
    });
    _menuTimer = Timer(_MessageSelectionGesture._holdDuration, () {
      if (_pointerOrigin != null && !_menuIsOpen) _openMenu();
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    final origin = _pointerOrigin;
    if (origin == null || _menuIsOpen) return;
    if ((event.position - origin).distance > kTouchSlop) {
      _cancelPendingSelection();
    }
  }

  void _cancelPendingSelection() {
    if (_pointerOrigin == null) return;
    _pointerOrigin = null;
    _pressDelayTimer?.cancel();
    _menuTimer?.cancel();
    widget.onGestureFinished();
    _returningToRest = false;
    if (_pressController.value > 0) _pressController.reverse();
    if (_outlineController.value > 0) _outlineController.reverse();
  }

  Rect? _surfaceRect() {
    final surfaceBox =
        _selectionKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (surfaceBox == null || overlayBox == null || !surfaceBox.attached) {
      return null;
    }

    return surfaceBox.localToGlobal(Offset.zero, ancestor: overlayBox) &
        surfaceBox.size;
  }

  Future<void> _openMenu({bool fromClick = false}) async {
    if (_menuIsOpen) return;
    setState(() => _menuIsOpen = true);
    // Opening the menu route cancels the pointer that is still down. Forget
    // it first so that cancel doesn't read as the user letting go and drop
    // the selection while the menu is visible.
    _pointerOrigin = null;
    _pressDelayTimer?.cancel();
    _menuTimer?.cancel();
    if (_supportsHaptics) unawaited(HapticFeedback.mediumImpact());

    final menu = widget.onMenuRequested(context, _surfaceRect());
    _outlineController.forward();
    unawaited(_playReturnToRest(fromClick: fromClick));

    await menu;
    if (!mounted) return;
    setState(() => _menuIsOpen = false);
    widget.onGestureFinished();
    _outlineController.reverse();
  }

  /// Presses in (instantly for a right-click, which has no hold) and then
  /// returns the bubble to rest with a single bounce once the menu shows.
  Future<void> _playReturnToRest({required bool fromClick}) async {
    try {
      _returningToRest = false;
      if (fromClick) {
        await _pressController
            .animateTo(
              1,
              duration: _MessageSelectionGesture._clickPressDuration,
              curve: Curves.easeOut,
            )
            .orCancel;
      } else {
        _pressController.value = 1;
      }
      if (!mounted) return;
      _returningToRest = true;
      await _pressController
          .animateBack(0, duration: _MessageSelectionGesture._returnDuration)
          .orCancel;
    } on TickerCanceled {
      // A new press took over the animation.
    } finally {
      if (mounted) _returningToRest = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_pressController, _outlineController]),
      builder: (context, _) {
        final pressed = _returningToRest
            ? 1 - _singleBounce.transform(1 - _pressController.value)
            : Curves.easeOut.transform(_pressController.value);
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: (_) {
            if (!_menuIsOpen) _cancelPendingSelection();
          },
          onPointerCancel: (_) {
            if (!_menuIsOpen) _cancelPendingSelection();
          },
          child: widget.builder(
            _MessageSelectionGesture._selectedInset * pressed,
            _outlineController.value,
            _selectionKey,
          ),
        );
      },
    );
  }
}

const _singleBounce = _SingleBounceCurve();

/// Reaches the end at 60% of the duration, then dips back once and settles,
/// like [Curves.bounceOut] with a single bounce. With the 4 px selection inset
/// the dip is 1.5 px, enough to be seen.
class _SingleBounceCurve extends Curve {
  const _SingleBounceCurve();

  static const _impact = 0.6;
  static const _depth = 0.375;

  @override
  double transformInternal(double t) {
    if (t < _impact) {
      final x = t / _impact;
      return x * x;
    }
    final x = (t - _impact) / (1 - _impact);
    return 1 - _depth * math.sin(math.pi * x);
  }
}

class _MessageContextMenuLayoutDelegate extends SingleChildLayoutDelegate {
  const _MessageContextMenuLayoutDelegate({
    required this.messageRect,
    required this.alignRight,
    required this.viewportPadding,
  });

  /// Distance between the message and the menu, from the Penpot design.
  static const _gap = 6.0;

  final Rect messageRect;
  final bool alignRight;
  final EdgeInsets viewportPadding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().tighten(width: ChatMessageContextMenu.width);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minimumLeft = viewportPadding.left;
    final maximumLeft = (size.width - childSize.width - viewportPadding.right)
        .clamp(minimumLeft, double.infinity)
        .toDouble();
    final preferredLeft = alignRight
        ? messageRect.right - childSize.width
        : messageRect.left;
    final left = preferredLeft.clamp(minimumLeft, maximumLeft).toDouble();

    final minimumTop = viewportPadding.top;
    final maximumTop = (size.height - childSize.height - viewportPadding.bottom)
        .clamp(minimumTop, double.infinity)
        .toDouble();
    final belowMessage = messageRect.bottom + _gap;
    final preferredTop = belowMessage <= maximumTop
        ? belowMessage
        : messageRect.top - childSize.height - _gap;
    final top = preferredTop.clamp(minimumTop, maximumTop).toDouble();

    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_MessageContextMenuLayoutDelegate oldDelegate) =>
      messageRect != oldDelegate.messageRect ||
      alignRight != oldDelegate.alignRight ||
      viewportPadding != oldDelegate.viewportPadding;
}

class _CopyFeedbackToast extends StatelessWidget {
  const _CopyFeedbackToast();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey('copy-feedback-toast'),
      decoration: BoxDecoration(
        color: const Color(0xFF282828),
        border: Border.all(color: const Color(0xFF999999)),
        borderRadius: BorderRadius.circular(24),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 140, minHeight: 52),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          child: Text(
            AppLocalizations.of(context)!.messageCopied,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: Colors.white,
              fontFamily: kQaulFontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w400,
              height: 1.3,
              letterSpacing: 0.2,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}

extension _MessageExtension on Message {
  types.Message toInternalMessage(
    User author,
    WidgetRef ref, {
    required AppLocalizations l10n,
    ChatRoom? room,
  }) {
    var mappedState = status == MessageState.sent
        ? types.Status.sent
        : status == MessageState.confirmedByAll ||
              status == MessageState.confirmed
        ? types.Status.seen
        : null;

    if (content is TextMessageContent) {
      return types.TextMessage(
        id: messageIdBase58,
        text: (content as TextMessageContent).content,
        author: author.toInternalUser(),
        createdAt: receivedAt.millisecondsSinceEpoch,
        status: mappedState,
      );
    } else if (content is GroupEventContent) {
      final event = content as GroupEventContent;
      final text = ChatScreen.translateGroupEventMessage(
        event,
        author,
        l10n: l10n,
        room: room,
      );
      // A join with a non-empty announcement gets the emphasized-name treatment
      // (empty text means a suppressed pending-invite join).
      final isJoin =
          event.type == GroupEventContentType.joined && text.isNotEmpty;
      return types.SystemMessage(
        id: messageIdBase58,
        text: text,
        createdAt: receivedAt.millisecondsSinceEpoch,
        status: mappedState,
        metadata: isJoin
            ? _encodeMetaMessage(
                GroupJoinMetaChatMessage(
                  id: messageIdBase58,
                  userName: author.name,
                  joinedSuffix: l10n.groupEventJoinedSuffix,
                ),
              )
            : null,
      );
    } else if (content is FileShareContent) {
      var filePath = (content as FileShareContent).filePath(ref);

      String? mimeStr = lookupMimeType(filePath);
      if (mimeStr != null &&
          RegExp('image/.*').hasMatch(mimeStr) &&
          !filePath.endsWith('svg')) {
        return types.ImageMessage(
          id: messageIdBase58,
          author: author.toInternalUser(),
          createdAt: receivedAt.millisecondsSinceEpoch,
          showStatus: false,
          uri: filePath,
          size: (content as FileShareContent).size,
          name: (content as FileShareContent).fileName,
          metadata: {
            'description': (content as FileShareContent).description,
            'messageState': status.toJson(),
          },
        );
      } else if (mimeStr != null && RegExp('audio/.*').hasMatch(mimeStr)) {
        return types.AudioMessage(
          id: messageIdBase58,
          duration: const Duration(seconds: 100),
          author: author.toInternalUser(),
          createdAt: receivedAt.millisecondsSinceEpoch,
          showStatus: false,
          uri: filePath,
          size: (content as FileShareContent).size,
          name: (content as FileShareContent).fileName,
          metadata: {
            'description': (content as FileShareContent).description,
            'messageState': status.toJson(),
          },
        );
      }

      return types.FileMessage(
        id: messageIdBase58,
        name: (content as FileShareContent).fileName,
        size: (content as FileShareContent).size,
        uri: filePath,
        author: author.toInternalUser(),
        createdAt: receivedAt.millisecondsSinceEpoch,
        showStatus: false,
        metadata: {
          'description': (content as FileShareContent).description,
          'messageState': status.toJson(),
        },
      );
    }

    return types.TextMessage(
      id: messageIdBase58,
      text: 'THIS MESSAGE COULD NOT BE RENDERED. PLEASE CONTACT SUPPORT.',
      author: author.toInternalUser(),
      createdAt: receivedAt.millisecondsSinceEpoch,
      status: mappedState,
    );
  }
}

extension _UserExtension on User {
  types.User toInternalUser() => types.User(id: idBase58, firstName: name);
}
