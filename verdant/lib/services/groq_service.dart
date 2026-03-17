import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import '../config/app_constants.dart';
import '../models/disease_info.dart';

class GroqApiKeyMissingException implements Exception {
  const GroqApiKeyMissingException();

  @override
  String toString() {
    return 'Groq API key not configured. Add GROQ_API_KEY to .env.';
  }
}

class GroqService {
  static const String _endpoint = AppConstants.groqEndpoint;
  static const String _model = AppConstants.groqModel;

  GroqService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  bool get isConfigured {
    final apiKey = dotenv.env['GROQ_API_KEY']?.trim() ?? '';
    return apiKey.isNotEmpty;
  }

  Future<DiseaseInfo> getDiseaseInfo(String label, String displayName) async {
    final apiKey = dotenv.env['GROQ_API_KEY']?.trim() ?? '';
    if (apiKey.isEmpty) {
      throw const GroqApiKeyMissingException();
    }

    final payload = <String, dynamic>{
      'model': _model,
      'temperature': 0.2,
      'max_tokens': AppConstants.groqMaxTokens,
      'messages': <Map<String, String>>[
        <String, String>{
          'role': 'user',
          'content': _buildPrompt(label, displayName),
        },
      ],
    };

    try {
      final response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: AppConstants.groqTimeoutSeconds));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return DiseaseInfo.fallback(
          displayName: displayName,
          detail:
              'Detailed expert guidance is currently unavailable. Check your network and try again.',
        );
      }

      final raw = jsonDecode(response.body);
      if (raw is! Map<String, dynamic>) {
        return DiseaseInfo.fallback(
          displayName: displayName,
          detail: 'Unable to decode expert response. Showing basic guidance.',
        );
      }

      final content = _extractAssistantContent(raw);
      final sanitized = _sanitizeJson(content);
      final parsed = jsonDecode(sanitized);

      if (parsed is Map<String, dynamic>) {
        return DiseaseInfo.fromJson(parsed);
      }

      if (parsed is Map) {
        return DiseaseInfo.fromJson(
          parsed.map((key, value) => MapEntry(key.toString(), value)),
        );
      }

      return DiseaseInfo.fallback(
        displayName: displayName,
        detail:
            'Could not parse expert guidance. Showing basic recommendations.',
      );
    } on TimeoutException {
      return DiseaseInfo.fallback(
        displayName: displayName,
        detail:
            'Request timed out. Please check network and consult local KVK for urgent cases.',
      );
    } on SocketException {
      return DiseaseInfo.fallback(
        displayName: displayName,
        detail:
            'No internet connection detected. Showing basic guidance for now.',
      );
    } on FormatException {
      return DiseaseInfo.fallback(
        displayName: displayName,
        detail:
            'Response format was invalid. Showing basic guidance until details load correctly.',
      );
    } catch (_) {
      return DiseaseInfo.fallback(
        displayName: displayName,
        detail:
            'Could not load detailed info. Use local agricultural guidance and consult KVK.',
      );
    }
  }

  String _extractAssistantContent(Map<String, dynamic> responseJson) {
    final choices = responseJson['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map<String, dynamic>) {
        final message = first['message'];
        if (message is Map<String, dynamic>) {
          final content = message['content'];
          if (content is String) {
            return content;
          }
        }
      }
    }
    throw const FormatException(
      'Groq response missing choices[0].message.content',
    );
  }

  String _sanitizeJson(String input) {
    var output = input.trim();

    output = output.replaceAll(
      RegExp(r'^```json\s*', caseSensitive: false),
      '',
    );
    output = output.replaceAll(RegExp(r'^```\s*', caseSensitive: false), '');
    output = output.replaceAll(RegExp(r'\s*```$'), '');
    output = output.trim();

    final firstBrace = output.indexOf('{');
    final lastBrace = output.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace != -1 && lastBrace > firstBrace) {
      output = output.substring(firstBrace, lastBrace + 1);
    }

    return output;
  }

  String _buildPrompt(String label, String displayName) {
    return '''
You are an expert agricultural scientist and plant pathologist specializing in Indian rice (paddy) farming conditions.

A MobileNetV3 image classifier has identified the following condition in a crop:
- Condition: $displayName
- Label key: $label

Respond ONLY with a valid JSON object - no markdown, no backticks, no preamble. Use exactly this structure:

{
  "display_name": "Human-readable condition name",
  "crop": "Affected crop name (rice/general)",
  "type": "disease | pest | nutrient_deficiency | healthy",
  "symptoms": ["symptom 1", "symptom 2", "symptom 3"],
  "causes": "Brief explanation of what causes this condition",
  "how_to_confirm": "Simple field test or visual inspection tip a farmer can do",
  "immediate_actions": ["action 1", "action 2", "action 3"],
  "treatment": {
    "organic": ["organic treatment option 1", "option 2"],
    "chemical": {
      "active_ingredient": "Generic active ingredient category (NOT brand names)",
      "formulation_type": "e.g. wettable powder, emulsifiable concentrate",
      "dosage": "e.g. 2ml per liter water, 15L sprayer coverage"
    }
  },
  "safety_note": "PPE and safe application guidance",
  "prevention": ["prevention tip 1", "tip 2"],
  "when_to_escalate": "Describe situations when the farmer should consult a KVK/agri expert",
  "severity": "low | medium | high",
  "season_risk": "When this condition is most common"
}

Important rules:
- Never recommend specific brand names for pesticides
- Always prioritize organic/biological solutions before chemical
- Keep language simple - a farmer with basic literacy should understand it
- All treatment info must be accurate for Indian farming conditions
''';
  }
}
