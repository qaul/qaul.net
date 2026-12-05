import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:qaul_rpc/qaul_rpc.dart';

import '../../decorators/cron_task_decorator.dart';
import '../../decorators/qaul_navbar_decorator.dart';
import '../../providers/providers.dart';
import '../../stores/stores.dart';
import 'dynamic_network/dynamic_network_screen.dart';
import 'tabs/tab.dart';
import 'user_account_screen.dart';

class HomeScreen extends HookConsumerWidget {
  const HomeScreen() : super(key: widgetKey);

  static const widgetKey = ValueKey('HomeScreen');

  bool get _isMobile => Platform.isIOS || Platform.isAndroid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(defaultUserProvider);
    if (user == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    final tabCtrl = ref.read(homeScreenControllerProvider.notifier);

    final gotoToPubTab = useCallback(() => tabCtrl.goToTab(TabType.public), []);

    final disablePageViewScroll = useState(false);

    return PopScope(
      onPopInvokedWithResult: (_, _) async {
        if (Platform.isAndroid) gotoToPubTab();
      },
      // Polled here rather than in the chat tab: the PageView only builds the
      // chat tab once it is visited, so the navbar's unread counter would
      // never update for chats received before then.
      child: CronTaskDecorator(
        schedule: const Duration(milliseconds: 2500),
        callback: () {
          if (ref.read(chatRoomsSearchProvider).isActive) return;
          ref.read(chatRoomsStoreProvider.notifier).pollChatRoomsAndInvites();
        },
        child: Scaffold(
          body: QaulNavBarDecorator(
            child: (key) => PageView(
              key: key,
              controller: tabCtrl.controller(),
              allowImplicitScrolling: true,
              onPageChanged: tabCtrl.setTabFromPageIndex,
              physics: !disablePageViewScroll.value && _isMobile
                  ? const PageScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              children: [
                const UserAccountScreen(),
                BaseTab.public(disablePageViewScroll: disablePageViewScroll),
                BaseTab.users(),
                BaseTab.chat(),
                const DynamicNetworkScreen(),
                // BaseTab.network(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
