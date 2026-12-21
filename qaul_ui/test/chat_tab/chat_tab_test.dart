import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_types/flutter_chat_types.dart' as types;
import 'package:flutter_chat_ui/flutter_chat_ui.dart' as chat_ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:local_notifications/src/local_notifications.dart';
import 'package:logging/logging.dart';
import 'package:qaul_components/qaul_components.dart'
    show
        ChatFooter,
        ChatHeader,
        ChatMessageContextMenu,
        QaulChatBubble,
        QaulAvatarBadge,
        QaulHeaderMoreGlyph,
        QaulTextScaler,
        QaulLoadingIndicator,
        QaulComponentsLocalizations,
        kChatBubbleLinkedGap;
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:qaul_rpc/src/generated/connections/transports.pb.dart';
import 'package:qaul_rpc/src/generated/services/chat/chat.pb.dart';
import 'package:qaul_ui/l10n/app_localizations.dart';
import 'package:qaul_ui/providers/providers.dart';
import 'package:qaul_ui/screens/home/tabs/chat/widgets/chat.dart';
import 'package:qaul_ui/screens/home/tabs/chat/widgets/message_share_service.dart';
import 'package:qaul_ui/screens/home/tabs/tab.dart';
import 'package:qaul_ui/screens/home/user_details_screen.dart';
import 'package:qaul_ui/stores/stores.dart';
import 'package:qaul_ui/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_utils/test_utils.dart';

part 'fixtures.dart';

part 'stubs.dart';

class TestChatRoomListNotifier extends ChatRoomListNotifier {
  static List<ChatRoom> rooms = [buildGroupChat()];

  @override
  List<ChatRoom> build() => rooms;
}

class TestUsersStore extends UsersStore {
  static List<User> users = [otherUser];

  @override
  List<User> build() => users;

  void setUsers(List<User> users) => state = users;
}

class TestUnreadChatRoomListNotifier extends ChatRoomListNotifier {
  @override
  List<ChatRoom> build() => [buildGroupChat().copyWith(unreadCount: 3)];
}

class FakeMessageShareService implements MessageShareService {
  String? sharedText;
  final sharedFiles = <({String name, String path})>[];
  final copiedFiles = <({String name, String path})>[];
  final savedFiles = <({String name, String path})>[];
  Rect? sharePositionOrigin;
  Object? saveError;
  AttachmentSaveOutcome saveOutcome = AttachmentSaveOutcome.saved;

  @override
  Future<void> shareText({
    required String text,
    required Rect? sharePositionOrigin,
  }) async {
    sharedText = text;
    this.sharePositionOrigin = sharePositionOrigin;
  }

  @override
  Future<void> shareFile({
    required String filePath,
    required String fileName,
    required Rect? sharePositionOrigin,
  }) async {
    sharedFiles.add((name: fileName, path: filePath));
    this.sharePositionOrigin = sharePositionOrigin;
  }

  @override
  Future<void> copyFile({
    required String filePath,
    required String fileName,
  }) async {
    copiedFiles.add((name: fileName, path: filePath));
  }

  @override
  Future<AttachmentSaveOutcome> saveFile({
    required String filePath,
    required String fileName,
  }) async {
    if (saveError case final error?) throw error;
    savedFiles.add((name: fileName, path: filePath));
    return saveOutcome;
  }
}

Message textMessage({
  required String id,
  required User sender,
  required String text,
  DateTime? sentAt,
}) {
  final timestamp = sentAt ?? DateTime(2000);
  return Message(
    senderId: sender.id,
    messageId: Uint8List.fromList(id.codeUnits),
    content: TextMessageContent(text),
    index: 1,
    sentAt: timestamp,
    receivedAt: timestamp,
  );
}

