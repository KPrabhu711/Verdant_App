import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import 'processing_screen.dart';

enum CaptureSource { camera, gallery }

class CaptureScreenArgs {
  const CaptureScreenArgs({required this.source});

  final CaptureSource source;
}

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, required this.args});

  final CaptureScreenArgs args;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pickImage();
    });
  }

  Future<void> _pickImage() async {
    if (_running) {
      return;
    }

    setState(() {
      _running = true;
    });

    try {
      final granted = await _ensurePermission();
      if (!granted) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Camera permission is required to take a photo.'),
          ),
        );
        Navigator.pop(context);
        return;
      }

      final source = widget.args.source == CaptureSource.camera
          ? ImageSource.camera
          : ImageSource.gallery;

      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 95,
        maxWidth: 4096,
        maxHeight: 4096,
      );

      if (!mounted) {
        return;
      }

      if (picked == null) {
        Navigator.pop(context);
        return;
      }

      Navigator.pushReplacementNamed(
        context,
        '/processing',
        arguments: ProcessingScreenArgs(imageFile: File(picked.path)),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open image source. Please try again.'),
        ),
      );
      Navigator.pop(context);
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
        });
      }
    }
  }

  Future<bool> _ensurePermission() async {
    if (widget.args.source != CaptureSource.camera) {
      return true;
    }

    final status = await Permission.camera.request();
    return status.isGranted;
  }

  @override
  Widget build(BuildContext context) {
    final sourceLabel =
        widget.args.source == CaptureSource.camera ? 'camera' : 'gallery';

    return Scaffold(
      appBar: AppBar(title: const Text('Capture Leaf')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              CircularProgressIndicator(color: Colors.green.shade700),
              const SizedBox(height: 16),
              Text(
                'Opening $sourceLabel...',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Please keep one leaf in clear view.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
