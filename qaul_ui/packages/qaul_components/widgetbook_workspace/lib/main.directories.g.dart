// dart format width=80
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering

// GENERATED CODE - DO NOT MODIFY BY HAND

// **************************************************************************
// AppGenerator
// **************************************************************************

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:qaul_components_widgetbook/use_cases/design/account/account_management.dart'
    as _qaul_components_widgetbook_use_cases_design_account_account_management;
import 'package:qaul_components_widgetbook/use_cases/design/chat/chat_journey.dart'
    as _qaul_components_widgetbook_use_cases_design_chat_chat_journey;
import 'package:qaul_components_widgetbook/use_cases/design/chat/delete_journey/delete_journey.dart'
    as _qaul_components_widgetbook_use_cases_design_chat_delete_journey_delete_journey;
import 'package:qaul_components_widgetbook/use_cases/design/chat/mention_journey/mention_journey.dart'
    as _qaul_components_widgetbook_use_cases_design_chat_mention_journey_mention_journey;
import 'package:qaul_components_widgetbook/use_cases/design/chat/reply_journey/reply_journey.dart'
    as _qaul_components_widgetbook_use_cases_design_chat_reply_journey_reply_journey;
import 'package:qaul_components_widgetbook/use_cases/design_components/auth/qaul_auth_components.dart'
    as _qaul_components_widgetbook_use_cases_design_components_auth_qaul_auth_components;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/bubble/chat_reply_bubble_preview.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_reply_bubble_preview;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/bubble/chat_timeline.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_timeline;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/bubble/emoji_only_bubble.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_bubble_emoji_only_bubble;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/bubble/qaul_chat_bubble.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/context_menu/chat_message_context_menu.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_context_menu_chat_message_context_menu;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/footer/chat_footer.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/footer/chat_footer_reply_preview.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer_reply_preview;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/header/chat_header.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_header_chat_header;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/mentions/chat_mentions.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_mentions_chat_mentions;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/meta_messages/duplicate_username_meta_message.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_meta_messages_duplicate_username_meta_message;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/meta_messages/group_join_meta_message.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_meta_messages_group_join_meta_message;
import 'package:qaul_components_widgetbook/use_cases/design_components/chat/meta_messages/room_meta_message.dart'
    as _qaul_components_widgetbook_use_cases_design_components_chat_meta_messages_room_meta_message;
import 'package:qaul_components_widgetbook/use_cases/design_components/qaul_color_sheet.dart'
    as _qaul_components_widgetbook_use_cases_design_components_qaul_color_sheet;
import 'package:qaul_components_widgetbook/use_cases/design_components/settings/qaul_settings_components.dart'
    as _qaul_components_widgetbook_use_cases_design_components_settings_qaul_settings_components;
import 'package:qaul_components_widgetbook/use_cases/design_components/shell/qaul_fab.dart'
    as _qaul_components_widgetbook_use_cases_design_components_shell_qaul_fab;
import 'package:qaul_components_widgetbook/use_cases/design_components/shell/qaul_navbar.dart'
    as _qaul_components_widgetbook_use_cases_design_components_shell_qaul_navbar;
import 'package:qaul_components_widgetbook/use_cases/design_components/users/qaul_avatar.dart'
    as _qaul_components_widgetbook_use_cases_design_components_users_qaul_avatar;
import 'package:qaul_components_widgetbook/use_cases/design_components/users/qaul_user_list_tile.dart'
    as _qaul_components_widgetbook_use_cases_design_components_users_qaul_user_list_tile;
import 'package:widgetbook/widgetbook.dart' as _widgetbook;

