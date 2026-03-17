import 'package:flutter/material.dart';

import '../models/quality_result.dart';
import '../widgets/retake_tips_widget.dart';
import 'capture_screen.dart';

class QualityFailScreenArgs {
  const QualityFailScreenArgs({required this.qualityResult});

  final QualityResult qualityResult;
}

class QualityFailScreen extends StatelessWidget {
  const QualityFailScreen({super.key, required this.args});

  final QualityFailScreenArgs args;

  @override
  Widget build(BuildContext context) {
    final qualityResult = args.qualityResult;
    final failReason = qualityResult.failReason;
    final title = failReason?.title ?? 'Image Quality Issue';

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
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              qualityResult.userMessage ?? 'Please retake with better quality.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            Card(
              color: Colors.amber.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  qualityResult.retakeTip ??
                      'Try a close-up photo with one leaf in clear light.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const RetakeTipsWidget(),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () {
                Navigator.pushReplacementNamed(
                  context,
                  '/capture',
                  arguments: const CaptureScreenArgs(
                    source: CaptureSource.camera,
                  ),
                );
              },
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}
