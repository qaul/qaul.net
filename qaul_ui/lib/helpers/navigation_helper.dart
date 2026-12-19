import 'package:flutter/cupertino.dart';

import '../decorators/deeplink_decorator.dart';
import '../screens/about_screen.dart';
import '../screens/create_account_screen.dart';
import '../screens/file_history_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/license_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/splash_screen.dart';
import '../screens/support_screen.dart';

class NavigationHelper {
  static const initial = '/';
  static const createAccount = '/createAccount';
  static const home = '/home';
  static const settings = '/settings';
  static const about = '/about';
  static const license = '/license';
  static const support = '/support';
  static const fileHistory = '/fileHistory';

  /// Clears the stack rather than replacing the top route: auth screens are
  /// pushed over the landing page, and back from home must not reveal it.
  static void enterHome(BuildContext context) =>
      Navigator.pushNamedAndRemoveUntil(context, home, (_) => false);

  static Route<T> _buildRoute<T>(
    final RouteSettings settings,
    final WidgetBuilder page,
  ) => CupertinoPageRoute(builder: page, settings: settings);

  static Route<dynamic> onGenerateRoute(final RouteSettings s) {
    Widget routeWidget = const SizedBox.shrink();
    switch (s.name) {
      case initial:
        routeWidget = PopScope(canPop: false, child: SplashScreen());
        break;
      case createAccount:
        routeWidget = CreateAccountScreen();
        break;
      case home:
        // WillPopScope handled in build method of HomeScreen -> Custom behavior
        routeWidget = const DeepLinkWrapper(child: HomeScreen());
        break;
      case settings:
        routeWidget = const SettingsScreen();
        break;
      case about:
        routeWidget = const AboutScreen();
        break;
      case license:
        routeWidget = const LicenseScreen();
        break;
      case support:
        routeWidget = const SupportScreen();
        break;
      case fileHistory:
        routeWidget = const FileHistoryScreen();
        break;
      default:
        throw ArgumentError.value(
          s.name,
          'Route name',
          'Handle this route in NavigationHelper.',
        );
    }

    return _buildRoute(s, (context) => routeWidget);
  }
}
