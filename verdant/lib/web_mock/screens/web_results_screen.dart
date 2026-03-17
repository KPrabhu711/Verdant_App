import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../screens/buy_options_screen.dart';
import '../../widgets/confidence_badge.dart';
import '../../widgets/disease_card_widget.dart';
import '../web_models.dart';

class WebResultsScreen extends StatelessWidget {
  const WebResultsScreen({
    super.key,
    required this.args,
  });

  final WebResultsArgs args;

  @override
  Widget build(BuildContext context) {
    final classification = args.classificationResult;
    final info = args.diseaseInfo;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analysis Result'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Share',
            onPressed: () => _shareResult(classification, info),
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.green.shade700,
        onPressed: () {
          Navigator.pushNamed(
            context,
            '/buy-options',
            arguments: BuyOptionsScreenArgs(
              label: classification.topLabel ?? 'healthy',
              conditionName: classification.displayName ?? 'Condition',
            ),
          );
        },
        icon: const Icon(Icons.shopping_bag_rounded),
        label: const Text('Buy Solutions'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.blue.shade100),
              ),
              padding: const EdgeInsets.all(12),
              child: const Text(
                'Mock demo mode: diagnosis is simulated for Chrome UI testing.',
              ),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  colors: <Color>[
                    _typeColor(info.type),
                    _typeColor(info.type).withValues(alpha: 0.82),
                  ],
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: Text(
                classification.displayName ?? 'Condition',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: Center(
                    child: ConfidenceBadge(
                      confidence: classification.topConfidence ?? 0,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: args.imageBytes == null
                              ? Container(
                                  color: Colors.grey.shade200,
                                  child: const Icon(
                                      Icons.photo_size_select_actual),
                                )
                              : Image.memory(args.imageBytes!,
                                  fit: BoxFit.cover),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DiseaseCardWidget(info: info),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                label: Text(_severityText(info.severity)),
                backgroundColor:
                    _severityColor(info.severity).withValues(alpha: 0.2),
                labelStyle: TextStyle(
                  color: _severityColor(info.severity),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareResult(dynamic classification, dynamic info) async {
    final actions =
        (info.immediateActions as List<dynamic>).take(2).join('\n- ');
    final text = '''
Verdant (Mock Demo) Diagnosis

Condition: ${classification.displayName}
Confidence: ${((classification.topConfidence ?? 0) * 100).toStringAsFixed(1)}%

Top actions:
- $actions
''';
    await Share.share(text);
  }

  static Color _typeColor(String type) {
    switch (type) {
      case 'healthy':
        return Colors.green.shade700;
      case 'pest':
        return Colors.orange.shade800;
      case 'nutrient_deficiency':
        return Colors.yellow.shade700;
      default:
        return Colors.red.shade700;
    }
  }

  static String _severityText(String severity) {
    final value = severity.toLowerCase();
    if (value == 'low') {
      return 'Low Risk';
    }
    if (value == 'high') {
      return 'High Risk';
    }
    return 'Medium Risk';
  }

  static Color _severityColor(String severity) {
    final value = severity.toLowerCase();
    if (value == 'low') {
      return Colors.green.shade700;
    }
    if (value == 'high') {
      return Colors.red.shade700;
    }
    return Colors.orange.shade800;
  }
}
