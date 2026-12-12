import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/select_lenses_screen.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  runApp(const CoinFiveApp());
}

class CoinFiveApp extends StatefulWidget {
  const CoinFiveApp({super.key});

  @override
  State<CoinFiveApp> createState() => _CoinFiveAppState();
}

class _CoinFiveAppState extends State<CoinFiveApp>
    with WidgetsBindingObserver {
  final AppState _appState = AppState();
  bool _showingSplashOverlay = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appState.init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _appState.pendingSwapReturn) {
      // Allow a brief window for Solana confirmation before diffing wallet balances.
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          _appState.syncWalletTrades(fromResume: true);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appState,
      builder: (context, _) {
        return MaterialApp(
          title: 'CoinFive',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: _appState.themeMode,
          home: Builder(
            builder: (navContext) {
              if (!_appState.initialized) {
                return Scaffold(
                  body: Center(
                    child: CircularProgressIndicator(
                      color: navContext.palette.accent,
                    ),
                  ),
                );
              }

              if (!_appState.splashDismissed || _showingSplashOverlay) {
                return SplashScreen(
                  appState: _appState,
                  onContinue: (dontShowAgain) async {
                    await _appState.dismissSplash(dontShowAgain: dontShowAgain);
                    if (mounted) {
                      setState(() => _showingSplashOverlay = false);
                    }
                  },
                  onOpenLensSelector: () {
                    setState(() => _showingSplashOverlay = false);
                    Navigator.of(navContext).push(
                      MaterialPageRoute<void>(
                        builder: (ctx) => SelectLensesScreen(
                          appState: _appState,
                          isModal: true,
                          onSaved: () => Navigator.pop(ctx),
                        ),
                      ),
                    );
                  },
                  onOpenQuickCheck: () {
                    Navigator.of(navContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ScanScreen(appState: _appState),
                      ),
                    );
                  },
                );
              }

              if (!_appState.onboardingDone) {
                return SelectLensesScreen(
                  appState: _appState,
                  onSaved: () {},
                );
              }

              return HomeScreen(
                appState: _appState,
                onOpenLensSelector: () {
                  Navigator.of(navContext).push(
                    MaterialPageRoute<void>(
                      builder: (ctx) => SelectLensesScreen(
                        appState: _appState,
                        isModal: true,
                        onSaved: () => Navigator.pop(ctx),
                      ),
                    ),
                  );
                },
                onOpenSplash: () {
                  setState(() => _showingSplashOverlay = true);
                },
              );
            },
          ),
        );
      },
    );
  }
}
