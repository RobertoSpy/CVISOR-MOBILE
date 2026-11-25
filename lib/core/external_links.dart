import 'package:url_launcher/url_launcher.dart';

/// Opens a link outside the app (an announcement's link, a CV, a mail address).
Future<void> openExternal(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}
