class AppConstants {
  // Classifier
  static const String modelPath = 'assets/models/classifier_mnv3.tflite';
  static const String labelMapPath = 'assets/data/label_map.json';
  static const int inputSize = 224;
  static const bool runDualInference = true;
  static const double fullImageOverrideMargin = 0.08;

  // Abstention
  static const double confidenceThreshold = 0.65;
  static const double marginThreshold = 0.15;

  // Quality gate
  static const double blurThreshold = 100.0;
  static const double minBrightness = 40.0;
  static const double maxBrightness = 220.0;
  static const double glareRatio = 0.25;
  static const int minImageSize = 224;

  // Groq
  static const String groqEndpoint =
      'https://api.groq.com/openai/v1/chat/completions';
  static const String groqModel = 'llama-3.3-70b-versatile';
  static const int groqMaxTokens = 1200;
  static const int groqTimeoutSeconds = 30;

  // Assets
  static const String catalogPath = 'assets/data/catalog.json';

  // Limits
  static const int maxImageSizeBytes = 10 * 1024 * 1024;
  static const int maxImageLongSide = 2048;

  // Support
  static const String kvkHelpline = 'tel:18001801551';
  static const String agriShopMapsQuery =
      'https://www.google.com/maps/search/?api=1&query=agriculture+shop+near+me';
}
