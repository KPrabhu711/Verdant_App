import 'package:flutter/material.dart';

import '../web_models.dart';

class WebHomeScreen extends StatefulWidget {
  const WebHomeScreen({super.key});

  @override
  State<WebHomeScreen> createState() => _WebHomeScreenState();
}

class _WebHomeScreenState extends State<WebHomeScreen> {
  DemoOutcome _outcome = DemoOutcome.auto;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF0D1511), Color(0xFF131F19)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 8),
                Icon(
                  Icons.eco_rounded,
                  size: 76,
                  color: Colors.green.shade700,
                ),
                const SizedBox(height: 10),
                Text(
                  'Verdant Web Demo',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Run the rice-diagnosis app flow in mock mode on Chrome.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 18),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Demo Scenario',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: DemoOutcome.values
                              .map(
                                (outcome) => ChoiceChip(
                                  label: Text(_labelForOutcome(outcome)),
                                  selected: _outcome == outcome,
                                  onSelected: (_) {
                                    setState(() {
                                      _outcome = outcome;
                                    });
                                  },
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _ActionButton(
                  icon: Icons.camera_alt_rounded,
                  label: 'Take Photo',
                  subLabel: 'Try browser camera for rice leaf capture',
                  onTap: () => _openCapture(WebCaptureSource.camera),
                ),
                const SizedBox(height: 10),
                _ActionButton(
                  icon: Icons.photo_library_rounded,
                  label: 'Upload from Gallery',
                  subLabel: 'Pick a rice leaf image from your computer',
                  onTap: () => _openCapture(WebCaptureSource.gallery),
                ),
                const SizedBox(height: 12),
                Card(
                  color: Colors.amber.shade50,
                  child: const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'This web mode uses simulated AI results for UI testing only.\n'
                      'Real disease inference runs on Android/iOS with TensorFlow Lite.',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openCapture(WebCaptureSource source) {
    Navigator.pushNamed(
      context,
      '/capture',
      arguments: WebCaptureArgs(source: source, outcome: _outcome),
    );
  }

  String _labelForOutcome(DemoOutcome outcome) {
    switch (outcome) {
      case DemoOutcome.auto:
        return 'Auto';
      case DemoOutcome.qualityFail:
        return 'Quality Fail';
      case DemoOutcome.confident:
        return 'Confident';
    }
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.subLabel,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.green.shade100,
                child: Icon(icon, color: Colors.green.shade800),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(subLabel),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
