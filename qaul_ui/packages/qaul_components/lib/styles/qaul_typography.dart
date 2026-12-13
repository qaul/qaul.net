import 'package:flutter/material.dart';

import 'qaul_emoji.dart';

/// The designer's only typeface, bundled with this package (see
/// `assets/fonts/README.md`). Package fonts must be referenced with the
/// `packages/<name>/` prefix.
const String kQaulFontFamily = 'packages/qaul_components/Roboto';

/// Text roles from the Penpot design file "qaul - main navigation and chat".
///
/// Every style is Roboto. Screens without a design use the Material 3 type
/// scale in Roboto (the designer's "qaul app GUI" library), which [ThemeData]
/// gets from `fontFamily: kQaulFontFamily`; use these roles where a screen has
/// a design.
abstract final class QaulTypography {
  /// Chat bubble message text and captions.
  static const TextStyle messageBody = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    fontSize: 16,
    fontWeight: FontWeight.w300,
    height: 1.25,
    letterSpacing: 0.2,
  );

  /// Time and status line inside a bubble or the image timestamp pill.
  static const TextStyle messageTimestamp = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 11,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );

  /// Sender name above a message in a group chat.
  static const TextStyle groupSenderName = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    fontSize: 11,
    fontWeight: FontWeight.w400,
    height: 1.25,
    letterSpacing: 0.5,
  );

  /// Date separator in the message list. Penpot uses both 300 and 400 here;
  /// 300 follows the "Standard Chat" page.
  static const TextStyle chatDateDivider = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 12,
    fontWeight: FontWeight.w300,
    letterSpacing: 0.2,
  );

  /// Person or group name in a chat header.
  static const TextStyle headerName = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 20,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.5,
  );

  /// Title of a tab or page header ("Chat", "Users", "Settings").
  static const TextStyle pageTitle = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 20,
    fontWeight: FontWeight.w300,
    letterSpacing: 0.5,
  );

  /// Second line of a header ("online", "12 members").
  static const TextStyle headerSubtitle = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 11,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.5,
  );

  /// Message composer and search input text.
  static const TextStyle composer = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 17,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.5,
  );

  /// Action rows: message context menu, start screen and settings menus.
  static const TextStyle menuAction = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.5,
  );

  /// Label under a navigation bar icon.
  static const TextStyle navLabel = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 10,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.3,
  );

  /// Number inside an unread or notification badge.
  static const TextStyle badgeCount = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 10,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.3,
  );

  /// Name on a list row (chat list, users, public feed author).
  static const TextStyle listTitle = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.6,
  );

  /// Message preview under a chat list name.
  static const TextStyle listPreview = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    fontSize: 14,
    fontWeight: FontWeight.w300,
    height: 1.4,
    letterSpacing: 0,
  );

  /// Time or date at the end of a list row.
  static const TextStyle listMeta = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 12,
    fontWeight: FontWeight.w300,
    letterSpacing: 0.3,
  );

  /// Public feed post text.
  static const TextStyle feedBody = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    fontSize: 16,
    fontWeight: FontWeight.w300,
    height: 1.7,
    letterSpacing: 0,
  );

  /// Small heading above a group of rows ("Forward message to:", "Users").
  static const TextStyle sectionLabel = TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 1,
  );

  /// Initials on an avatar: Light, half the avatar's diameter ("Avatar 40x40,
  /// Roboto 20 px 300").
  static TextStyle avatarInitials(double diameter) => TextStyle(
    fontFamily: kQaulFontFamily,
    fontFamilyFallback: kQaulEmojiFontFamilyFallback,
    height: 1.2,
    fontSize: diameter / 2,
    fontWeight: FontWeight.w300,
    letterSpacing: 0,
  );
}
