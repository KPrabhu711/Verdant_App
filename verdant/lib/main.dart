import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app_bootstrap_mobile.dart'
    if (dart.library.html) 'app_bootstrap_web.dart' as bootstrap;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // App still works with fallback disease guidance.
  }

  runApp(bootstrap.createApp());
}
