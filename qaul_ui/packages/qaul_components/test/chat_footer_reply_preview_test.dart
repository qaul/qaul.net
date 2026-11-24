import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_components/qaul_components.dart';

void main() {
  const reply = ChatFooterReplyPreviewData(
    author: 'Group member 2',
    content: 'Another answer',
  );

  Widget app({
    ChatFooterReplyPreviewData? replyPreview,
    VoidCallback? onCancelReply,
    TextEditingController? controller,
    ThemeData? theme,
  }) {
    return MaterialApp(
      theme: theme,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ChatFooter(
            placeholder: 'Private message',
            controller: controller,
            replyPreview: replyPreview,
            onCancelReply: onCancelReply,
            applyBottomSafeArea: false,
          ),
        ),
      ),
    );
  }

  testWidgets('renders the regular footer without reply data', (tester) async {
    await tester.pumpWidget(app());

    expect(
      find.byKey(const ValueKey('chat-footer-reply-preview')),
      findsNothing,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Private message'), findsOneWidget);
  });

  testWidgets('renders a themed divider above the entire footer', (
    tester,
  ) async {
    Future<BorderSide> topDivider(ThemeData theme) async {
      await tester.pumpWidget(app(theme: theme));
      await tester.pumpAndSettle();
      final surface = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('chat-footer-surface')),
      );
      final border = (surface.decoration as BoxDecoration).border! as Border;
      return border.top;
    }

    final darkTheme = ThemeData.dark();
    final lightTheme = ThemeData.light();

    final darkDivider = await topDivider(darkTheme);
    expect(darkDivider.width, 0.5);
    expect(darkDivider.color, const Color(0xFF9E9E9E));

    final lightDivider = await topDivider(lightTheme);
    expect(lightDivider.width, 0.5);
    expect(lightDivider.color, const Color(0xFFD1D1D6));
  });

  testWidgets('keeps the composer pill background transparent', (tester) async {
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(app(theme: theme));

      final pill = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('chat-footer-composer-pill')),
      );
      expect((pill.decoration as BoxDecoration).color, isNull);
    }
  });

  testWidgets('renders and dismisses a generic file preview', (tester) async {
    var dismissCount = 0;
    String? sentText;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatFooter(
              placeholder: 'Private message',
              preview: const ChatFooterPreviewData(
                title: 'document.pdf',
                content: '4 B',
                leading: Icon(Icons.insert_drive_file_outlined),
              ),
              onDismissPreview: () => dismissCount++,
              allowEmptySend: true,
              onSend: (text) => sentText = text,
              applyBottomSafeArea: false,
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('chat-footer-preview')), findsOneWidget);
    expect(find.byIcon(Icons.insert_drive_file_outlined), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-footer-send')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('dismiss-chat-footer-preview')));
    expect(dismissCount, 1);

    await tester.tap(find.byKey(const ValueKey('chat-footer-send')));
    expect(sentText, isEmpty);
  });

  testWidgets('keeps a 4px inset below the footer divider', (tester) async {
    Future<void> expectTopInset({
      required double width,
      required ThemeData theme,
      ChatFooterReplyPreviewData? replyPreview,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: width,
                child: ChatFooter(
                  placeholder: 'Private message',
                  replyPreview: replyPreview,
                  applyBottomSafeArea: false,
                ),
              ),
            ),
          ),
        ),
      );

      final footerTop = tester
          .getTopLeft(find.byKey(const ValueKey('chat-footer-surface')))
          .dy;
      final firstElement = replyPreview == null
          ? find.byKey(const ValueKey('chat-footer-composer-pill'))
          : find.byKey(const ValueKey('chat-footer-reply-preview'));
      final firstElementTop = tester.getTopLeft(firstElement).dy;

      expect(firstElementTop - footerTop, closeTo(4, 0.5));
    }

    for (final width in [360.0, 390.0]) {
      for (final theme in [ThemeData.light(), ThemeData.dark()]) {
        await expectTopInset(width: width, theme: theme);
        await expectTopInset(width: width, theme: theme, replyPreview: reply);
      }
    }
  });

  testWidgets('renders reply target above an editable composer', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(app(replyPreview: reply, controller: controller));

    expect(
      find.byKey(const ValueKey('chat-footer-reply-preview')),
      findsOneWidget,
    );
    expect(find.text('Group member 2'), findsOneWidget);
    expect(find.text('Another answer'), findsOneWidget);

    final previewTop = tester
        .getTopLeft(find.byKey(const ValueKey('chat-footer-reply-preview')))
        .dy;
    final fieldTop = tester.getTopLeft(find.byType(TextField)).dy;
    expect(previewTop, lessThan(fieldTop));

    await tester.enterText(find.byType(TextField), 'Example for a reply');
    expect(controller.text, 'Example for a reply');
  });

  testWidgets('cancel button triggers onCancelReply', (tester) async {
    var cancelCount = 0;

    await tester.pumpWidget(
      app(replyPreview: reply, onCancelReply: () => cancelCount++),
    );

    await tester.tap(find.byKey(const ValueKey('cancel-chat-reply')));
    expect(cancelCount, 1);
  });

  testWidgets('long author and excerpt remain constrained', (tester) async {
    const longAuthor =
        'A participant with a display name that is much too long for the row';
    const longContent =
        'This is a long selected message that should be truncated after two '
        'lines so the reply preview cannot expand the composer indefinitely.';

    await tester.pumpWidget(
      app(
        replyPreview: const ChatFooterReplyPreviewData(
          author: longAuthor,
          content: longContent,
        ),
      ),
    );

    final authorText = tester.widget<Text>(find.text(longAuthor));
    final contentText = tester.widget<Text>(find.text(longContent));
    expect(authorText.maxLines, 1);
    expect(authorText.overflow, TextOverflow.ellipsis);
    expect(contentText.maxLines, 2);
    expect(contentText.overflow, TextOverflow.ellipsis);
  });

  testWidgets('uses theme-appropriate preview surfaces', (tester) async {
    Future<Color?> previewColor(ThemeData theme) async {
      await tester.pumpWidget(app(replyPreview: reply, theme: theme));
      await tester.pumpAndSettle();
      final preview = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('chat-footer-reply-preview')),
      );
      return (preview.decoration as BoxDecoration).color;
    }

    expect(await previewColor(ThemeData.dark()), const Color(0xFF2C2C2E));
    expect(await previewColor(ThemeData.light()), const Color(0xFFE5E5EA));
  });

  testWidgets('hides attachment actions without callbacks', (tester) async {
    await tester.pumpWidget(app(controller: TextEditingController()));

    expect(find.byTooltip('Voice message'), findsNothing);
    expect(find.byTooltip('Photo'), findsNothing);
    expect(find.byTooltip('More'), findsNothing);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    expect(find.byKey(const ValueKey('chat-footer-send')), findsOneWidget);
    expect(find.byTooltip('More'), findsNothing);
  });

  testWidgets('runs voice and camera callbacks directly', (tester) async {
    var voiceCount = 0;
    var cameraCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatFooter(
              placeholder: 'Private message',
              onVoicePressed: () => voiceCount++,
              onCameraPressed: () => cameraCount++,
              voiceTooltip: 'Voice message',
              cameraTooltip: 'Photo',
              attachmentsTooltip: 'More',
              applyBottomSafeArea: false,
            ),
          ),
        ),
      ),
    );

    expect(find.byTooltip('More'), findsOneWidget);

    await tester.tap(find.byTooltip('Voice message'));
    await tester.tap(find.byTooltip('Photo'));

    expect(voiceCount, 1);
    expect(cameraCount, 1);
  });

  testWidgets('opens attachment menu from plus action', (tester) async {
    var attachmentCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatFooter(
              placeholder: 'Private message',
              onAttachmentPressed: () => attachmentCount++,
              attachmentsTooltip: 'More',
              applyBottomSafeArea: false,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('chat-footer-more')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('attachment')), findsOneWidget);
    expect(find.byKey(const ValueKey('emoji')), findsNothing);
    expect(find.byKey(const ValueKey('location')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('attachment')));
    await tester.pumpAndSettle();

    expect(attachmentCount, 1);
  });

  testWidgets('shows voice, photo and attachment while typing', (tester) async {
    var voiceCount = 0;
    var photoCount = 0;
    var attachmentCount = 0;
    final controller = TextEditingController(text: 'Hello');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatFooter(
              placeholder: 'Private message',
              controller: controller,
              onVoicePressed: () => voiceCount++,
              onCameraPressed: () => photoCount++,
              onAttachmentPressed: () => attachmentCount++,
              voiceTooltip: 'Voice message',
              cameraTooltip: 'Photo',
              attachmentsTooltip: 'Attachment',
              applyBottomSafeArea: false,
            ),
          ),
        ),
      ),
    );

    Future<void> openMenu() async {
      await tester.tap(find.byKey(const ValueKey('chat-footer-more')));
      await tester.pumpAndSettle();
    }

    await openMenu();
    expect(find.byKey(const ValueKey('voice')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo')), findsOneWidget);
    expect(find.byKey(const ValueKey('attachment')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('voice')));
    await tester.pumpAndSettle();
    expect(voiceCount, 1);
    expect(find.byKey(const ValueKey('voice')), findsNothing);

    await openMenu();
    await tester.tap(find.byKey(const ValueKey('photo')));
    await tester.pumpAndSettle();
    expect(photoCount, 1);
    expect(find.byKey(const ValueKey('photo')), findsNothing);

    await openMenu();
    await tester.tap(find.byKey(const ValueKey('attachment')));
    await tester.pumpAndSettle();
    expect(attachmentCount, 1);
    expect(find.byKey(const ValueKey('attachment')), findsNothing);
  });

  testWidgets('opens the attachment menu with initial text', (tester) async {
    final controller = TextEditingController(text: 'Hello');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatFooter(
            placeholder: 'Private message',
            controller: controller,
            initialAttachmentMenuOpen: true,
            onVoicePressed: () {},
            onCameraPressed: () {},
            onAttachmentPressed: () {},
            applyBottomSafeArea: false,
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('voice')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo')), findsOneWidget);
    expect(find.byKey(const ValueKey('attachment')), findsOneWidget);
  });
}
