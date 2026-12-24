import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'app.dart';
import 'core/api/api.dart';
import 'core/i18n.dart';
import 'core/session.dart';
import 'core/environment.dart';
import 'core/verify_hook_stub.dart' if (dart.library.js_interop) 'core/verify_hook.dart';
import 'features/registry.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppEnvironment.current.validate();
  // Layout checks against the web app read the semantics tree from the DOM (tool/verify).
  if (const bool.fromEnvironment('VERIFY')) installVerifyHook();
  await initializeDateFormatting('ro');
  await initializeDateFormatting('en');
  registerScreens();
  await api.init();
  if (api.keepsOffline) api.connection.start();
  // Pictures stay in memory only while they are of use: half of Flutter's default is plenty for a list of cards.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 50 << 20;
  DictNotifier.initial = await loadDict(await savedLocale());
  final container = ProviderContainer();
  bindContainer(container);
  runApp(UncontrolledProviderScope(container: container, child: const CvisorApp()));
}
