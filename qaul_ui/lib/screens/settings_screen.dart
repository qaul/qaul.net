import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:qaul_components/qaul_components.dart';
import 'package:qaul_rpc/qaul_rpc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:utils/utils.dart';

import '../coordinators/account_management_coordinator.dart';
import '../decorators/cron_task_decorator.dart';
import '../helpers/user_prefs_helper.dart';
import '../l10n/app_localizations.dart';
import '../widgets/widgets.dart';

const _kSettingsIconSize = 25.0;
const _kAccountManagementIconSize = 29.0;
const _kNodeDeleteIconSize = 20.0;

/// Content of a settings page whose rows end in switches: the switches'
/// tracks, not their wider boxes, end on the margin.
const _kSwitchRowsPadding = EdgeInsetsDirectional.fromSTEB(
  kQaulPageMargin,
  4,
  kQaulPageMargin - kQaulSwitchTrackInset,
  0,
);

// DTN storage capacity bounds, in MB. libqaul does not validate the value yet,
// so these are enforced here.
const _kDtnStorageMinMb = 1;
const _kDtnStorageMaxMb = 100 * 1024;
const _kDtnStorageDefaultMb = 1024;
const _kDtnStoragePresetsMb = [256, 512, 1024, 2048, 5120];

/// Space around the settings SVG icons, whose ink fills their view box.
const _kSettingsSvgPadding = 1.0;

/// Transparent margin of `account_management.png` around its ink: 12 of its
/// 174 px.
const _kAccountManagementPngInkInset = _kAccountManagementIconSize * 12 / 174;

class _SettingsAssetIcon extends StatelessWidget {
  const _SettingsAssetIcon(
    this.assetName, {
    this.width = _kSettingsIconSize,
    this.height = _kSettingsIconSize,
    this.svgPadding = _kSettingsSvgPadding,
  });

  final String assetName;
  final double width;
  final double height;
  final double svgPadding;

  @override
  Widget build(BuildContext context) {
    final iconColor = IconTheme.of(context).color ?? kQaulSettingsTextColor;

    return QaulTintedAssetIcon(
      assetName: assetName,
      width: width,
      height: height,
      color: iconColor,
      svgPadding: svgPadding,
    );
  }
}