void main() {
  late Key chatKey;

  const shouldSkip = true;
  final isDesktop = Platform.isLinux || Platform.isMacOS || Platform.isWindows;

  Logger.root.onRecord.listen((LogRecord r) {
    final msg = '${r.level.name}: [${r.loggerName}]@${r.time}: ${r.message}';
    r.level >= Level.SEVERE
        ? stderr.writeln('$msg\n${r.error}\n${r.stackTrace}')
        : stdout.writeln(msg);
  });

  setUp(() {
    chatKey = UniqueKey();
    StubLibqaulWorker.sentTexts.clear();
    StubLibqaulWorker.sentFiles.clear();
    TestChatRoomListNotifier.rooms = [buildGroupChat()];
    TestUsersStore.users = [otherUser];
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpChatScreen(
    WidgetTester tester,
    ChatRoom room, {
    User? otherUser,
    MessageShareService? messageShareService,
    ForwardAttachment? initialForwardAttachment,
    TextScaler? textScaler,
    Brightness brightness = Brightness.light,
    Locale? locale,
  }) async {
    final wut = ProviderScope(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
        usersStoreProvider.overrideWith(() => TestUsersStore()),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
      child: materialAppWithLocalizations(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: ChatScreen(
              room,
              defaultUser,
              otherUser: otherUser,
              messageShareService: messageShareService,
              initialForwardAttachment: initialForwardAttachment,
            ),
          ),
        ),
        theme: ThemeData(brightness: brightness),
        locale: locale,
      ),
    );

    await tester.pumpWidget(wut);
    await tester.pump();
  }

  testWidgets('direct chat avatar tracks the current peer connection state', (
    tester,
  ) async {
    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);
    final context = tester.element(find.byType(ChatScreen));
    final container = ProviderScope.containerOf(context);
    final store = container.read(usersStoreProvider.notifier) as TestUsersStore;

    bool badgeVisible() => tester
        .widgetList<QaulAvatarBadge>(
          find.descendant(
            of: find.byType(ChatHeader),
            matching: find.byType(QaulAvatarBadge),
          ),
        )
        .any((badge) => badge.isVisible);

    expect(badgeVisible(), isFalse);
    store.setUsers([
      otherUser.copyWith(
        availableTypes: {ConnectionType.internet: const ConnectionInfo()},
      ),
    ]);
    await tester.pump();
    expect(badgeVisible(), isTrue);
    store.setUsers([otherUser.copyWith(availableTypes: {})]);
    await tester.pump();
    expect(badgeVisible(), isFalse);
  });

  void expectSingleLineFileName(WidgetTester tester, String name) {
    final finder = find.byWidgetPredicate(
      (widget) => widget is Text && widget.semanticsLabel == name,
    );
    expect(finder, findsOneWidget);
    final text = tester.widget<Text>(finder);
    expect(text.maxLines, 1);
    expect(text.data, endsWith('.pdf'));
    if (name.length >= 120) {
      expect(text.data, contains('…'));
    } else {
      expect(text.data, name);
    }
    final context = tester.element(finder);
    final painter = TextPainter(
      text: TextSpan(text: text.data, style: text.style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    expect(painter.computeLineMetrics(), hasLength(1));
    expect(
      painter.width,
      lessThanOrEqualTo(tester.getSize(finder).width + 0.01),
    );
    painter.dispose();
    expect(tester.takeException(), isNull);
  }

  for (final name in ['a.pdf', '${'a' * 116}.pdf']) {
    for (final width in [390.0, 1280.0]) {
      testWidgets(
        'file preview fits file name (${name.length} characters, $width)',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final directory = Directory.systemTemp.createTempSync(
            'qaul-filename-test-',
          );
          final file = File('${directory.path}/attachment.pdf')
            ..writeAsStringSync('file');
          addTearDown(() => directory.deleteSync(recursive: true));
          await pumpChatScreen(
            tester,
            buildDirectChat(),
            otherUser: otherUser,
            initialForwardAttachment: ForwardAttachment(
              path: file.path,
              name: name,
            ),
          );
          await tester.pumpAndSettle();
          expectSingleLineFileName(tester, name);
          expect(
            find.byKey(const ValueKey('chat-footer-preview')),
            findsOneWidget,
          );
          expect(find.byType(BottomSheet), findsNothing);
        },
      );
    }

    for (final scale in [1.0]) {
      testWidgets(
        'file bubble fits file name (${name.length} characters, ${scale}x)',
        (tester) async {
          await tester.pumpWidget(
            materialAppWithLocalizations(
              MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Center(
                  child: SizedBox(
                    width: scale == 1 ? 272 : 392,
                    child: FileMessageWidget(
                      message: types.FileMessage(
                        id: 'test-file',
                        author: types.User(id: otherUser.idBase58),
                        name: name,
                        uri: '/unused.pdf',
                        size: 10,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          expectSingleLineFileName(tester, name);
        },
      );
    }
  }

  testWidgets('sends a forwarded file from the main chat composer', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('qaul-file-preview-');
    final file = File('${directory.path}/attachment.pdf')
      ..writeAsStringSync('file');
    addTearDown(() => directory.deleteSync(recursive: true));

    await pumpChatScreen(
      tester,
      buildDirectChat(),
      otherUser: otherUser,
      initialForwardAttachment: ForwardAttachment(
        path: file.path,
        name: 'attachment.pdf',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('chat-footer-preview')), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    await tester.tap(find.byKey(const ValueKey('chat-footer-send')));
    await tester.pump();

    expect(StubLibqaulWorker.sentFiles, [
      (path: file.path, description: ''),
    ]);
    expect(find.byKey(const ValueKey('chat-footer-preview')), findsNothing);
  });

  for (final narrow in [false, true]) {
    testWidgets('file overview truncates without overflow (narrow: $narrow)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const filename = 'A very long document name that will not fit.pdf';
      TestChatRoomListNotifier.rooms = [
        buildGroupChat().copyWith(
          lastMessagePreview: const FileShareContent(
            historyIndex: 0,
            fileId: 'file',
            fileName: filename,
            size: 1024,
            description: '',
          ),
        ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            defaultUserProvider.overrideWith((_) => defaultUser),
            chatNotificationControllerProvider.overrideWithValue(
              NullChatNotificationController(),
            ),
            chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
            usersStoreProvider.overrideWith(TestUsersStore.new),
            qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
          ],
          child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
        ),
      );
      await tester.pump();
      if (narrow) {
        await tester.drag(
          find.byKey(const ValueKey('chat-sidebar-resize-handle')),
          const Offset(-1000, 0),
        );
        await tester.pump();
      }
      final preview = find.byWidgetPredicate(
        (widget) =>
            widget is Text && (widget.data?.startsWith(filename) ?? false),
      );
      expect(preview, findsOneWidget);
      final text = tester.widget<Text>(preview);
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(
        tester.getSize(find.byKey(const ValueKey('chat-list-sidebar'))).width,
        narrow ? 240 : 300,
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: preview, matching: find.byType(RichText)).first,
      );
      expect(paragraph.didExceedMaxLines, isTrue);
      expect(tester.getSize(preview).width, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop chat sidebar resizes within window bounds', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
          chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
          usersStoreProvider.overrideWith(TestUsersStore.new),
          qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
        ],
        child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
      ),
    );
    await tester.pump();

    final sidebar = find.byKey(const ValueKey('chat-list-sidebar'));
    final handle = find.byKey(const ValueKey('chat-sidebar-resize-handle'));
    expect(tester.getSize(sidebar).width, 300);
    await tester.drag(handle, const Offset(1000, 0));
    await tester.pump();
    expect(tester.getSize(sidebar).width, 600);
    await tester.drag(handle, const Offset(-1000, 0));
    await tester.pump();
    expect(tester.getSize(sidebar).width, 240);
  });

  testWidgets('desktop split view at 2.5x has no overflow', (tester) async {
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final room = buildDirectChat(
      messages: [
        textMessage(
          id: 'split-message',
          sender: otherUser,
          text: 'Desktop message',
        ),
      ],
    );
    TestChatRoomListNotifier.rooms = [room, buildGroupChat()];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
          chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
          usersStoreProvider.overrideWith(TestUsersStore.new),
          qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
        ],
        child: materialAppWithLocalizations(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const QaulTextScaler(
                  systemTextScaler: TextScaler.noScaling,
                  zoom: 2.5,
                ),
              ),
              child: BaseTab.chat(key: chatKey),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text(otherUser.name));
    await tester.pump();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 600.0, 1200.0]) {
    for (final isGroup in [false, true]) {
      testWidgets('chat at 2.5x has no overflow ($width, group: $isGroup)', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final messages = [
          textMessage(
            id: 'outgoing',
            sender: defaultUser,
            text: 'A long outgoing message that wraps across lines',
          ),
          textMessage(
            id: 'incoming',
            sender: otherUser,
            text: 'A long incoming message that wraps across lines',
          ),
        ];
        final room = isGroup
            ? buildGroupChat(messages: messages)
            : buildDirectChat(messages: messages);
        TestChatRoomListNotifier.rooms = [room];
        await pumpChatScreen(
          tester,
          room,
          otherUser: isGroup ? null : otherUser,
          textScaler: const QaulTextScaler(
            systemTextScaler: TextScaler.noScaling,
            zoom: 2.5,
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);
        final field = find.descendant(
          of: find.byType(ChatFooter),
          matching: find.byType(TextField),
        );
        expect(MediaQuery.textScalerOf(tester.element(field)).scale(17), 42.5);
        await tester.enterText(
          field,
          List.filled(10, 'Long draft message').join('\n'),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final zoom in [1.0, 2.5]) {
    for (final isGroup in [false, true]) {
      testWidgets('chat header paints over the list without covering it '
          '(zoom: $zoom, group: $isGroup)', (tester) async {
        tester.view.physicalSize = const Size(390, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final messages = [
          textMessage(id: 'incoming', sender: otherUser, text: 'Hello'),
        ];
        final room = isGroup
            ? buildGroupChat(messages: messages)
            : buildDirectChat(messages: messages);
        TestChatRoomListNotifier.rooms = [room];
        await pumpChatScreen(
          tester,
          room,
          otherUser: isGroup ? null : otherUser,
          textScaler: QaulTextScaler(
            systemTextScaler: TextScaler.noScaling,
            zoom: zoom,
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);

        final header = find.byType(ChatHeader);
        final list = find.byType(chat_ui.Chat);
        expect(
          tester.getRect(header).bottom,
          lessThanOrEqualTo(tester.getRect(list).top),
        );

        // The header must be painted after (on top of) the list so its
        // shadow falls over the messages.
        final flex = tester.renderObject<RenderFlex>(
          find.ancestor(of: header, matching: find.byType(Column)).first,
        );
        RenderObject? node = tester.renderObject(header);
        while (node != null && node.parent != flex) {
          node = node.parent;
        }
        expect(node, same(flex.lastChild));
      });
    }
  }

  testWidgets('direct chat renders ChatHeader and opens peer details', (
    tester,
  ) async {
    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    expect(find.byType(ChatHeader), findsOneWidget);
    expect(find.byType(ChatFooter), findsOneWidget);
    expect(find.text(otherUser.name), findsOneWidget);
    expect(find.text('Private message'), findsOneWidget);
    expect(
      find.byTooltip('Record audio message'),
      Platform.isLinux ? findsNothing : findsOneWidget,
    );
    expect(find.byTooltip('Send File'), findsWidgets);
    expect(find.byTooltip('Back'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('chat-footer-more')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('attachment')), findsOneWidget);
    expect(find.byKey(const ValueKey('emoji')), findsNothing);
    expect(find.byKey(const ValueKey('location')), findsNothing);

    final avatarTapTarget = find.descendant(
      of: find.byType(ChatHeader),
      matching: find.byType(InkResponse),
    );
    expect(avatarTapTarget, findsOneWidget);

    await tester.tap(avatarTapTarget);
    await tester.pumpAndSettle();

    expect(find.byType(UserDetailsScreen), findsOneWidget);
  });

  testWidgets('chat list shows a loader until its first page resolves', (
    tester,
  ) async {
    final wut = ProviderScope(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
      child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
    );

    await tester.pumpWidget(wut);

    expect(find.byType(QaulLoadingIndicator), findsOneWidget);
    expect(find.text('No chat rooms yet'), findsNothing);

    await tester.pump();
    await tester.pump();

    expect(find.byType(QaulLoadingIndicator), findsNothing);
    expect(find.text('No chat rooms yet'), findsOneWidget);
  });

  testWidgets('date dividers keep a 12px gap around day changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const dayOneText = 'Message on the first day';
    const dayTwoText = 'Message on the second day';
    const sameDayFollowUpText = 'Message after the date divider';
    final dayOne = DateTime(2026, 1, 10, 12);
    final dayTwo = DateTime(2026, 1, 11, 12);

    for (final brightness in Brightness.values) {
      for (final secondSender in [defaultUser, otherUser]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        final firstMessage = textMessage(
          id: 'day-one-${brightness.name}-${secondSender.idBase58}',
          sender: defaultUser,
          text: dayOneText,
          sentAt: dayOne,
        );
        final secondMessage = textMessage(
          id: 'day-two-${brightness.name}-${secondSender.idBase58}',
          sender: secondSender,
          text: dayTwoText,
          sentAt: dayTwo,
        );
        final sameDayFollowUp = textMessage(
          id: 'same-day-follow-up-${brightness.name}-${secondSender.idBase58}',
          sender: secondSender,
          text: sameDayFollowUpText,
          sentAt: dayTwo.add(const Duration(seconds: 30)),
        );
        await pumpChatScreen(
          tester,
          buildDirectChat(
            messages: [firstMessage, secondMessage, sameDayFollowUp],
          ),
          otherUser: otherUser,
          brightness: brightness,
        );
        await tester.pump();

        final firstBubble = find.byWidgetPredicate(
          (widget) =>
              widget is QaulChatBubble && widget.message.content == dayOneText,
        );
        final secondBubble = find.byWidgetPredicate(
          (widget) =>
              widget is QaulChatBubble && widget.message.content == dayTwoText,
        );
        final sameDayFollowUpBubble = find.byWidgetPredicate(
          (widget) =>
              widget is QaulChatBubble &&
              widget.message.content == sameDayFollowUpText,
        );
        final dayOneHeader = find.text('Saturday, January 10, 2026');
        final dayTwoHeader = find.text('Sunday, January 11, 2026');

        expect(firstBubble, findsOneWidget);
        expect(secondBubble, findsOneWidget);
        expect(sameDayFollowUpBubble, findsOneWidget);
        expect(dayOneHeader, findsOneWidget);
        expect(dayTwoHeader, findsOneWidget);

        final firstBubbleRect = tester.getRect(firstBubble);
        final dayOneHeaderRect = tester.getRect(dayOneHeader);
        final dayTwoHeaderRect = tester.getRect(dayTwoHeader);
        final secondBubbleRect = tester.getRect(secondBubble);
        final sameDayFollowUpBubbleRect = tester.getRect(sameDayFollowUpBubble);

        expect(firstBubbleRect.top - dayOneHeaderRect.bottom, closeTo(12, 1));
        expect(dayTwoHeaderRect.top - firstBubbleRect.bottom, closeTo(12, 1));
        expect(secondBubbleRect.top - dayTwoHeaderRect.bottom, closeTo(12, 1));
        expect(
          sameDayFollowUpBubbleRect.top - secondBubbleRect.bottom,
          closeTo(kChatBubbleLinkedGap, 1),
        );

        final dateHeaderText = tester.widget<Text>(dayTwoHeader);
        expect(
          dateHeaderText.style?.color,
          brightness == Brightness.dark ? Colors.white : Colors.black,
        );
      }
    }
  });

  testWidgets('desktop room switches replace the chat list without animation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final firstRoom = buildDirectChat(
      messages: [
        textMessage(id: 'first-message', sender: otherUser, text: 'First'),
      ],
    );
    final secondRoom = buildGroupChat(
      messages: [
        textMessage(id: 'second-message', sender: otherUser, text: 'Second'),
      ],
    );
    TestChatRoomListNotifier.rooms = [firstRoom, secondRoom];

    await pumpChatScreen(tester, firstRoom, otherUser: otherUser);
    await tester.pump();

    final firstChatElement = tester.element(find.byType(chat_ui.Chat));
    final container = ProviderScope.containerOf(firstChatElement);
    container.read(currentOpenChatRoom.notifier).state = secondRoom;
    await tester.pump();

    final chatList = find.byKey(
      ValueKey('chat-list-${secondRoom.idBase58}-loaded'),
    );
    expect(chatList, findsOneWidget);
    expect(tester.element(chatList), isNot(same(firstChatElement)));

    final transitionFinder = find.descendant(
      of: chatList,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is SizeTransition && widget.sizeFactor.isAnimating ||
            widget is FadeTransition && widget.opacity.isAnimating,
      ),
    );
    const frameTimes = [
      0,
      16,
      50,
      100,
      150,
      200,
      250,
      300,
      350,
      400,
      500,
      600,
      700,
    ];
    var previousTime = 0;
    for (final time in frameTimes) {
      await tester.pump(Duration(milliseconds: time - previousTime));
      expect(transitionFinder, findsNothing);
      previousTime = time;
    }
  });

  testWidgets('first room load shows a loader without animating messages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final room = buildDirectChat(messages: null);
    TestChatRoomListNotifier.rooms = [room];

    await pumpChatScreen(tester, room, otherUser: otherUser);
    await tester.pump();

    final loadingChatList = find.byKey(
      ValueKey('chat-list-${room.idBase58}-loading'),
    );
    expect(loadingChatList, findsOneWidget);
    expect(find.byType(QaulLoadingIndicator), findsOneWidget);
    expect(find.text('No messages yet'), findsNothing);

    final loadingChatElement = tester.element(loadingChatList);
    final loadedRoom = room.copyWith(
      messages: [
        textMessage(id: 'loaded-message', sender: otherUser, text: 'Loaded'),
      ],
    );
    ProviderScope.containerOf(
      loadingChatElement,
    ).read(currentOpenChatRoom.notifier).state = loadedRoom;
    await tester.pump();

    final loadedChatList = find.byKey(
      ValueKey('chat-list-${room.idBase58}-loaded'),
    );
    expect(loadedChatList, findsOneWidget);
    expect(tester.element(loadedChatList), isNot(same(loadingChatElement)));
    expect(find.byType(QaulLoadingIndicator), findsNothing);
    expect(find.text('Loaded', findRichText: true), findsOneWidget);

    final transitionFinder = find.descendant(
      of: loadedChatList,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is SizeTransition && widget.sizeFactor.isAnimating ||
            widget is FadeTransition && widget.opacity.isAnimating,
      ),
    );
    const frameTimes = [
      0,
      16,
      50,
      100,
      150,
      200,
      250,
      300,
      350,
      400,
      500,
      600,
      700,
    ];
    var previousTime = 0;
    for (final time in frameTimes) {
      await tester.pump(Duration(milliseconds: time - previousTime));
      expect(transitionFinder, findsNothing);
      previousTime = time;
    }
  });

  testWidgets('group chat renders ChatHeader with menu', (tester) async {
    await pumpChatScreen(tester, buildGroupChat());

    expect(find.byType(ChatHeader), findsOneWidget);
    expect(find.text('Group Chat'), findsOneWidget);
    expect(find.text('2 members'), findsOneWidget);
    expect(find.text('Group chat message'), findsOneWidget);
    expect(find.byType(QaulHeaderMoreGlyph), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
  });

  testWidgets('chat footer sends typed text and clears draft', (tester) async {
    await pumpChatScreen(tester, buildGroupChat());

    await tester.enterText(find.byType(TextField), 'hello footer');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(StubLibqaulWorker.sentTexts, ['hello footer']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
  });

  testWidgets('chat footer sends on Enter and breaks line on Shift+Enter', (
    tester,
  ) async {
    await pumpChatScreen(tester, buildGroupChat());

    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.enterText(field, 'first line');
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pump();

    expect(StubLibqaulWorker.sentTexts, isEmpty);
    expect(tester.widget<TextField>(field).controller!.text, 'first line\n');

    await tester.enterText(field, 'first line\nsecond line');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(StubLibqaulWorker.sentTexts, ['first line\nsecond line']);
    expect(tester.widget<TextField>(field).controller!.text, '');
  });

  testWidgets('chat footer prevents empty sends', (tester) async {
    await pumpChatScreen(tester, buildGroupChat());

    expect(find.byTooltip('Send'), findsNothing);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();

    expect(find.byTooltip('Send'), findsNothing);
    expect(StubLibqaulWorker.sentTexts, isEmpty);
  });

  testWidgets('group chat suggests and inserts a mentioned member', (
    tester,
  ) async {
    await pumpChatScreen(tester, buildGroupChat());

    final field = find.byType(TextField);
    await tester.enterText(field, '@oth');
    await tester.pump();

    expect(
      find.byKey(ValueKey('chat-mention-suggestion-${otherUser.idBase58}')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('chat-mention-suggestion-all')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(ValueKey('chat-mention-suggestion-${otherUser.idBase58}')),
    );
    await tester.pump();

    expect(tester.widget<TextField>(field).controller!.text, '@otherUser ');
    expect(
      find.byKey(ValueKey('chat-mention-suggestion-${otherUser.idBase58}')),
      findsNothing,
    );

    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(StubLibqaulWorker.sentTexts, ['@otherUser']);
  });

  testWidgets('direct chat does not open mention suggestions', (tester) async {
    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    await tester.enterText(find.byType(TextField), '@all');
    await tester.pump();

    expect(
      find.byKey(ValueKey('chat-mention-suggestion-${otherUser.idBase58}')),
      findsNothing,
    );
  });

  testWidgets('copies a text message from the long-press menu', (tester) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final targetMessage = Message(
      senderId: otherUser.id,
      messageId: Uint8List.fromList('copy-target'.codeUnits),
      content: TextMessageContent('Text to copy'),
      index: 1,
      sentAt: DateTime(2000),
      receivedAt: DateTime(2000),
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [targetMessage]),
      otherUser: otherUser,
    );

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    final bubbleRect = tester.getRect(bubble);
    chat.onMessageLongPress!(tester.element(bubble), chat.messages.single);
    await tester.pumpAndSettle();

    final contextMenu = find.byType(ChatMessageContextMenu);
    expect(contextMenu, findsOneWidget);
    final contextMenuRect = tester.getRect(contextMenu);
    final overlayRect = tester.getRect(find.byType(Overlay));
    const menuGap = 6.0;
    const menuViewportPadding = 16.0;
    final minimumLeft = overlayRect.left + menuViewportPadding;
    final maximumLeft =
        overlayRect.right - contextMenuRect.width - menuViewportPadding;
    final shouldAlignRight = bubbleRect.center.dx >= overlayRect.center.dx;
    final preferredLeft = shouldAlignRight
        ? bubbleRect.right - contextMenuRect.width
        : bubbleRect.left;
    final expectedMenuLeft = preferredLeft.clamp(minimumLeft, maximumLeft);
    final minimumTop = overlayRect.top + menuViewportPadding;
    final maximumTop =
        overlayRect.bottom - contextMenuRect.height - menuViewportPadding;
    final belowMessage = bubbleRect.bottom + menuGap;
    final preferredTop = belowMessage <= maximumTop
        ? belowMessage
        : bubbleRect.top - contextMenuRect.height - menuGap;
    final expectedMenuTop = preferredTop.clamp(minimumTop, maximumTop);
    expect(contextMenuRect.left, closeTo(expectedMenuLeft, 0.01));
    expect(contextMenuRect.top, closeTo(expectedMenuTop, 0.01));

    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(copiedText, 'Text to copy');
    expect(find.text('Message Copied'), findsOneWidget);
    final feedbackSize = tester.getSize(
      find.byKey(const ValueKey('copy-feedback-toast')),
    );
    expect(feedbackSize.width, greaterThanOrEqualTo(140));
    expect(feedbackSize.height, greaterThanOrEqualTo(52));
    final feedbackOverlayRect = tester.getRect(find.byType(Overlay));
    final toastRect = tester.getRect(
      find.byKey(const ValueKey('copy-feedback-toast')),
    );
    const feedbackWidth = 140.0;
    const feedbackHeight = 52.0;
    const viewportPadding = 16.0;
    final expectedLeft =
        (bubbleRect.right - feedbackOverlayRect.left - feedbackWidth).clamp(
          viewportPadding,
          feedbackOverlayRect.width - feedbackWidth - viewportPadding,
        );
    final expectedTop =
        (bubbleRect.top -
                feedbackOverlayRect.top +
                (bubbleRect.height - feedbackHeight) / 2)
            .clamp(
              viewportPadding,
              feedbackOverlayRect.height - feedbackHeight - viewportPadding,
            );
    expect(
      toastRect.left,
      closeTo(feedbackOverlayRect.left + expectedLeft, 0.01),
    );
    expect(toastRect.top, closeTo(feedbackOverlayRect.top + expectedTop, 0.01));

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester
          .widget<FadeTransition>(
            find.byKey(const ValueKey('copy-feedback-fade')),
          )
          .opacity
          .value,
      lessThan(1),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('copy-feedback-toast')), findsNothing);
  });

  testWidgets(
    'received message context menus open on the left in group chats',
    (tester) async {
      final message = textMessage(
        id: 'received-group-menu',
        sender: otherUser,
        text: 'Received group message',
      );
      await pumpChatScreen(tester, buildGroupChat(messages: [message]));

      final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
      await tester.longPress(bubble);
      await tester.pumpAndSettle();

      final overlayRect = tester.getRect(find.byType(Overlay));
      final menuRect = tester.getRect(find.byType(ChatMessageContextMenu));
      expect(menuRect.center.dx, lessThan(overlayRect.center.dx));
    },
  );

  testWidgets('sent message context menus open on the right in direct chats', (
    tester,
  ) async {
    final message = textMessage(
      id: 'sent-direct-menu',
      sender: defaultUser,
      text: 'Sent direct message',
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [message]),
      otherUser: otherUser,
    );

    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    await tester.longPress(bubble);
    await tester.pumpAndSettle();

    final overlayRect = tester.getRect(find.byType(Overlay));
    final menuRect = tester.getRect(find.byType(ChatMessageContextMenu));
    final bubbleRect = tester.getRect(bubble);
    expect(menuRect.center.dx, greaterThan(overlayRect.center.dx));
    final gap = menuRect.top >= bubbleRect.bottom
        ? menuRect.top - bubbleRect.bottom
        : bubbleRect.top - menuRect.bottom;
    expect(gap, closeTo(6, 0.01));
  });

  for (final isSent in [true, false]) {
    testWidgets(
      '${isSent ? 'sent' : 'received'} message context menus follow the '
      'bubble in RTL',
      (tester) async {
        final message = textMessage(
          id: 'rtl-menu',
          sender: isSent ? defaultUser : otherUser,
          text: 'RTL message',
        );
        await pumpChatScreen(
          tester,
          buildDirectChat(messages: [message]),
          otherUser: otherUser,
          locale: const Locale('ar'),
        );

        final bubble = find.byKey(QaulChatBubble.surfaceKey);
        await tester.longPress(bubble);
        await tester.pumpAndSettle();

        final menu = find.byType(ChatMessageContextMenu);
        expect(Directionality.of(tester.element(menu)), TextDirection.rtl);
        final bubbleRect = tester.getRect(bubble);
        final menuRect = tester.getRect(menu);
        // The conversation mirrors in RTL: sent bubbles sit on the left,
        // received ones on the right. The menu keeps the page margin from the
        // screen edge, as the bubbles do, so it lines up with them.
        if (isSent) {
          expect(menuRect.left, closeTo(bubbleRect.left, 0.5));
        } else {
          expect(menuRect.right, closeTo(bubbleRect.right, 0.5));
        }
      },
    );
  }

  testWidgets('shares a text message from the long-press menu', (tester) async {
    final messageShareService = FakeMessageShareService();
    final targetMessage = Message(
      senderId: otherUser.id,
      messageId: Uint8List.fromList('share-target'.codeUnits),
      content: TextMessageContent('Text to share'),
      index: 1,
      sentAt: DateTime(2000),
      receivedAt: DateTime(2000),
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [targetMessage]),
      otherUser: otherUser,
      messageShareService: messageShareService,
    );

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    final bubbleRect = tester.getRect(bubble);
    chat.onMessageLongPress!(tester.element(bubble), chat.messages.single);
    await tester.pumpAndSettle();

    if (isDesktop) {
      expect(find.text('Share'), findsNothing);
      return;
    }

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();

    expect(messageShareService.sharedText, 'Text to share');
    expect(messageShareService.sharePositionOrigin, isNotNull);
    final origin = messageShareService.sharePositionOrigin!;
    final overlayRect = tester.getRect(find.byType(Overlay));
    expect(origin.left, closeTo(bubbleRect.left - overlayRect.left, 0.01));
    expect(origin.top, closeTo(bubbleRect.top - overlayRect.top, 0.01));
    expect(origin.width, closeTo(bubbleRect.width, 0.01));
    expect(origin.height, closeTo(bubbleRect.height, 0.01));
  });

  testWidgets('clips the share origin of a message taller than the screen', (
    tester,
  ) async {
    final messageShareService = FakeMessageShareService();
    final targetMessage = Message(
      senderId: otherUser.id,
      messageId: Uint8List.fromList('tall-share-target'.codeUnits),
      content: TextMessageContent(List.filled(200, 'Long line').join('\n')),
      index: 1,
      sentAt: DateTime(2000),
      receivedAt: DateTime(2000),
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [targetMessage]),
      otherUser: otherUser,
      messageShareService: messageShareService,
    );

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    final overlayRect = tester.getRect(find.byType(Overlay));
    expect(tester.getRect(bubble).height, greaterThan(overlayRect.height));
    chat.onMessageLongPress!(tester.element(bubble), chat.messages.single);
    await tester.pumpAndSettle();

    if (isDesktop) {
      expect(find.text('Share'), findsNothing);
      return;
    }

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();

    final origin = messageShareService.sharePositionOrigin!;
    final overlayBounds = Offset.zero & overlayRect.size;
    expect(origin.isEmpty, isFalse);
    expect(overlayBounds.intersect(origin), origin);
  });

  testWidgets('clears copied feedback when the active room changes', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final targetMessage = textMessage(
      id: 'copy-room-change-target',
      sender: otherUser,
      text: 'Text to copy',
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [targetMessage]),
      otherUser: otherUser,
    );

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byKey(const ValueKey('chat-bubble-surface'))),
      chat.messages.single,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('copy-feedback-toast')), findsOneWidget);

    ProviderScope.containerOf(
      tester.element(find.byType(chat_ui.Chat)),
    ).read(currentOpenChatRoom.notifier).state = buildGroupChat();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('copy-feedback-toast')), findsNothing);
  });

  testWidgets('disabled room blocks chat footer sending', (tester) async {
    await pumpChatScreen(
      tester,
      buildGroupChat(status: ChatRoomStatus.inviteAccepted),
    );

    expect(
      find.text(
        'Please wait for the admin to confirm your acceptance to send messages',
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'blocked');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(StubLibqaulWorker.sentTexts, isEmpty);
  });

  testWidgets('disabled room ignores pointers on the chat footer', (
    tester,
  ) async {
    await pumpChatScreen(
      tester,
      buildGroupChat(status: ChatRoomStatus.deactivated),
    );

    final field = find.byType(TextField);
    await tester.tap(field, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(field).focusNode?.hasFocus, isNot(isTrue));
  });

  testWidgets('group header menu opens group settings', (tester) async {
    await pumpChatScreen(tester, buildGroupChat());

    await tester.tap(find.byType(QaulHeaderMoreGlyph));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Group Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Members'), findsOneWidget);
  });

  types.TextMessage forwardTargetMessage() => types.TextMessage(
    id: 'forward-target',
    author: types.User(id: otherUser.idBase58, firstName: otherUser.name),
    text: 'forward this text',
  );

  BoxBorder? bubbleBorder(WidgetTester tester) {
    final decoration =
        tester
                .widget<DecoratedBox>(
                  find.byKey(const ValueKey('chat-bubble-surface')),
                )
                .decoration
            as BoxDecoration;
    return decoration.border;
  }

  User testUser(
    String name, {
    String? id,
    ConnectionStatus status = ConnectionStatus.offline,
    Uint8List? conversationId,
  }) {
    return User(
      name: name,
      id: Uint8List.fromList((id ?? name).codeUnits),
      status: status,
      conversationId: conversationId,
    );
  }

  ChatRoom directRoomWith(User user, {DateTime? lastMessageTime}) {
    return ChatRoom(
      name: user.name,
      conversationId:
          user.conversationId ??
          Uint8List.fromList('${user.name}-conversation'.codeUnits),
      lastMessageTime: lastMessageTime,
      members: [
        ChatRoomUser(defaultUser, joinedAt: DateTime(2000)),
        ChatRoomUser(user, joinedAt: DateTime(2000)),
      ],
    );
  }

  testWidgets(
    'text message long press opens context menu with forward enabled',
    (tester) async {
      await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

      final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
      chat.onMessageLongPress!(
        tester.element(find.byType(chat_ui.Chat)),
        forwardTargetMessage(),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ChatMessageContextMenu), findsOneWidget);
      expect(find.text('Forward'), findsOneWidget);
      expect(find.text('Share'), isDesktop ? findsNothing : findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Reply'), findsNothing);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Info'), findsNothing);
      expect(find.text('Delete'), findsNothing);
    },
  );

  testWidgets('holding a bubble insets it and fades in the selection outline', (
    tester,
  ) async {
    final message = textMessage(
      id: 'hold-to-select',
      sender: otherUser,
      text: 'hold me',
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [message]),
      otherUser: otherUser,
    );

    var hapticCount = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') hapticCount++;
          return null;
        });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    final gesture = await tester.startGesture(tester.getCenter(bubble));

    await tester.pump(const Duration(milliseconds: 199));
    expect(bubbleBorder(tester), isNull);
    expect(find.byType(ChatMessageContextMenu), findsNothing);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    final fadingBorder = bubbleBorder(tester)! as Border;
    // Half way through the fade: the light-mode outline is black at 30%.
    expect(fadingBorder.top.color.a, closeTo(0.15, 0.01));
    expect(find.byType(ChatMessageContextMenu), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ChatMessageContextMenu), findsOneWidget);
    expect(hapticCount, 1);
    debugDefaultTargetPlatformOverride = null;

    expect(bubbleBorder(tester), isNotNull);

    final menuShadow = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(ChatMessageContextMenu),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              (widget.decoration as BoxDecoration?)?.boxShadow?.isNotEmpty ==
                  true,
        ),
      ),
    );
    final shadow = (menuShadow.decoration as BoxDecoration).boxShadow!.single;
    expect(shadow.offset, const Offset(4, 4));

    await tester.pump(const Duration(milliseconds: 200));

    await gesture.up();
    await tester.pump();
    expect(find.byType(ChatMessageContextMenu), findsOneWidget);
    expect(bubbleBorder(tester), isNotNull);
  });

  testWidgets('releasing before selection clears the selection feedback', (
    tester,
  ) async {
    final message = textMessage(
      id: 'release-before-select',
      sender: otherUser,
      text: 'release me',
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [message]),
      otherUser: otherUser,
    );

    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    final gesture = await tester.startGesture(tester.getCenter(bubble));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 100));
    expect(bubbleBorder(tester), isNotNull);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(bubbleBorder(tester), isNull);
    expect(find.byType(ChatMessageContextMenu), findsNothing);
  });

  testWidgets('right-click opens the context menu immediately', (tester) async {
    final message = textMessage(
      id: 'right-click-select',
      sender: otherUser,
      text: 'right click me',
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [message]),
      otherUser: otherUser,
    );

    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    final gesture = await tester.startGesture(
      tester.getCenter(bubble),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();

    expect(find.byType(ChatMessageContextMenu), findsOneWidget);
    expect(find.text('Share'), isDesktop ? findsNothing : findsOneWidget);
    await gesture.up();
  });

  testWidgets('message info shows sender, status, dates and message ID', (
    tester,
  ) async {
    final message = Message(
      senderId: otherUser.id,
      messageId: Uint8List.fromList('message-info'.codeUnits),
      content: TextMessageContent('Show information about me'),
      index: 1,
      status: MessageState.confirmed,
      sentAt: DateTime(2026, 10, 2, 12, 30),
      receivedAt: DateTime(2026, 10, 2, 12, 31),
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [message]),
      otherUser: otherUser,
    );

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    final bubble = find.byKey(const ValueKey('chat-bubble-surface'));
    chat.onMessageLongPress!(tester.element(bubble), chat.messages.single);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Info'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('message-info-sheet')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('message-info-sheet'))).height,
      closeTo(tester.getSize(find.byType(Overlay)).height * 0.5, 0.01),
    );
    expect(find.text('Info'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('message-info-sheet')),
        matching: find.text(otherUser.name),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('message-info-status')), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text(message.messageIdBase58), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('close-message-info')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('message-info-sheet')), findsNothing);
  });

  for (final action in ['Share', 'Save']) {
  testWidgets('${action == 'Share' ? 'shares' : 'saves'} attachments from '
      'the long-press menu', (tester) async {
    final messageShareService = FakeMessageShareService();
    await pumpChatScreen(
      tester,
      buildDirectChat(),
      otherUser: otherUser,
      messageShareService: messageShareService,
    );

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    final attachmentMessages = <types.Message>[
      types.FileMessage(
        id: 'file',
        author: types.User(id: otherUser.idBase58),
        name: 'document.pdf',
        size: 1,
        uri: '/tmp/document.pdf',
      ),
      types.ImageMessage(
        id: 'image',
        author: types.User(id: otherUser.idBase58),
        name: 'photo.jpg',
        size: 1,
        uri: '/tmp/photo.jpg',
      ),
      types.AudioMessage(
        id: 'audio',
        author: types.User(id: otherUser.idBase58),
        duration: Duration.zero,
        name: 'recording.mp3',
        size: 1,
        uri: '/tmp/recording.mp3',
      ),
      types.VideoMessage(
        id: 'video',
        author: types.User(id: otherUser.idBase58),
        name: 'clip.mp4',
        size: 1,
        uri: '/tmp/clip.mp4',
      ),
    ];

    if (isDesktop) {
      chat.onMessageLongPress!(
        tester.element(find.byType(chat_ui.Chat)),
        attachmentMessages.first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Share'), findsNothing);
      return;
    }

    for (final message in attachmentMessages) {
      chat.onMessageLongPress!(
        tester.element(find.byType(chat_ui.Chat)),
        message,
      );
      await tester.pumpAndSettle();

      expect(find.byType(ChatMessageContextMenu), findsOneWidget);
      expect(find.text('Forward'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Reply'), findsNothing);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Info'), findsNothing);
      expect(find.text('Delete'), findsNothing);

      final labels = ['Forward', 'Save', 'Share', 'Copy'];
      for (var index = 1; index < labels.length; index++) {
        expect(
          tester.getTopLeft(find.text(labels[index])).dy,
          greaterThan(tester.getTopLeft(find.text(labels[index - 1])).dy),
        );
      }

      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    expect(
      action == 'Share'
          ? messageShareService.sharedFiles
          : messageShareService.savedFiles,
      [
      (name: 'document.pdf', path: '/tmp/document.pdf'),
      (name: 'photo.jpg', path: '/tmp/photo.jpg'),
      (name: 'recording.mp3', path: '/tmp/recording.mp3'),
      (name: 'clip.mp4', path: '/tmp/clip.mp4'),
    ]);
  });
  }

  Future<void> saveAttachment(
    WidgetTester tester,
    FakeMessageShareService messageShareService, {
    Map<String, dynamic>? metadata,
  }) async {
    await pumpChatScreen(
      tester,
      buildDirectChat(),
      otherUser: otherUser,
      messageShareService: messageShareService,
    );
    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      types.FileMessage(
        id: 'file',
        author: types.User(id: otherUser.idBase58),
        name: 'document.pdf',
        size: 1,
        uri: '/tmp/document.pdf',
        metadata: metadata,
      ),
    );
    await tester.pumpAndSettle();
    if (find.text('Save').evaluate().isEmpty) return;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('confirms a saved attachment', (tester) async {
    await saveAttachment(tester, FakeMessageShareService());
    expect(find.text('Attachment saved'), findsOneWidget);
  });

  testWidgets('stays quiet when the system export dialog takes over', (
    tester,
  ) async {
    final service = FakeMessageShareService()
      ..saveOutcome = AttachmentSaveOutcome.handedToSystem;
    await saveAttachment(tester, service);
    expect(service.savedFiles, hasLength(1));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('reports an attachment that could not be saved', (tester) async {
    final service = FakeMessageShareService()
      ..saveError = PlatformException(code: 'save_failed');
    await saveAttachment(tester, service);
    expect(find.text("Couldn't save the attachment"), findsOneWidget);
  });

  testWidgets('hides Save while the attachment is still arriving', (
    tester,
  ) async {
    final service = FakeMessageShareService();
    await saveAttachment(
      tester,
      service,
      metadata: {'messageState': MessageState.receiving.toJson()},
    );
    expect(find.byType(ChatMessageContextMenu), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(service.savedFiles, isEmpty);
  });

  testWidgets('forwards an attachment from the long-press menu', (
    tester,
  ) async {
    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    final attachment = File(
      '${Directory.systemTemp.path}/qaul-forward-document.pdf',
    );
    attachment.writeAsStringSync('forward me');
    addTearDown(() {
      if (attachment.existsSync()) attachment.deleteSync();
    });

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      types.FileMessage(
        id: 'forward-file',
        author: types.User(id: otherUser.idBase58),
        name: 'document.pdf',
        size: 1,
        uri: attachment.path,
        metadata: const {'description': 'Forwarded caption'},
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Group Chat'));
    await tester.pumpAndSettle();

    expect(StubLibqaulWorker.sentFiles, isEmpty);
    expect(find.text('document.pdf'), findsOneWidget);
    expect(find.text('Forwarded caption'), findsOneWidget);
  });

  testWidgets('copies an attachment file instead of its name', (tester) async {
    final messageShareService = FakeMessageShareService();
    await pumpChatScreen(
      tester,
      buildDirectChat(),
      otherUser: otherUser,
      messageShareService: messageShareService,
    );

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      types.ImageMessage(
        id: 'copy-image',
        author: types.User(id: otherUser.idBase58),
        name: 'photo.jpg',
        size: 1,
        uri: '/tmp/photo.jpg',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(messageShareService.copiedFiles, [
      (name: 'photo.jpg', path: '/tmp/photo.jpg'),
    ]);
  });

  testWidgets('programmatic text message long press opens the context menu', (
    tester,
  ) async {
    final message = textMessage(
      id: 'selected-message',
      sender: otherUser,
      text: 'select me',
    );
    await pumpChatScreen(
      tester,
      buildDirectChat(messages: [message]),
      otherUser: otherUser,
    );

    expect(bubbleBorder(tester), isNull);

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      chat.messages.first,
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChatMessageContextMenu), findsOneWidget);
    expect(bubbleBorder(tester), isNotNull);
  });

  testWidgets('forward action opens recipient selector with users and groups', (
    tester,
  ) async {
    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      forwardTargetMessage(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();

    expect(find.text('Forward to'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('forward-user-search-toggle')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('forward-group-search-toggle')),
      findsOneWidget,
    );
    expect(find.text('Users / Contacts'), findsOneWidget);
    expect(find.text(otherUser.name), findsOneWidget);
    expect(find.text('Groups'), findsOneWidget);
    expect(find.text('Group Chat'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Users / Contacts')).dy,
      lessThan(tester.getTopLeft(find.text('Groups')).dy),
    );
  });

  testWidgets('forward selector prioritizes messaged and online users', (
    tester,
  ) async {
    final messagedUser = testUser('Messaged User');
    final onlineUser = testUser(
      'Online User',
      status: ConnectionStatus.online,
      conversationId: Uint8List.fromList('onlineConversation'.codeUnits),
    );
    final offlineUser = testUser(
      'Offline User',
      conversationId: Uint8List.fromList('offlineConversation'.codeUnits),
    );
    TestUsersStore.users = [offlineUser, onlineUser, messagedUser];
    TestChatRoomListNotifier.rooms = [
      buildGroupChat(),
      directRoomWith(messagedUser),
    ];

    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      forwardTargetMessage(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('Messaged User')).dy,
      lessThan(tester.getTopLeft(find.text('Online User')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Online User')).dy,
      lessThan(tester.getTopLeft(find.text('Offline User')).dy),
    );
  });

  testWidgets('recipient searches filter their own sections', (tester) async {
    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      forwardTargetMessage(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('forward-group-search-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('forward-group-search')),
      'group',
    );
    await tester.pumpAndSettle();

    expect(find.text('Group Chat'), findsOneWidget);
    expect(find.text(otherUser.name), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('forward-user-search-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('forward-user-search')),
      'other',
    );
    await tester.pumpAndSettle();

    expect(find.text(otherUser.name), findsOneWidget);
    expect(find.text('Group Chat'), findsOneWidget);
  });

  testWidgets('forward selector shows five most recent users and groups', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(414, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final users = List.generate(
      6,
      (index) => testUser(
        'Recent User $index',
        conversationId: Uint8List.fromList('user-$index'.codeUnits),
      ),
    );
    final groups = List.generate(
      6,
      (index) => ChatRoom(
        name: 'Recent Group $index',
        conversationId: Uint8List.fromList('group-$index'.codeUnits),
        isDirectChat: false,
        lastMessageTime: DateTime(2026, 1, index + 1),
      ),
    );
    TestUsersStore.users = users;
    TestChatRoomListNotifier.rooms = [
      ...groups,
      for (var index = 0; index < users.length; index++)
        directRoomWith(
          users[index],
          lastMessageTime: DateTime(2026, 1, index + 1),
        ),
    ];

    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      forwardTargetMessage(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();

    expect(find.text('Recent User 5'), findsOneWidget);
    expect(find.text('Recent User 1'), findsOneWidget);
    expect(find.text('Recent User 0'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Recent User 5')).dy,
      lessThan(tester.getTopLeft(find.text('Recent User 1')).dy),
    );
    expect(find.text('Recent Group 5'), findsOneWidget);
    expect(find.text('Recent Group 1'), findsOneWidget);
    expect(find.text('Recent Group 0'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Recent Group 5')).dy,
      lessThan(tester.getTopLeft(find.text('Recent Group 1')).dy),
    );
  });

  testWidgets('selecting a recipient opens chat with forwarded text draft', (
    tester,
  ) async {
    await pumpChatScreen(tester, buildDirectChat(), otherUser: otherUser);

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      forwardTargetMessage(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Group Chat'));
    await tester.pumpAndSettle();

    expect(find.text('Forward to'), findsNothing);
    expect(find.text('Group Chat'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'forward this text',
    );

    ProviderScope.containerOf(
      tester.element(find.byType(chat_ui.Chat)),
    ).read(currentOpenChatRoom.notifier).state = buildGroupChat(
      messages: [],
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'forward this text',
    );
  });

  testWidgets('mobile forward preserves the source chat when going back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(414, 736);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final room = buildDirectChat();
    final wut = ProviderScope(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
        usersStoreProvider.overrideWith(() => TestUsersStore()),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
      child: MaterialApp(
        localizationsDelegates: [
          ...AppLocalizations.localizationsDelegates,
          QaulComponentsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ChatScreen(room, defaultUser, otherUser: otherUser),
                  settings: const RouteSettings(name: '/chat'),
                ),
              );
            },
            child: const Text('Open chat'),
          ),
        ),
      ),
    );

    await tester.pumpWidget(wut);
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();

    final chat = tester.widget<chat_ui.Chat>(find.byType(chat_ui.Chat));
    chat.onMessageLongPress!(
      tester.element(find.byType(chat_ui.Chat)),
      forwardTargetMessage(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Group Chat'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen, skipOffstage: false), findsNWidgets(2));
    expect(find.text('Group Chat'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'forward this text',
    );

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text(otherUser.name), findsOneWidget);
    expect(find.text('Open chat'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Open chat'), findsOneWidget);
  });

  testWidgets('compact public profile chat returns to the public navigator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(414, 736);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final room = buildDirectChat();
    final wut = ProviderScope(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
        usersStoreProvider.overrideWith(() => TestUsersStore()),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
      child: MaterialApp(
        localizationsDelegates: [
          ...AppLocalizations.localizationsDelegates,
          QaulComponentsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (context, ref, _) => Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (publicContext) => TextButton(
                onPressed: () {
                  Navigator.of(publicContext).push(
                    MaterialPageRoute<void>(
                      builder: (profileContext) => TextButton(
                        onPressed: () {
                          Navigator.of(profileContext).pop();
                          openChat(
                            room,
                            ref: ref,
                            context: profileContext,
                            user: defaultUser,
                            otherUser: otherUser,
                          );
                        },
                        child: const Text('Start chat'),
                      ),
                    ),
                  );
                },
                child: const Text('Public home'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(wut);
    await tester.tap(find.text('Public home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start chat'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('Public home'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsNothing);
    expect(find.text('Public home'), findsOneWidget);
  });

  testWidgets('chat header close pops the mobile chat route', (tester) async {
    tester.view.physicalSize = const Size(414, 736);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final room = buildDirectChat();
    final wut = ProviderScope(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
      child: MaterialApp(
        localizationsDelegates: [
          ...AppLocalizations.localizationsDelegates,
          QaulComponentsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ChatScreen(room, defaultUser, otherUser: otherUser),
                  settings: const RouteSettings(name: '/chat'),
                ),
              );
            },
            child: const Text('Open chat'),
          ),
        ),
      ),
    );

    await tester.pumpWidget(wut);
    await tester.tap(find.text('Open chat'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ChatHeader), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatHeader), findsNothing);
    expect(find.text('Open chat'), findsOneWidget);
  });

  testWidgets('opening a chat clears that room unread count locally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late WidgetRef capturedRef;
    final wut = ProviderScope(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        chatRoomsProvider.overrideWith(TestUnreadChatRoomListNotifier.new),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
      child: materialAppWithLocalizations(
        Consumer(
          builder: (context, ref, _) {
            capturedRef = ref;
            return Builder(
              builder: (context) => TextButton(
                onPressed: () => openChat(
                  ref.read(chatRoomsProvider).single,
                  ref: ref,
                  context: context,
                  user: defaultUser,
                ),
                child: const Text('Open chat'),
              ),
            );
          },
        ),
      ),
    );

    await tester.pumpWidget(wut);
    expect(capturedRef.read(chatRoomsProvider).single.unreadCount, 3);

    await tester.tap(find.text('Open chat'));
    await tester.pump();

    expect(capturedRef.read(chatRoomsProvider).single.unreadCount, 0);
    expect(capturedRef.read(currentOpenChatRoom)!.unreadCount, 0);
  });

  testResponsiveWidgets(
    'empty state chat tab',
    (tester) async {
      final wut = ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
        ],
        child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
      );

      await tester.pumpWidget(wut);
      expect(find.byKey(chatKey), findsOneWidget);
    },
    goldenCallback: (sizeName, tester) async {
      await expectGoldenMatches(
        find.byKey(chatKey),
        '$sizeName.png',
        subPath: 'emptyState',
      );
    },
    skip: shouldSkip,
  );

  testResponsiveWidgets(
    'chat tab with group chat',
    (tester) async {
      final wut = ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
          chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
          qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
        ],
        child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
      );

      await tester.pumpWidget(wut);

      var chatRoomTileFinder = find.byType(QaulListTile);
      expect(
        chatRoomTileFinder,
        findsOneWidget,
        reason: 'one chat room available',
      );
    },
    goldenCallback: (sizeName, tester) async {
      await expectGoldenMatches(
        find.byKey(chatKey),
        '$sizeName.png',
        subPath: 'tabWithGroupTile',
      );
    },
    skip: shouldSkip,
  );

  testResponsiveWidgets(
    'opening a group chat',
    (tester) async {
      final wut = ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
          chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
          qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
        ],
        child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
      );

      await tester.pumpWidget(wut);

      var chatRoomTileFinder = find.byType(QaulListTile);
      expect(
        chatRoomTileFinder,
        findsOneWidget,
        reason: 'one chat room available',
      );

      expect(find.byType(ChatScreen), findsNothing, reason: 'no open chats');
      await tester.tap(chatRoomTileFinder);
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget, reason: 'one open chat');
    },
    goldenCallback: (sizeName, tester) async {
      await expectGoldenMatches(
        find.byType(ChatScreen),
        '$sizeName.png',
        subPath: 'openEmptyChat',
      );
    },
    skip: shouldSkip,
  );

  testResponsiveWidgets(
    'sending a message to an open group chat',
    (tester) async {
      final wut = ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
          chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
          qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
        ],
        child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
      );

      await tester.pumpWidget(wut);

      var chatRoomTileFinder = find.byType(QaulListTile);
      expect(
        chatRoomTileFinder,
        findsOneWidget,
        reason: 'one chat room available',
      );

      expect(find.byType(ChatScreen), findsNothing, reason: 'no open chats');
      await tester.tap(chatRoomTileFinder);
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget, reason: 'one open chat');

      final sendMessageButtonFinder = find.byType(SendMessageButton);

      await tester.enterText(find.byType(TextField), 'text');
      await tester.pump();

      expect(sendMessageButtonFinder, findsOneWidget);
      await tester.tap(sendMessageButtonFinder);
      await tester.pumpAndSettle();
    },
    goldenCallback: (sizeName, tester) async {
      await expectGoldenMatches(
        find.byType(ChatScreen),
        '$sizeName.png',
        subPath: 'singleMessage',
      );
    },
    skip: shouldSkip,
  );

  testResponsiveWidgets(
    'sending multiple messages to an open group chat',
    (tester) async {
      final wut = ProviderScope(
        overrides: [
          defaultUserProvider.overrideWith((_) => defaultUser),
          chatNotificationControllerProvider.overrideWithValue(
            NullChatNotificationController(),
          ),
          chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
          qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
        ],
        child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
      );

      await tester.pumpWidget(wut);

      var chatRoomTileFinder = find.byType(QaulListTile);
      expect(
        chatRoomTileFinder,
        findsOneWidget,
        reason: 'one chat room available',
      );

      expect(find.byType(ChatScreen), findsNothing, reason: 'no open chats');
      await tester.tap(chatRoomTileFinder);
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget, reason: 'one open chat');

      final sendMessageButtonFinder = find.byType(SendMessageButton);

      for (var i = 0; i < 10; i++) {
        await tester.enterText(find.byType(TextField), 'text$i');
        await tester.pump();
        await tester.tap(sendMessageButtonFinder);
        await tester.pumpAndSettle();
      }
    },
    goldenCallback: (sizeName, tester) async {
      await expectGoldenMatches(
        find.byType(ChatScreen),
        '$sizeName.png',
        subPath: 'multipleMessages',
      );
    },
    skip: shouldSkip,
  );

  testResponsiveWidgets('sending 10 messages and then close the group chat', (
    tester,
  ) async {
    final wut = ProviderScope(
      overrides: [
        defaultUserProvider.overrideWith((_) => defaultUser),
        chatNotificationControllerProvider.overrideWithValue(
          NullChatNotificationController(),
        ),
        chatRoomsProvider.overrideWith(TestChatRoomListNotifier.new),
        qaulWorkerProvider.overrideWith((ref) => StubLibqaulWorker(ref)),
      ],
      child: materialAppWithLocalizations(BaseTab.chat(key: chatKey)),
    );

    await tester.pumpWidget(wut);

    var chatRoomTileFinder = find.byType(QaulListTile);
    expect(
      chatRoomTileFinder,
      findsOneWidget,
      reason: 'one chat room available',
    );

    expect(find.byType(ChatScreen), findsNothing, reason: 'no open chats');
    await tester.tap(chatRoomTileFinder);
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget, reason: 'one open chat');

    final sendMessageButtonFinder = find.byType(SendMessageButton);

    for (var i = 0; i < 10; i++) {
      await tester.enterText(find.byType(TextField), 'text$i');
      await tester.pump();
      await tester.tap(sendMessageButtonFinder);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsNothing, reason: 'chat was closed');
  }, skip: shouldSkip);
}
