import 'package:flutter/material.dart';

import 'config/app_theme.dart';
import 'models/quality_result.dart';
import 'screens/buy_options_screen.dart';
import 'screens/capture_screen.dart';
import 'screens/home_screen.dart';
import 'screens/processing_screen.dart';
import 'screens/quality_fail_screen.dart';
import 'screens/results_screen.dart';

class VerdantApp extends StatelessWidget {
  const VerdantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Verdant',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      initialRoute: '/',
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/':
            return MaterialPageRoute<void>(builder: (_) => const HomeScreen());
          case '/capture':
            final args = settings.arguments;
            final routeArgs = args is CaptureScreenArgs
                ? args
                : const CaptureScreenArgs(source: CaptureSource.camera);
            return MaterialPageRoute<void>(
              builder: (_) => CaptureScreen(args: routeArgs),
            );
          case '/processing':
            final args = settings.arguments;
            if (args is! ProcessingScreenArgs) {
              return _errorScreenRoute('Missing image for processing.');
            }
            return MaterialPageRoute<void>(
              builder: (_) => ProcessingScreen(args: args),
            );
          case '/quality-fail':
            final args = settings.arguments;
            if (args is QualityFailScreenArgs) {
              return MaterialPageRoute<void>(
                builder: (_) => QualityFailScreen(args: args),
              );
            }
            if (args is QualityResult) {
              return MaterialPageRoute<void>(
                builder: (_) => QualityFailScreen(
                  args: QualityFailScreenArgs(qualityResult: args),
                ),
              );
            }
            return _errorScreenRoute('Quality check details were not found.');
          case '/results':
            final args = settings.arguments;
            if (args is! ResultsScreenArgs) {
              return _errorScreenRoute('Result data is missing.');
            }
            return MaterialPageRoute<void>(
              builder: (_) => ResultsScreen(args: args),
            );
          case '/buy-options':
            final args = settings.arguments;
            if (args is! BuyOptionsScreenArgs) {
              return _errorScreenRoute('Condition details are missing.');
            }
            return MaterialPageRoute<void>(
              builder: (_) => BuyOptionsScreen(args: args),
            );
          default:
            return _errorScreenRoute('Page not found: ${settings.name}');
        }
      },
    );
  }

  MaterialPageRoute<void> _errorScreenRoute(String message) {
    return MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Verdant')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(message, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