final directories = <_widgetbook.WidgetbookNode>[
  _widgetbook.WidgetbookCategory(
    name: 'design',
    children: [
      _widgetbook.WidgetbookFolder(
        name: 'account',
        children: [
          _widgetbook.WidgetbookComponent(
            name: 'QaulAccountLanding',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Account management flow',
                builder:
                    _qaul_components_widgetbook_use_cases_design_account_account_management
                        .buildInteractiveAccountFlowUseCase,
              ),
            ],
          ),
        ],
      ),
      _widgetbook.WidgetbookFolder(
        name: 'chat',
        children: [
          _widgetbook.WidgetbookComponent(
            name: 'ChatJourneyDesignStory',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Baseline',
                builder:
                    _qaul_components_widgetbook_use_cases_design_chat_chat_journey
                        .buildChatJourneyBaselineUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Empty footer',
                builder:
                    _qaul_components_widgetbook_use_cases_design_chat_chat_journey
                        .buildChatJourneyEmptyFooterUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Long typed text',
                builder:
                    _qaul_components_widgetbook_use_cases_design_chat_chat_journey
                        .buildChatJourneyLongTextUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Plus menu / pagination',
                builder:
                    _qaul_components_widgetbook_use_cases_design_chat_chat_journey
                        .buildChatJourneyPlusMenuUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'delete_journey',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatDeleteJourney',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Direct chat',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_chat_delete_journey_delete_journey
                            .buildDirectDeleteJourneyUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Group chat',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_chat_delete_journey_delete_journey
                            .buildGroupDeleteJourneyUseCase,
                  ),
                ],
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'mention_journey',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatMentionJourneyDesignStory',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Group flow',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_chat_mention_journey_mention_journey
                            .buildGroupMentionJourneyUseCase,
                  ),
                ],
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'reply_journey',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatReplyJourney',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Direct chat',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_chat_reply_journey_reply_journey
                            .buildDirectReplyJourneyUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Group chat',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_chat_reply_journey_reply_journey
                            .buildGroupReplyJourneyUseCase,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  ),
  _widgetbook.WidgetbookFolder(
    name: 'design_components',
    children: [
      _widgetbook.WidgetbookFolder(
        name: 'auth',
        children: [
          _widgetbook.WidgetbookComponent(
            name: 'QaulAuthActionRow',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'States',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_auth_qaul_auth_components
                        .buildQaulAuthActionRowUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulAuthExpandTile',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Expand accounts',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_auth_qaul_auth_components
                        .buildQaulAuthExpandTileUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulAuthPageScaffold',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Header shell',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_auth_qaul_auth_components
                        .buildQaulAuthPageScaffoldUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulAuthSegmentedList',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Login list',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_auth_qaul_auth_components
                        .buildQaulAuthSegmentedListUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulAuthWelcomeSection',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Welcome',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_auth_qaul_auth_components
                        .buildQaulAuthWelcomeSectionUseCase,
              ),
            ],
          ),
        ],
      ),
      _widgetbook.WidgetbookFolder(
        name: 'chat',
        children: [
          _widgetbook.WidgetbookComponent(
            name: 'QaulChatBubble',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Media — image timestamp pill',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                        .buildMediaImageTimestampPillUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Media — separated bubbles',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                        .buildMediaSeparatedBubblesUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'bubble',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatReplyBubblePreview',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Incoming — another user',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_reply_bubble_preview
                            .buildIncomingReplyToAnotherUserUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Incoming — own message',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_reply_bubble_preview
                            .buildIncomingReplyToOwnMessageUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Outgoing — another user',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_reply_bubble_preview
                            .buildOutgoingReplyToAnotherUserUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Outgoing — own message',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_reply_bubble_preview
                            .buildOutgoingReplyToOwnMessageUseCase,
                  ),
                ],
              ),
              _widgetbook.WidgetbookComponent(
                name: 'ChatTimeline',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Direct chat preview',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_timeline
                            .buildChatRoomPreviewUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Group chat preview',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_chat_timeline
                            .buildGroupChatUseCase,
                  ),
                ],
              ),
              _widgetbook.WidgetbookComponent(
                name: 'QaulChatBubble',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Emoji-only — catalog',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_emoji_only_bubble
                            .buildEmojiOnlyCatalogUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Emoji-only — layouts',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_emoji_only_bubble
                            .buildEmojiOnlyLayoutsUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Incoming — long',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildIncomingLongUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Incoming — mentions',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildIncomingMentionsUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Incoming — short',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildIncomingShortUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Inline formatting and links',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildInlineFormattingUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Interactive — long press',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildInteractiveLongPressUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Outgoing — not sent',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildOutgoingNotSentUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Outgoing — read',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildOutgoingReadUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Outgoing — sent',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_bubble_qaul_chat_bubble
                            .buildOutgoingSentUseCase,
                  ),
                ],
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'context_menu',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatMessageContextMenu',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Default',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_context_menu_chat_message_context_menu
                            .buildContextMenuUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Disabled and omitted elements',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_context_menu_chat_message_context_menu
                            .buildRestrictedContextMenuUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Many paginated actions',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_context_menu_chat_message_context_menu
                            .buildManyActionsContextMenuUseCase,
                  ),
                ],
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'footer',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatFooter',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Empty — attachment actions',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer
                            .buildChatFooterEmptyClosedUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Empty — submenu open',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer
                            .buildChatFooterEmptyOpenUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Long draft (multiline)',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer
                            .buildChatFooterLongDraftUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'With text — plus and send',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer
                            .buildChatFooterWithTextUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'With text — submenu open',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer
                            .buildChatFooterWithTextOpenUseCase,
                  ),
                ],
              ),
              _widgetbook.WidgetbookComponent(
                name: 'ChatFooterPreview',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Empty draft',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer_reply_preview
                            .buildReplyFooterEmptyUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Long excerpt',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer_reply_preview
                            .buildLongReplyFooterUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'With draft',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_footer_chat_footer_reply_preview
                            .buildReplyFooterDraftUseCase,
                  ),
                ],
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'header',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatHeader',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Direct — last seen',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_header_chat_header
                            .buildChatHeaderDirectLastSeenUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Direct — online',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_header_chat_header
                            .buildChatHeaderDirectOnlineUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Group',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_header_chat_header
                            .buildChatHeaderGroupUseCase,
                  ),
                ],
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'mentions',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'ChatMentionSuggestionList',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Composer — selected mention',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_mentions_chat_mentions
                            .buildSelectedChatMentionUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Filtered members',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_mentions_chat_mentions
                            .buildFilteredChatMentionSuggestionsUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Group members',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_mentions_chat_mentions
                            .buildChatMentionSuggestionsUseCase,
                  ),
                ],
              ),
            ],
          ),
          _widgetbook.WidgetbookFolder(
            name: 'meta_messages',
            children: [
              _widgetbook.WidgetbookComponent(
                name: 'DuplicateUsernameMetaMessage',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Read-only',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_meta_messages_duplicate_username_meta_message
                            .buildDuplicateUsernameMetaMessageReadOnlyUseCase,
                  ),
                  _widgetbook.WidgetbookUseCase(
                    name: 'Tappable action',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_meta_messages_duplicate_username_meta_message
                            .buildDuplicateUsernameMetaMessageUseCase,
                  ),
                ],
              ),
              _widgetbook.WidgetbookComponent(
                name: 'GroupJoinMetaMessage',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Default',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_meta_messages_group_join_meta_message
                            .buildGroupJoinMetaMessageUseCase,
                  ),
                ],
              ),
              _widgetbook.WidgetbookComponent(
                name: 'RoomMetaMessage',
                useCases: [
                  _widgetbook.WidgetbookUseCase(
                    name: 'Date',
                    builder:
                        _qaul_components_widgetbook_use_cases_design_components_chat_meta_messages_room_meta_message
                            .buildRoomMetaMessageDateUseCase,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      _widgetbook.WidgetbookFolder(
        name: 'settings',
        children: [
          _widgetbook.WidgetbookComponent(
            name: 'QaulPageHeader',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Settings',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_settings_qaul_settings_components
                        .buildQaulSettingsHeaderUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulSettingsMenuItem',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Overview',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_settings_qaul_settings_components
                        .buildQaulSettingsComponentsOverviewUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'States',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_settings_qaul_settings_components
                        .buildQaulSettingsMenuItemStatesUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulSettingsOptionItem',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Selectable list',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_settings_qaul_settings_components
                        .buildQaulSettingsOptionItemUseCase,
              ),
            ],
          ),
        ],
      ),
      _widgetbook.WidgetbookFolder(
        name: 'shell',
        children: [
          _widgetbook.WidgetbookComponent(
            name: 'QaulFAB',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Default',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_shell_qaul_fab
                        .buildQaulFabDefaultUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Small (chat)',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_shell_qaul_fab
                        .buildQaulFabSmallUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulNavBar',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Horizontal (mobile)',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_shell_qaul_navbar
                        .buildNavBarHorizontalUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Vertical (tablet/desktop)',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_shell_qaul_navbar
                        .buildNavBarVerticalUseCase,
              ),
            ],
          ),
        ],
      ),
      _widgetbook.WidgetbookFolder(
        name: 'users',
        children: [
          _widgetbook.WidgetbookComponent(
            name: 'QaulAvatar',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Qaul Avatar',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_users_qaul_avatar
                        .buildQaulAvatarUseCase,
              ),
            ],
          ),
          _widgetbook.WidgetbookComponent(
            name: 'QaulUserListTile',
            useCases: [
              _widgetbook.WidgetbookUseCase(
                name: 'Delivery states',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_users_qaul_user_list_tile
                        .buildUserListDeliveryUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Long text and counts',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_users_qaul_user_list_tile
                        .buildUserListOverflowUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Selected',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_users_qaul_user_list_tile
                        .buildUserListSelectedUseCase,
              ),
              _widgetbook.WidgetbookUseCase(
                name: 'Text messages',
                builder:
                    _qaul_components_widgetbook_use_cases_design_components_users_qaul_user_list_tile
                        .buildUserListTextUseCase,
              ),
            ],
          ),
        ],
      ),
    ],
  ),
  _widgetbook.WidgetbookFolder(
    name: 'styles',
    children: [
      _widgetbook.WidgetbookComponent(
        name: 'EmojiFontCatalog',
        useCases: [
          _widgetbook.WidgetbookUseCase(
            name: 'Bundled emoji font',
            builder:
                _qaul_components_widgetbook_use_cases_design_components_chat_bubble_emoji_only_bubble
                    .buildEmojiFontCatalogUseCase,
          ),
        ],
      ),
      _widgetbook.WidgetbookComponent(
        name: 'QaulColorSheet',
        useCases: [
          _widgetbook.WidgetbookUseCase(
            name: 'Palette',
            builder:
                _qaul_components_widgetbook_use_cases_design_components_qaul_color_sheet
                    .buildColorSheetPaletteUseCase,
          ),
        ],
      ),
    ],
  ),
];
