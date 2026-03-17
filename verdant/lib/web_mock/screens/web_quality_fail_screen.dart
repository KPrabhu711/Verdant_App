import 'package:flutter/material.dart';

import '../../widgets/retake_tips_widget.dart';
import '../web_models.dart';

class WebQualityFailScreen extends StatelessWidget {
  const WebQualityFailScreen({
    super.key,
    required this.args,
  });

  final WebQualityFailArgs args;

  @override
  Widget build(BuildContext context) {
    final result = args.qualityResult;

    return Scaffold(
      appBar: AppBar(title: const Text('Retake Needed')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SizedBox(height: 8),
            Icon(
              Icons.warning_amber_rounded,
              size: 84,
              color: Colors.amber.shade800,
            ),
            const SizedBox(height: 12),
            Text(
              _reasonTitle(result.failReason),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              result.userMessage ?? 'Please retake with a clearer image.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Card(
              color: Colors.amber.shade50,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                    result.retakeTip ?? 'Try a close-up photo in good light.'),
              ),
            ),
            const SizedBox(height: 10),
            const RetakeTipsWidget(),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                Navigator.pushReplacementNamed(
                  context,
                  '/capture',
                  arguments: WebCaptureArgs(
                    source: args.source,
                    outcome: args.outcome,
                  ),
                );
              },
              child: const Text('Try Again'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                Navigator.pushNamedAndRemoveUntil(
                    context, '/', (route) => false);
              },
              child: const Text('Back to Home'),
            ),
          ],
        ),
      ),
    );
  }

  String _reasonTitle(dynamic reason) {
    final value = reason?.toString() ?? '';
    if (value.contains('tooSmall')) {
      return 'Image Too Small';
    }
    if (value.contains('blurry')) {
      return 'Image Is Blurry';
    }
    if (value.contains('tooDark')) {
      return 'Image Too Dark';
    }
    if (value.contains('tooBright')) {
      return 'Image Too Bright';
    }
    if (value.contains('glare')) {
      return 'Glare Detected';
    }
    return 'Image Quality Issue';
  }
}
