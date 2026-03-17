import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:share_plus/share_plus.dart';

import '../models/classification_result.dart';
import '../models/disease_info.dart';
import '../services/groq_service.dart';
import '../services/pipeline_service.dart';
import '../widgets/confidence_badge.dart';
import '../widgets/disease_card_widget.dart';
import 'buy_options_screen.dart';

class ResultsScreenArgs {
  const ResultsScreenArgs({required this.pipelineResult});

  final PipelineResult pipelineResult;
}

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key, required this.args});

  final ResultsScreenArgs args;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  final GroqService _groqService = GroqService();

  DiseaseInfo? _diseaseInfo;
  bool _isLoading = true;
  bool _apiKeyMissing = false;
  Uint8List? _cropBytes;

  @override
  void initState() {
    super.initState();
    final crop = widget.args.pipelineResult.leafCrop;
    if (crop != null) {
      _cropBytes = Uint8List.fromList(img.encodeJpg(crop, quality: 92));
    }
    _loadDiseaseInfo();
  }

  Future<void> _loadDiseaseInfo() async {
    final result = widget.args.pipelineResult.classificationResult;
    if (result == null ||
        result.topLabel == null ||
        result.displayName == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    if (!_groqService.isConfigured) {
      setState(() {
        _apiKeyMissing = true;
        _isLoading = false;
        _diseaseInfo = DiseaseInfo.fallback(displayName: result.displayName!);
      });
      return;
    }

    final info = await _groqService.getDiseaseInfo(
      result.topLabel!,
      result.displayName!,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isLoading = false;
      _diseaseInfo = info;
    });

    if (info.isFallback) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not load detailed info - showing basic guidance',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final classification = widget.args.pipelineResult.classificationResult;
    final displayName = classification?.displayName ?? 'Condition';
    final type = _diseaseInfo?.type ?? _inferType(classification?.topLabel);
    final headerColor = _typeColor(type);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analysis Result'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Share',
            onPressed: classification == null
                ? null
                : () => _shareResult(classification),
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      floatingActionButton: classification?.topLabel == null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: Colors.green.shade700,
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  '/buy-options',
                  arguments: BuyOptionsScreenArgs(
                    label: classification!.topLabel!,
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
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  colors: <Color>[
                    headerColor,
                    headerColor.withValues(alpha: 0.82),
                  ],
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: Text(
                displayName,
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
                      confidence: classification?.topConfidence ?? 0,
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
                          child: _cropBytes == null
                              ? Container(
                                  color: Colors.grey.shade200,
                                  child: const Icon(
                                    Icons.image_not_supported_outlined,
                                  ),
                                )
                              : Image.memory(_cropBytes!, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_apiKeyMissing) _buildMissingApiBanner(context),
            if (_isLoading)
              _buildGroqSkeleton()
            else if (_diseaseInfo != null)
              DiseaseCardWidget(info: _diseaseInfo!),
            if (!_isLoading && _diseaseInfo != null) ...<Widget>[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  label: Text(_severityText(_diseaseInfo!.severity)),
                  backgroundColor: _severityColor(
                    _diseaseInfo!.severity,
                  ).withValues(alpha: 0.2),
                  labelStyle: TextStyle(
                    color: _severityColor(_diseaseInfo!.severity),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMissingApiBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.amber.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.info_outline, color: Colors.amber.shade900),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Groq API key not configured - disease details unavailable',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('Configure API Key'),
                          content: const Text(
                            'Create a .env file in project root with:\n\nGROQ_API_KEY=your_key_here',
                          ),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      );
                    },
                    child: const Text('Learn More'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroqSkeleton() {
    return Column(
      children: List<Widget>.generate(4, (index) {
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  height: 16,
                  width: 180,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  height: 12,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 12,
                  width: index.isEven ? 220 : 260,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Future<void> _shareResult(ClassificationResult classification) async {
    final actions =
        _diseaseInfo?.immediateActions.take(2).toList() ?? const <String>[];
    final tips = actions.isEmpty
        ? 'Consult nearest KVK for treatment recommendation.'
        : actions.join('\n- ');

    final text = '''
Verdant Plant Diagnosis

Condition: ${classification.displayName}
Confidence: ${((classification.topConfidence ?? 0) * 100).toStringAsFixed(1)}%

Top actions:
- $tips
''';
    await Share.share(text);
  }

  String _inferType(String? label) {
    final lower = label?.toLowerCase() ?? '';
    if (lower.contains('healthy')) {
      return 'healthy';
    }
    if (lower.contains('deficiency')) {
      return 'nutrient_deficiency';
    }
    const pestKeywords = <String>[
      'rice_hispa',
      'hispa',
      'stem_borer',
      'leaf_folder',
      'caseworm',
    ];
    if (pestKeywords.any(lower.contains)) {
      return 'pest';
    }
    return 'disease';
  }

  Color _typeColor(String type) {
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

  String _severityText(String severity) {
    final s = severity.toLowerCase();
    if (s == 'low') return 'Low Risk';
    if (s == 'high') return 'High Risk';
    return 'Medium Risk';
  }

  Color _severityColor(String severity) {
    final s = severity.toLowerCase();
    if (s == 'low') return Colors.green.shade700;
    if (s == 'high') return Colors.red.shade700;
    return Colors.orange.shade800;
  }
}
