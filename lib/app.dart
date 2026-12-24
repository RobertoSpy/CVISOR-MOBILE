import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/i18n.dart';
import 'core/theme/tokens.dart';
import 'core/theme/type.dart';
import 'router.dart';
import 'core/session.dart';
import 'core/environment.dart';
import 'core/dev_tools.dart';
import 'core/api/api.dart';
import 'core/api/offline.dart';
import 'core/ui/connection_strip.dart';

class CvisorApp extends ConsumerStatefulWidget {
  const CvisorApp({super.key});
  @override
  ConsumerState<CvisorApp> createState() => _CvisorAppState();
}

class _CvisorAppState extends ConsumerState<CvisorApp> with WidgetsBindingObserver {
  DateTime? _lastResume;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); }
  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); super.dispose(); }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (api.keepsOffline) {
      if (state == AppLifecycleState.resumed) {
        api.connection.start();
        if (api.connection.value != Link.online) api.connection.check();
      } else if (state == AppLifecycleState.paused) {
        api.connection.stop();
      }
    }
    if (state != AppLifecycleState.resumed || !ref.read(sessionProvider).signedIn) return;
    final now = DateTime.now();
    if (_lastResume != null && now.difference(_lastResume!).inSeconds < 5) return;
    _lastResume = now;
    ref.read(sessionProvider.notifier).refresh();
    revalidateAll();
  }
  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final locale = ref.watch(dictProvider.select((d) => d.locale));
    return MaterialApp.router(
      title: 'CVISOR',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      scrollBehavior: kIsWeb
          ? const MaterialScrollBehavior().copyWith(
              dragDevices: {...const MaterialScrollBehavior().dragDevices, PointerDeviceKind.mouse},
            )
          : null,
      locale: Locale(locale),
      supportedLocales: const [Locale('ro'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: Pa.ground,
        colorScheme: ColorScheme.fromSeed(seedColor: Pa.b600, primary: Pa.b600, surface: Colors.white),
        fontFamily: PaType.sans,
        textTheme: const TextTheme().apply(bodyColor: Pa.ink, displayColor: Pa.ink),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        // Confirmation boxes look like the rest of CVisor, not stock Material.
        dialogTheme: DialogThemeData(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          titleTextStyle: PaType.disp(20, height: 1.2),
        ),
        textSelectionTheme: const TextSelectionThemeData(cursorColor: Pa.b600, selectionColor: Pa.b200, selectionHandleColor: Pa.b600),
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        }),
      ),
      builder: (context, child) {
        final app = AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Pa.ground),
          child: api.keepsOffline ? ConnectionStrip(child: child ?? const SizedBox()) : child ?? const SizedBox(),
        );
        // A compile-time constant: a build without DEV_TOOLS=true does not contain the switcher at all.
        return devToolsEnabled ? DevSwitcherOverlay(child: app) : app;
      },
    );
  }
}
