import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/api_constants.dart';
import 'core/app_strings.dart';
import 'core/app_theme.dart';
import 'providers/analysis_provider.dart';
import 'providers/auth_provider.dart';
import 'screens/dashboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConstants.loadSavedConfig();
  runApp(const CosmeticXaiApp());
}

class CosmeticXaiApp extends StatelessWidget {
  final bool skipSplashInit;

  const CosmeticXaiApp({super.key, this.skipSplashInit = false});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(
          create: (_) {
            final theme = ThemeProvider();
            if (!skipSplashInit) {
              theme.loadSavedTheme();
            }
            return theme;
          },
        ),
        ChangeNotifierProvider(
          create: (_) {
            final auth = AuthProvider();
            if (!skipSplashInit) {
              auth.initSession();
            }
            return auth;
          },
        ),
        ChangeNotifierProvider(create: (_) => AnalysisProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) => MaterialApp(
          title: 'CosmeticXAI',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeProvider.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 350),
          themeAnimationCurve: Curves.easeInOutCubic,
          home: const DashboardScreen(),
        ),
      ),
    );
  }
}
