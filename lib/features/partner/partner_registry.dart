import '../routes.dart';
import 'partner_account.dart';
import 'partner_month.dart';
import 'partner_offer.dart';
import 'partner_parts.dart';
import 'partner_scanner.dart';

/// Hooks every screen of the partner area (`/partener/*`) to its route.
void registerPartnerScreens() {
  screens.addAll({
    '/partener': (_) => const PartnerHomeScreen(),
    '/partener/scaneaza': (_) => const PartnerScanScreen(),
    '/partener/statistici': (_) => const PartnerStatsScreen(),
    '/partener/raport': (_) => const PartnerReportScreen(),
    '/partener/cont': (_) => const PartnerAccountScreen(),
    '/partener/cont/oferta': (_) => const PartnerOfferScreen(),
  });
}
