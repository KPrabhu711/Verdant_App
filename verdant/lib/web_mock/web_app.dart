import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../screens/buy_options_screen.dart';
import 'screens/web_capture_screen.dart';
import 'screens/web_home_screen.dart';
import 'screens/web_processing_screen.dart';
import 'screens/web_quality_fail_screen.dart';
import 'screens/web_results_screen.dart';
import 'web_models.dart';

class VerdantWebDemoApp extends StatelessWidget {
  const VerdantWebDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Verdant Web Demo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      initialRoute: '/',
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/':
            return MaterialPageRoute<void>(
              builder: (_) => const WebHomeScreen(),
            );
          case '/capture':
            final args = settings.arguments;
            final routeArgs = args is WebCaptureArgs
                ? args
                : const WebCaptureArgs(
                    source: WebCaptureSource.gallery,
                    outcome: DemoOutcome.auto,
                  );
            return MaterialPageRoute<void>(
              builder: (_) => WebCaptureScreen(args: routeArgs),
            );
          case '/processing':
            final args = settings.arguments;
            if (args is! WebProcessingArgs) {
              return _errorRoute('Missing processing details for demo run.');
            }
            return MaterialPageRoute<void>(
              builder: (_) => WebProcessingScreen(args: args),
            );
          case '/quality-fail':
            final args = settings.arguments;
            if (args is! WebQualityFailArgs) {
              return _errorRoute('Quality details were not found.');
            }
            return MaterialPageRoute<void>(
              builder: (_) => WebQualityFailScreen(args: args),
            );
          case '/results':
            final args = settings.arguments;
            if (args is! WebResultsArgs) {
              return _errorRoute('Result details are missing.');
            }
            return MaterialPageRoute<void>(
              builder: (_) => WebResultsScreen(args: args),
            );
          case '/buy-options':
            final args = settings.arguments;
            if (args is! BuyOptionsScreenArgs) {
              return _errorRoute('Buy options details are missing.');
            }
            return MaterialPageRoute<void>(
              builder: (_) => BuyOptionsScreen(args: args),
            );
          default:
            return _errorRoute('Route not found: ${settings.name}');
        }
      },
    );
  }

  MaterialPageRoute<void> _errorRoute(String message) {
    return MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Verdant Web Demo')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              message,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
