import '../routes.dart';
import 'settings_home.dart';
import 'settings_pages.dart';

/// Routes ported by the settings track.
void registerSettingsScreens() {
  screens.addAll({
    '/settings': (s) => const SettingsHomeScreen(),
    '/settings/change-password': (s) => const ChangePasswordScreen(),
    '/settings/cookies': (s) => const CookiesScreen(),
    '/settings/export': (s) => const ExportScreen(),
    '/settings/sessions': (s) => const SessionsScreen(),
    '/settings/terms': (s) => const TermsScreen(),
  });
}