class SettingsScreen extends HookConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final user = ref.watch(defaultUserProvider);
    final dtnConfig = ref.watch(dtnConfigurationProvider);

    useEffect(() {
      if (user != null) {
        Future<void>(() => ref.read(qaulWorkerProvider).getDTNConfiguration());
      }
      return null;
    }, [user?.idBase58]);

    return ResponsiveScaffold(
      title: l10n.settings,
      titleIcon: Icon(
        Icons.settings_outlined,
        size: 25,
        color: qaulSettingsItemColor(context, selected: true),
      ),
      titleIconInkInset: qaulIconInkInset(kQaulPageHeaderIconSize),
      backgroundColor: qaulSettingsBackgroundColor(context),
      bodyAlignment: Alignment.topCenter,
      scrollHorizontalPadding: 0,
      scrollTopPadding: 0,
      wrapWithScrollable: true,
      body: Column(
        children: [
          ValueListenableBuilder<Locale?>(
            valueListenable: UserPrefsHelper.instance.localeNotifier,
            builder: (context, locale, _) => QaulSettingsMenuItem(
              iconInkInset: _kSettingsSvgPadding,
              icon: const _SettingsAssetIcon(
                'assets/icons/settings/settings_language.svg',
              ),
              title: l10n.language,
              value: locale == null
                  ? _systemDefaultLabel(l10n)
                  : lookupAppLocalizations(locale).languageName,
              onTap: () => _pushSettingsDetail(
                context,
                icon: const _SettingsAssetIcon(
                  'assets/icons/settings/settings_language.svg',
                ),
                title: l10n.language,
                child: const SettingsLanguageList(),
              ),
            ),
          ),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: UserPrefsHelper.instance.themeModeNotifier,
            builder: (context, themeMode, _) => QaulSettingsMenuItem(
              iconInkInset: _kSettingsSvgPadding,
              icon: const _SettingsAssetIcon(
                'assets/icons/settings/settings_theme.svg',
              ),
              title: l10n.theme,
              value: _themeLabel(l10n, themeMode),
              onTap: () => _pushSettingsDetail(
                context,
                icon: const _SettingsAssetIcon(
                  'assets/icons/settings/settings_theme.svg',
                ),
                title: l10n.theme,
                child: const _ThemeSettingsList(),
              ),
            ),
          ),
          QaulSettingsMenuItem(
            iconInkInset: _kSettingsSvgPadding,
            icon: const _SettingsAssetIcon(
              'assets/icons/settings/settings_notificatons.svg',
              width: 23,
              height: 27,
              svgPadding: 1,
            ),
            title: l10n.notifications,
            onTap: () => _pushSettingsDetail(
              context,
              icon: const _SettingsAssetIcon(
                'assets/icons/settings/settings_notificatons.svg',
                width: 23,
                height: 27,
                svgPadding: 1,
              ),
              title: l10n.notifications,
              child: const Padding(
                padding: _kSwitchRowsPadding,
                child: _NotificationOptions(),
              ),
            ),
          ),
          QaulSettingsMenuItem(
            iconInkInset: _kSettingsSvgPadding,
            icon: const _SettingsAssetIcon(
              'assets/icons/settings/settings_network.svg',
              width: 22,
              height: 20,
              svgPadding: 1,
            ),
            title: l10n.network,
            onTap: () => _pushSettingsDetail(
              context,
              icon: const _SettingsAssetIcon(
                'assets/icons/settings/settings_network.svg',
                width: 22,
                height: 20,
                svgPadding: 1,
              ),
              title: l10n.network,
              child: const _NetworkOptions(),
            ),
          ),
          QaulSettingsMenuItem(
            iconInkInset: qaulIconInkInset(
              _kSettingsIconSize,
              fraction: QaulGlyphInk.sdStorageOutlined,
            ),
            icon: const Icon(
              Icons.sd_storage_outlined,
              size: _kSettingsIconSize,
            ),
            title: l10n.storage,
            value: dtnConfig == null
                ? null
                : storageSizeLabel(dtnConfig.totalSize),
            enabled: user != null,
            onTap: () => _pushSettingsDetail(
              context,
              icon: const Icon(
                Icons.sd_storage_outlined,
                size: _kSettingsIconSize,
              ),
              iconInkInset: qaulIconInkInset(
                kQaulPageHeaderIconSize,
                fraction: QaulGlyphInk.sdStorageOutlined,
              ),
              title: l10n.storage,
              child: const Padding(
                padding: kQaulSettingsContentPadding,
                child: _StorageOptions(),
              ),
            ),
          ),
          QaulSettingsMenuItem(
            iconInkInset: _kAccountManagementPngInkInset,
            icon: const _SettingsAssetIcon(
              'assets/icons/settings/account_management.png',
              width: _kAccountManagementIconSize,
              height: _kAccountManagementIconSize,
            ),
            title: 'Account Management',
            enabled: user != null,
            onTap: () => _pushSettingsDetail(
              context,
              icon: const _SettingsAssetIcon(
                'assets/icons/settings/account_management.png',
                width: _kAccountManagementIconSize,
                height: _kAccountManagementIconSize,
              ),
              title: 'Account Management',
              child: user == null
                  ? const Padding(
                      padding: kQaulSettingsContentPadding,
                      child: _SettingsPlaceholder(label: 'Account Management'),
                    )
                  : Padding(
                      padding: kQaulSettingsContentPadding,
                      child: QaulAccountSettingsSection(
                        showHeader: false,
                        showPasswordAction: false,
                        onExportAccount: () =>
                            AccountManagementCoordinator.showExportFlow(
                              context,
                              ref,
                            ),
                        onLogout: () =>
                            AccountManagementCoordinator.logout(context, ref),
                        onDeleteAccount: () =>
                            AccountManagementCoordinator.showDeleteFlow(
                              context,
                              ref,
                            ),
                      ),
                    ),
            ),
          ),
          if (Platform.isAndroid)
            QaulSettingsMenuItem(
              iconInkInset: _kSettingsSvgPadding,
              icon: const _SettingsAssetIcon(
                'assets/icons/settings/settings_info_privacy.svg',
              ),
              title: 'Enhanced Privacy',
              onTap: () => _pushSettingsDetail(
                context,
                icon: const _SettingsAssetIcon(
                  'assets/icons/settings/settings_info_privacy.svg',
                ),
                title: 'Enhanced Privacy',
                child: const Padding(
                  padding: kQaulSettingsContentPadding,
                  child: _EnhancedPrivacyOptions(),
                ),
              ),
            ),
          if (Platform.isAndroid)
            QaulSettingsMenuItem(
              iconInkInset: _kSettingsSvgPadding,
              icon: const _SettingsAssetIcon(
                'assets/icons/settings/settings_info_privacy.svg',
              ),
              title: l10n.aboutBackgroundExecution,
              onTap: () => _pushSettingsDetail(
                context,
                icon: const _SettingsAssetIcon(
                  'assets/icons/settings/settings_info_privacy.svg',
                ),
                title: l10n.aboutBackgroundExecution,
                child: const Padding(
                  padding: kQaulSettingsContentPadding,
                  child: _AndroidBackgroundExecutionContent(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

void _pushSettingsDetail(
  BuildContext context, {
  required Widget icon,
  double iconInkInset = 0,
  required String title,
  required Widget child,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _SettingsDetailScreen(
        icon: icon,
        iconInkInset: iconInkInset,
        title: title,
        child: child,
      ),
    ),
  );
}

String _systemDefaultLabel(AppLocalizations l10n) => l10n
    .useSystemDefaultMessage
    .replaceFirst('Use ', '')
    .replaceFirst('system', 'System');

String _themeLabel(AppLocalizations l10n, ThemeMode mode) {
  switch (mode) {
    case ThemeMode.light:
      return l10n.lightTheme.replaceFirst('Theme', 'mode');
    case ThemeMode.dark:
      return l10n.darkTheme.replaceFirst('Theme', 'mode');
    case ThemeMode.system:
      return _systemDefaultLabel(l10n);
  }
}

class _SettingsDetailScreen extends StatelessWidget {
  const _SettingsDetailScreen({
    required this.icon,
    this.iconInkInset = 0,
    required this.title,
    required this.child,
  });

  final Widget icon;

  /// See [ResponsiveScaffold.titleIconInkInset].
  final double iconInkInset;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final headerIconColor = qaulSettingsItemColor(context, selected: true);

    return ResponsiveScaffold(
      title: title,
      titleIcon: IconTheme(
        data: IconThemeData(color: headerIconColor),
        child: icon,
      ),
      titleIconInkInset: iconInkInset,
      backgroundColor: qaulSettingsBackgroundColor(context),
      bodyAlignment: Alignment.topCenter,
      scrollHorizontalPadding: 0,
      scrollTopPadding: 0,
      wrapWithScrollable: true,
      body: child,
    );
  }
}

class SettingsLanguageScreen extends StatelessWidget {
  const SettingsLanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return _SettingsDetailScreen(
      icon: const _SettingsAssetIcon(
        'assets/icons/settings/settings_language.svg',
      ),
      title: l10n.language,
      child: const SettingsLanguageList(),
    );
  }
}

class SettingsLanguageList extends StatelessWidget {
  const SettingsLanguageList({super.key});

  String _languageName(Locale l) => lookupAppLocalizations(l).languageName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final items = <Locale?>[null, ...AppLocalizations.supportedLocales];

    return ValueListenableBuilder<Locale?>(
      valueListenable: UserPrefsHelper.instance.localeNotifier,
      builder: (context, currentLocale, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final locale in items)
              QaulSettingsOptionItem(
                label: locale == null
                    ? _systemDefaultLabel(l10n)
                    : _languageName(locale),
                selected: locale == currentLocale,
                onTap: () => UserPrefsHelper.instance.setDefaultLocale(locale),
              ),
          ],
        );
      },
    );
  }
}

