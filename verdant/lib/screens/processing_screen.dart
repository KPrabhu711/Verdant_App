import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

import '../models/quality_result.dart';
import '../services/classifier_service.dart';
import '../services/pipeline_service.dart';
import 'quality_fail_screen.dart';
import 'results_screen.dart';

class ProcessingScreenArgs {
  const ProcessingScreenArgs({required this.imageFile});

  final File imageFile;
}

class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({super.key, required this.args});

  final ProcessingScreenArgs args;

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  final PipelineService _pipelineService = PipelineService();

  static const List<String> _steps = <String>[
    'Checking image quality...',
    'Finding leaf region...',
    'Analyzing disease...',
    'Getting expert advice...',
  ];

  Timer? _statusTimer;
  int _currentStep = 0;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _startStatusSequence();
    _runPipeline();
  }

  void _startStatusSequence() {
    _statusTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_currentStep < _steps.length - 1) {
        setState(() {
          _currentStep++;
        });
      }
    });
  }

  Future<void> _runPipeline() async {
    try {
      final result = await _pipelineService.run(widget.args.imageFile);
      if (!mounted || _navigated) {
        return;
      }

      _navigated = true;
      _statusTimer?.cancel();

      switch (result.status) {
        case PipelineStatus.qualityFail:
          final fallbackReason =
              result.qualityFailReason ?? QualityFailReason.blurry;
          final templated = QualityResult.failed(fallbackReason);
          final qualityResult = QualityResult(
            passed: false,
            failReason: fallbackReason,
            userMessage: result.qualityMessage ?? templated.userMessage,
            retakeTip: templated.retakeTip,
          );
          Navigator.pushReplacementNamed(
            context,
            '/quality-fail',
            arguments: QualityFailScreenArgs(qualityResult: qualityResult),
          );
          break;
        case PipelineStatus.confident:
          Navigator.pushReplacementNamed(
            context,
            '/results',
            arguments: ResultsScreenArgs(pipelineResult: result),
          );
          break;
      }
    } on ModelLoadException catch (error) {
      if (!mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: const Text('Model Error'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(error.userMessage),
              if (kDebugMode) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'Debug details:',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  error.debugCause,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                SystemNavigator.pop();
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not process image. Please try with a clearer photo.',
          ),
        ),
      );
      Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
    }
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _pipelineService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SpinKitFadingCircle(color: Colors.green.shade700, size: 64),
              const SizedBox(height: 24),
              ...List<Widget>.generate(_steps.length, (index) {
                final isActive = index == _currentStep;
                final isDone = index < _currentStep;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        isDone
                            ? Icons.check_circle
                            : (isActive
                                ? Icons.hourglass_top_rounded
                                : Icons.radio_button_unchecked),
                        size: 18,
                        color: isDone || isActive
                            ? Colors.green.shade700
                            : Colors.grey.shade500,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _steps[index],
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive
                                  ? Colors.green.shade800
                                  : Colors.grey.shade700,
                            ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
