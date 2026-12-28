import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'providers/app_state_provider.dart';
import 'screens/home_shell_screen.dart';
import 'screens/welcome_offline_screen.dart';
import 'services/secure_local_storage.dart';
import 'theme/cumbre_villonaco_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // 1. Almacenamiento offline cifrado AES-256 (Keystore / Keychain)
  await SecureLocalStorage.init();

  // 2. Supabase (no bloquea arranque si el peregrino está sin señal)
  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabasePublishableKey,
    );
  } catch (_) {
    // La app sigue operando 100% offline con datos GPX embebidos y caché AES-256.
  }

  final appState = AppStateProvider();
  await appState.bootstrap();

  runApp(
    ChangeNotifierProvider<AppStateProvider>.value(
      value: appState,
      child: const CisneGoApp(),
    ),
  );
}

class CisneGoApp extends StatelessWidget {
  const CisneGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();

    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'EC'), Locale('es')],
      theme: CumbreVillonacoTheme.build(
        isDark: false,
        seniorMode: state.seniorMode,
      ),
      darkTheme: CumbreVillonacoTheme.build(
        isDark: true,
        seniorMode: state.seniorMode,
      ),
      themeMode: state.dawnDarkMode ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final scale = state.seniorMode ? 1.22 : 1.0;
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(scale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: state.onboardingCompleted
          ? const HomeShellScreen()
          : const WelcomeOfflineScreen(),
    );
  }
}