class _ThemeSettingsList extends StatelessWidget {
  const _ThemeSettingsList();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: UserPrefsHelper.instance.themeModeNotifier,
      builder: (context, currentMode, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final mode in ThemeMode.values)
              QaulSettingsOptionItem(
                label: _themeLabel(l10n, mode),
                selected: mode == currentMode,
                onTap: () => UserPrefsHelper.instance.setThemeMode(mode),
              ),
          ],
        );
      },
    );
  }
}

class _SettingsPlaceholder extends StatelessWidget {
  const _SettingsPlaceholder({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: qaulSettingsItemColor(context),
        fontWeight: FontWeight.w600,
        letterSpacing: 1.8,
      ),
    );
  }
}

class _EnhancedPrivacyOptions extends StatelessWidget {
  const _EnhancedPrivacyOptions();

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) return const SizedBox.shrink();

    return const _PrivacyPolicyOption();
  }
}

class _PrivacyPolicyOption extends StatelessWidget {
  const _PrivacyPolicyOption();

  static const privacyPolicyURL =
      "https://qaul.net/legal/privacy-policy-android/";

  Future<void> _openPrivacyPolicy() async {
    final uri = Uri.parse(privacyPolicyURL);
    if (!(await canLaunchUrl(uri))) return;
    launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return DefaultTextStyle(
      maxLines: 2,
      style: Theme.of(
        context,
      ).textTheme.labelLarge!.copyWith(overflow: TextOverflow.ellipsis),
      child: InkWell(
        onTap: _openPrivacyPolicy,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              const QaulIconInk(Icons.policy),
              const SizedBox(width: 8),
              Text(l10n.androidPrivacyPolicy),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationOptions extends StatefulWidget {
  const _NotificationOptions();

  @override
  State<_NotificationOptions> createState() => _NotificationOptionsState();
}

class _NotificationOptionsState extends State<_NotificationOptions> {
  bool get _notificationsAreEnabled =>
      UserPrefsHelper.instance.chatNotificationsEnabled ||
      UserPrefsHelper.instance.publicTabNotificationsEnabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return DefaultTextStyle(
      maxLines: 2,
      style: Theme.of(
        context,
      ).textTheme.labelLarge!.copyWith(overflow: TextOverflow.ellipsis),
      child: Column(
        children: [
          _buildConfigurationOption(
            label: l10n.publicNotificationsEnabled,
            value: UserPrefsHelper.instance.publicTabNotificationsEnabled,
            onValueChanged: (val) =>
                UserPrefsHelper.instance.setPublicTabNotificationsEnabled(val),
          ),
          const SizedBox(height: 20),
          _buildConfigurationOption(
            label: l10n.chatNotificationsEnabled,
            value: UserPrefsHelper.instance.chatNotificationsEnabled,
            onValueChanged: (val) =>
                UserPrefsHelper.instance.setChatNotificationsEnabled(val),
          ),
          if (_notificationsAreEnabled) ...[
            const SizedBox(height: 20),
            _buildConfigurationOption(
              label: l10n.notifyOnlyForVerifiedUsers,
              value: UserPrefsHelper.instance.notifyOnlyForVerifiedUsers,
              onValueChanged: (val) =>
                  UserPrefsHelper.instance.setNotifyOnlyForVerifiedUsers(val),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildConfigurationOption({
    required String label,
    required bool value,
    required void Function(bool newValue) onValueChanged,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label)),
        PlatformAwareSwitch(
          value: value,
          onChanged: (val) {
            onValueChanged(val);
            setState(() {});
          },
        ),
      ],
    );
  }
}

class _NetworkOptions extends HookConsumerWidget {
  const _NetworkOptions();

  static const _transportIds = ['ble', 'lan', 'internet'];

  static const _fallbackLabels = {
    'ble': 'BLE',
    'lan': 'LAN',
    'internet': 'Internet',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transports = useState<List<NetworkTransport>>([]);
    final isLoading = useState(true);
    final updatingTransportIds = useState(<String>{});

    final refreshTransports = useCallback(() async {
      final refreshedTransports =
          await ref.read(qaulWorkerProvider).requestTransports();
      if (refreshedTransports == null || !context.mounted) return false;

      transports.value = refreshedTransports;
      return true;
    }, []);

    useEffect(() {
      var isDisposed = false;

      Future<void>(() async {
        try {
          final didRefresh = await refreshTransports();
          if (!didRefresh && !isDisposed && context.mounted) {
            _showTransportError(context);
          }
        } catch (_) {
          if (!isDisposed && context.mounted) _showTransportError(context);
        } finally {
          if (!isDisposed) isLoading.value = false;
        }
      });

      return () => isDisposed = true;
    }, const []);

    final transportsById = {
      for (final transport in transports.value) transport.id: transport,
    };
    final visibleTransportIds = _transportIds.where(
      (id) => id != 'ble' || Platform.isAndroid || Platform.isLinux || Platform.isIOS,
    );
    final l10n = AppLocalizations.of(context)!;

    return Column(
      children: [
        Padding(
          padding: _kSwitchRowsPadding,
          child: SettingsSection(
            name: l10n.connections,
            icon: const QaulIconInk(Icons.compare_arrows),
            contentEndOverhang: kQaulSwitchTrackInset,
            content: isLoading.value
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: visibleTransportIds.map((id) {
                      final transport = transportsById[id];
                      final isUpdating = updatingTransportIds.value.contains(id);
                      final canToggle = transport != null &&
                          transport.supportsRuntimeToggle &&
                          !isUpdating;

                      return _TransportOption(
                        label: transport?.label.isNotEmpty == true
                            ? transport!.label
                            : _fallbackLabels[id]!,
                        value: transport?.enabled ?? false,
                        enabled: canToggle,
                        onChanged: (value) async {
                          if (transport == null || !canToggle) return;

                          updatingTransportIds.value = {
                            ...updatingTransportIds.value,
                            id,
                          };
                          try {
                            final result = await ref
                                .read(qaulWorkerProvider)
                                .setTransportEnabled(
                                id,
                                enabled: value,
                              );

                            if (result?.success != true) {
                              if (context.mounted) {
                                _showTransportError(context, result?.error);
                              }
                              return;
                            }

                            if (!await refreshTransports() && context.mounted) {
                              _showTransportError(context);
                            }
                          } catch (_) {
                            if (context.mounted) _showTransportError(context);
                          } finally {
                            if (context.mounted) {
                              updatingTransportIds.value = {
                                ...updatingTransportIds.value.where(
                                  (updatingId) => updatingId != id,
                                ),
                              };
                            }
                          }
                        },
                      );
                    }).toList(),
                  ),
          ),
        ),
        const _InternetNodesList(),
      ],
    );
  }

  static void _showTransportError(BuildContext context, [String? error]) {
    final l10n = AppLocalizations.of(context)!;
    final message = error?.isNotEmpty == true
        ? error!
        : l10n.genericErrorMessage;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _TransportOption extends StatelessWidget {
  const _TransportOption({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(label),
          ),
        ),
        PlatformAwareSwitch(
          value: value,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}

class _InternetNodesList extends HookConsumerWidget {
  const _InternetNodesList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nodes = ref.watch(connectedNodesProvider);
    final isLoading = useState(true);

    final removeNode = useCallback((String nodeAddress) {
      final worker = ref.read(qaulWorkerProvider);
      worker.removeNode(nodeAddress);
    }, []);

    final addNode = useCallback((String nodeAddress, [String? name]) {
      final worker = ref.read(qaulWorkerProvider);
      worker.addNode(nodeAddress, name);
    }, []);

    final setNodeState = useCallback((String address, bool value) {
      final worker = ref.read(qaulWorkerProvider);
      worker.setNodeState(address, active: value);
    }, []);

    final refreshNodes = useCallback(() async {
      final worker = ref.read(qaulWorkerProvider);
      await worker.requestNodes();
    }, []);

    useEffect(() {
      var isDisposed = false;

      Future<void>(() async {
        try {
          await refreshNodes();
        } finally {
          if (!isDisposed) {
            isLoading.value = false;
          }
        }
      });

      return () => isDisposed = true;
    }, const []);

    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);

    if (isLoading.value) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(kQaulPageMargin, 24, kQaulPageMargin, 0),
        child: Align(
          alignment: Alignment.topCenter,
          child: CircularProgressIndicator(),
        ),
      );
    }

    return CronTaskDecorator(
      callback: refreshNodes,
      schedule: const Duration(milliseconds: 1000),
      child: Column(
        children: [
          QaulTable(
            titleIcon: CupertinoIcons.globe,
            title: l10n!.internetNodes,
            addRowLabel: l10n.addNodeCTA,
            rowCount: nodes.length,
            onAddRowPressed: () async {
              final res = await showDialog(
                context: context,
                builder: (_) => const _AddNodeDialog(),
              );

              if (res is! _AddNodeDialogResponse) return;

              addNode(res.address, res.name);
            },
            rowBuilder: (context, i) {
              var node = nodes[i];
              var nodeAddr = node.address;

              return ListTile(
                // The delete glyph's ink, not its tap target, ends on the
                // margin.
                contentPadding: EdgeInsetsDirectional.only(
                  start: kQaulPageMargin,
                  end: qaulEdgePadding(
                    QaulIconButton.inkInset(iconSize: _kNodeDeleteIconSize),
                  ),
                ),
                title: Text(
                  node.name.isNotEmpty && node.name != 'undefined'
                      ? node.name
                      : l10n.emptyNodeName,
                  style: textTheme.titleMedium,
                ),
                subtitle: Text(nodeAddr, style: textTheme.titleSmall),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlatformAwareSwitch(
                      value: node.isActive,
                      onChanged: (val) => setNodeState(nodeAddr, val),
                    ),
                    QaulIconButton(
                      iconSize: _kNodeDeleteIconSize,
                      icon: const Icon(CupertinoIcons.delete),
                      onPressed: () async => removeNode(nodeAddr),
                    ),
                  ],
                ),
                onTap: () async {
                  final res = await showDialog(
                    context: context,
                    builder: (_) => _AddNodeDialog(
                      ip: node.ip,
                      port: node.port,
                      name: node.name,
                      isIPv4: node.isIPv4,
                      usesQuic: node.isQuic,
                    ),
                  );

                  if (res is! _AddNodeDialogResponse) return;
                  removeNode(nodeAddr);
                  addNode(res.address, res.name);
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AddNodeDialogResponse {
  final String address;
  final String name;

  _AddNodeDialogResponse({required this.address, required this.name});
}

class _AddNodeDialog extends HookWidget {
  const _AddNodeDialog({
    this.name,
    this.ip,
    this.port,
    this.isIPv4 = true,
    this.usesQuic = true,
  });

  final String? name;
  final String? ip;
  final String? port;

  /// If [false], will be considered IPv6
  final bool isIPv4;

  /// If [true], will assume the address uses the quic protocol
  final bool usesQuic;

  _AddNodeDialogResponse _buildIPAddress({
    required String ip,
    required String port,
    required String name,
    required bool useIPv6,
    required bool useQuic,
  }) {
    var address = useIPv6 ? '/ip6/$ip' : '/ip4/$ip';
    if (useQuic) {
      address += '/udp/$port/quic-v1';
    } else {
      address += '/tcp/$port';
    }
    return _AddNodeDialogResponse(address: address, name: name);
  }

  @override
  Widget build(BuildContext context) {
    final ttheme = Theme.of(context).textTheme;

    final nameCtrl = useTextEditingController(text: name);
    final ipCtrl = useTextEditingController(text: ip);
    final portCtrl = useTextEditingController(text: port);

    final l10n = AppLocalizations.of(context)!;
    final orientation = MediaQuery.of(context).orientation;

    final isIPv6 = useState(isIPv4 == false);
    final isQuic = useState(usesQuic);

    final tcpField = useMemoized(
      () => [
        _spacer,
        Text(isQuic.value ? '/udp/' : '/tcp/', style: _fixedTextStyle),
        _spacer,
        Expanded(
          child: TextFormField(
            controller: portCtrl,
            decoration: _decoration('port', hint: '9229'),
            keyboardType: TextInputType.number,
            validator: (val) {
              if (isValidPort(val)) return null;
              return l10n.invalidPortMessage;
            },
          ),
        ),
        if (isQuic.value) ...[
          _spacer,
          Text('/quic-v1', style: _fixedTextStyle),
        ],
      ],
      [portCtrl, isQuic.value],
    );

    return Form(
      child: Builder(
        builder: (context) {
          return QaulAlertDialog(
            title: Text(l10n.addNodeCTA),
            // The switch rows reach past the margin by their tracks' inset;
            // everything else is padded here.
            contentHorizontalPadding: 0,
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: kQaulPageMargin,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // used to force the dialog to fill the available horizontal space
                        const Row(
                          mainAxisSize: MainAxisSize.max,
                          children: [SizedBox(width: double.maxFinite)],
                        ),

                        TextField(
                          autofocus: true,
                          controller: nameCtrl,
                          decoration: _decoration(l10n.name),
                          keyboardType: TextInputType.name,
                        ),
                        const SizedBox(height: 20),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isIPv6.value ? '/ip6/' : '/ip4/',
                              style: _fixedTextStyle,
                            ),
                            _spacer,
                            Expanded(
                              child: TextFormField(
                                controller: ipCtrl,
                                inputFormatters: [
                                  isIPv6.value
                                      ? IPv6TextInputFormatter()
                                      : IPv4TextInputFormatter(),
                                ],
                                decoration: _decoration(
                                  'ip',
                                  hint: isIPv6.value
                                      ? '0000:0000:0000:0000:0000:0000:0000:0000'
                                      : '000.000.000.000',
                                ),
                                validator: (v) {
                                  if (isIPv6.value
                                      ? isValidIPv6(v)
                                      : isValidIPv4(v)) {
                                    return null;
                                  }
                                  return l10n.invalidIPMessage;
                                },
                                keyboardType: isIPv6.value
                                    ? TextInputType.text
                                    : const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                enableInteractiveSelection: false,
                              ),
                            ),
                            if (orientation == Orientation.landscape)
                              ...tcpField,
                          ],
                        ),
                        if (orientation == Orientation.portrait) ...[
                          const SizedBox(height: 20),
                          Row(children: tcpField),
                        ],

                        const SizedBox(height: 8),
                        const Divider(),

                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(l10n.options, style: ttheme.titleMedium),
                        ),
                      ],
                    ),
                  ),
                  _OptionSwitch(
                    value: isIPv6.value,
                    onChanged: (v) => isIPv6.value = v,
                    label: l10n.useIpv6,
                  ),
                  _OptionSwitch(
                    value: isQuic.value,
                    onChanged: (v) => isQuic.value = v,
                    label: l10n.useQuic,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                child: Text(l10n.okDialogButton),
                onPressed: () {
                  if (Form.of(context).validate() == false) return;
                  Navigator.pop(
                    context,
                    _buildIPAddress(
                      ip: ipCtrl.text,
                      port: portCtrl.text,
                      name: nameCtrl.text,
                      useIPv6: isIPv6.value,
                      useQuic: isQuic.value,
                    ),
                  );
                },
              ),
              TextButton(
                child: Text(l10n.cancelDialogButton),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          );
        },
      ),
    );
  }

  SizedBox get _spacer => const SizedBox(width: 4, height: 4);

  TextStyle get _fixedTextStyle => TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w500,
    color: Colors.grey.shade500,
  );

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
    isDense: true,
    hintText: hint,
    labelText: label,
    border: const OutlineInputBorder(),
    contentPadding: const EdgeInsets.all(12),
    floatingLabelBehavior: FloatingLabelBehavior.always,
  );
}

/// A labelled switch row in a dialog: one toggle for screen readers, its
/// label on the margin and its track (not the switch's wider box) ending on
/// it.
class _OptionSwitch extends StatelessWidget {
  const _OptionSwitch({
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsetsDirectional.only(
        start: kQaulPageMargin,
        end: qaulEdgePadding(kQaulSwitchTrackInset),
      ),
      title: Text(label),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _StorageOptions extends HookConsumerWidget {
  const _StorageOptions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(dtnConfigurationProvider);
    final isLoading = useState(config == null);
    final isSaving = useState(false);

    useEffect(() {
      var isDisposed = false;

      Future<void>(() async {
        try {
          await ref.read(qaulWorkerProvider).getDTNConfiguration();
        } finally {
          if (!isDisposed) isLoading.value = false;
        }
      });

      return () => isDisposed = true;
    }, const []);

    final l10n = AppLocalizations.of(context)!;

    if (isLoading.value) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (config == null) return Text(l10n.genericErrorMessage);

    return _StorageSizeOption(
      title: l10n.dtnStorageSizeTitle,
      description: l10n.dtnStorageDescription,
      value: storageSizeLabel(config.totalSize),
      isSaving: isSaving.value,
      onTap: () async {
        final newSize = await showDialog<int>(
          context: context,
          builder: (_) => _DtnStorageSizeDialog(currentSize: config.totalSize),
        );
        if (newSize == null || newSize == config.totalSize) return;

        isSaving.value = true;
        try {
          final success =
              await ref.read(qaulWorkerProvider).setDTNTotalSize(newSize);
          if (!success && context.mounted) _showStorageError(context);
        } on ArgumentError catch (e) {
          if (context.mounted) {
            _showStorageError(context, e.invalidValue?.toString());
          }
        } catch (_) {
          if (context.mounted) _showStorageError(context);
        } finally {
          if (context.mounted) isSaving.value = false;
        }
      },
    );
  }

  static void _showStorageError(BuildContext context, [String? error]) {
    final l10n = AppLocalizations.of(context)!;
    final message = error?.isNotEmpty == true
        ? error!
        : l10n.genericErrorMessage;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _StorageSizeOption extends StatelessWidget {
  const _StorageSizeOption({
    required this.title,
    required this.description,
    required this.value,
    required this.isSaving,
    required this.onTap,
  });

  final String title;
  final String description;
  final String value;
  final bool isSaving;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: isSaving ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: textTheme.bodySmall?.copyWith(
                      color: qaulSettingsItemColor(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            if (isSaving)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Text(value, style: textTheme.titleMedium),
            const QaulIconInk(
              Icons.chevron_right,
              trimStart: false,
              trimEnd: true,
              inkFraction: QaulGlyphInk.chevronRight,
            ),
          ],
        ),
      ),
    );
  }
}

/// Pops with the chosen size in MB, or `null` if dismissed.
class _DtnStorageSizeDialog extends HookWidget {
  const _DtnStorageSizeDialog({required this.currentSize});

  final int currentSize;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sizeCtrl = useTextEditingController(text: '$currentSize');
    final sizeFocus = useFocusNode();
    useListenable(sizeCtrl);

    final size = int.tryParse(sizeCtrl.text);
    final error = _validate(l10n, size);
    final isPreset = _kDtnStoragePresetsMb.contains(size);

    void setSize(int value) {
      sizeCtrl.value = TextEditingValue(
        text: '$value',
        selection: TextSelection.collapsed(offset: '$value'.length),
      );
    }

    return QaulAlertDialog(
      title: Text(l10n.dtnStorageSizeTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // used to force the dialog to fill the available horizontal space
            const Row(
              mainAxisSize: MainAxisSize.max,
              children: [SizedBox(width: double.maxFinite)],
            ),
            Text(l10n.dtnStorageDescription),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _kDtnStoragePresetsMb)
                  ChoiceChip(
                    label: Text(storageSizeLabel(preset)),
                    selected: size == preset,
                    onSelected: (_) => setSize(preset),
                  ),
                ChoiceChip(
                  label: Text(l10n.dtnStorageCustomSize),
                  selected: !isPreset,
                  onSelected: (_) => sizeFocus.requestFocus(),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: sizeCtrl,
              focusNode: sizeFocus,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(
                  '$_kDtnStorageMaxMb'.length,
                ),
              ],
              decoration: InputDecoration(
                isDense: true,
                suffixText: 'MB',
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.all(12),
                errorText: error,
                helperText: l10n.dtnStorageDefaultHint(
                  storageSizeLabel(_kDtnStorageDefaultMb),
                ),
              ),
            ),
            if (error == null && size! < currentSize) ...[
              const SizedBox(height: 12),
              Text(
                l10n.dtnStorageLowerWarning,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: size == _kDtnStorageDefaultMb
              ? null
              : () => setSize(_kDtnStorageDefaultMb),
          child: Text(l10n.resetToDefault),
        ),
        TextButton(
          child: Text(l10n.cancelDialogButton),
          onPressed: () => Navigator.pop(context),
        ),
        TextButton(
          onPressed: error == null && size != currentSize
              ? () => Navigator.pop(context, size)
              : null,
          child: Text(l10n.saveButton),
        ),
      ],
    );
  }

  static String? _validate(AppLocalizations l10n, int? size) {
    if (size == null || size < _kDtnStorageMinMb) {
      return l10n.dtnStorageMinError(storageSizeLabel(_kDtnStorageMinMb));
    }
    if (size > _kDtnStorageMaxMb) {
      return l10n.dtnStorageMaxError(storageSizeLabel(_kDtnStorageMaxMb));
    }
    return null;
  }
}

class _AndroidBackgroundExecutionContent extends StatelessWidget {
  const _AndroidBackgroundExecutionContent();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.backgroundExecutionDialog1),
        const SizedBox(height: 16),
        Text(l10n.backgroundExecutionDialog2),
        const SizedBox(height: 16),
        Text(l10n.backgroundExecutionDialog3),
      ],
    );
  }
}
