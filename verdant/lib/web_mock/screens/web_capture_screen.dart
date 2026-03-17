import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../web_models.dart';

class WebCaptureScreen extends StatefulWidget {
  const WebCaptureScreen({
    super.key,
    required this.args,
  });

  final WebCaptureArgs args;

  @override
  State<WebCaptureScreen> createState() => _WebCaptureScreenState();
}

class _WebCaptureScreenState extends State<WebCaptureScreen> {
  final ImagePicker _picker = ImagePicker();
  bool _isPicking = false;
  bool _wasCancelled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pickImage();
    });
  }

  Future<void> _pickImage() async {
    if (_isPicking) {
      return;
    }

    setState(() {
      _isPicking = true;
      _wasCancelled = false;
    });

    try {
      final source = widget.args.source == WebCaptureSource.camera
          ? ImageSource.camera
          : ImageSource.gallery;

      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 95,
        maxWidth: 2048,
        maxHeight: 2048,
      );

      if (!mounted) {
        return;
      }

      if (picked == null) {
        setState(() {
          _wasCancelled = true;
        });
        return;
      }

      final bytes = await picked.readAsBytes();
      if (!mounted) {
        return;
      }

      _goToProcessing(bytes);
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open browser image picker. Continue with demo mode.',
          ),
        ),
      );
      setState(() {
        _wasCancelled = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isPicking = false;
        });
      }
    }
  }

  void _goToProcessing(Uint8List? bytes) {
    Navigator.pushReplacementNamed(
      context,
      '/processing',
      arguments: WebProcessingArgs(
        source: widget.args.source,
        outcome: widget.args.outcome,
        imageBytes: bytes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sourceLabel =
        widget.args.source == WebCaptureSource.camera ? 'camera' : 'gallery';

    return Scaffold(
      appBar: AppBar(title: const Text('Capture Leaf')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (_isPicking) ...<Widget>[
                CircularProgressIndicator(color: Colors.green.shade700),
                const SizedBox(height: 16),
                Text('Opening $sourceLabel...'),
              ] else ...<Widget>[
                Icon(
                  Icons.image_search_rounded,
                  size: 68,
                  color: Colors.green.shade700,
                ),
                const SizedBox(height: 12),
                Text(
                  _wasCancelled
                      ? 'No image selected.'
                      : 'Pick a leaf image to continue.',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _pickImage,
                  child: Text(
                    widget.args.source == WebCaptureSource.camera
                        ? 'Open Camera Again'
                        : 'Open Gallery Again',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => _goToProcessing(null),
                  child: const Text('Continue with Demo Image'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Back'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
