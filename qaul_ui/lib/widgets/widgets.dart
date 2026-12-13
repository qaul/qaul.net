// Barrel file
library;

import 'dart:io';

import 'package:badges/badges.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' hide Badge;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:qaul_components/qaul_components.dart'
    as qc
    show
        kQaulPageHeaderControlColor,
        kQaulHeaderVisualTitleGap,
        kQaulPageHeaderIconSize,
        kQaulPageMargin,
        qaulEdgePadding,
        qaulHeaderHeight,
        qaulIconInkInset,
        QaulAvatar,
        QaulAvatarBadge,
        QaulAvatarSize,
        QaulGlyphInk,
        QaulTypography,
        QaulPageHeader;
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:utils/utils.dart';

import '../helpers/user_prefs_helper.dart';
import '../l10n/app_localizations.dart';
import '../screens/home/user_details_screen.dart';
import '../utils.dart';

part 'button_factory.dart';

part 'dropdown_builder.dart';

part 'language_select_dropdown.dart';

part 'platform_aware_builder.dart';

part 'platform_aware_switch.dart';

part 'resizable_split_view.dart';

part 'responsive_layout.dart';

part 'theme_select_dropdown.dart';

part 'tinted_asset_icon.dart';

part 'qaul_avatar.dart';

part 'qaul_list_tile.dart';

part 'qaul_table.dart';

part 'responsive_scaffold.dart';

part 'settings_section.dart';
