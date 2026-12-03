import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'api_service.dart';
import 'ocr_platform_io.dart'
    if (dart.library.js_interop) 'ocr_platform_web.dart' as ocr_platform;

class OcrResult {
  final String rawText;
  final String cleanedText;
  final String? imageBase64;
  final bool cancelled;

  const OcrResult({
    required this.rawText,
    required this.cleanedText,
    this.imageBase64,
    this.cancelled = false,
  });

  const OcrResult.cancelled()
      : rawText = '',
        cleanedText = '',
        imageBase64 = null,
        cancelled = true;
}

class OcrService {
  final ImagePicker _picker;
  final ApiService _apiService;

  OcrService({ImagePicker? picker, ApiService? apiService})
      : _picker = picker ?? ImagePicker(),
        _apiService = apiService ?? ApiService();

  Future<OcrResult> scanLabel(
    BuildContext context,
    ImageSource source, {
    String cropTitle = 'Crop Ingredients Area',
    Color toolbarColor = const Color(0xFFC85A7C),
  }) {
    return ocr_platform.scanLabelPlatform(
      context,
      _picker,
      _apiService,
      source,
      cropTitle: cropTitle,
      toolbarColor: toolbarColor,
    );
  }

  /// Cleans raw OCR text from cosmetic product labels into comma-separated INCI tokens.
  static String cleanIngredientText(String rawText) {
    if (rawText.trim().isEmpty) return '';

    var text = rawText;

    final headerRegex = RegExp(
      r'(?<![A-Za-z])(?:ingredients|[iİI][çÇc][iİI]ndek[iİI]ler|inci)(?![A-Za-z])\s*[:\-]?\s*',
      caseSensitive: false,
    );
    final headerMatch = headerRegex.firstMatch(text);
    if (headerMatch != null && headerMatch.start < 120) {
      text = text.substring(headerMatch.end);
    }

    text = text.replaceAll(RegExp(r'-\s*\r?\n\s*'), '');
    text = text.replaceAll(RegExp(r'[•·●▪|]'), ', ');

    if (text.contains(',')) {
      text = text.replaceAll(RegExp(r'\r?\n+'), ' ');
    } else {
      text = text.replaceAll(RegExp(r'\r?\n+'), ', ');
    }

    text = text.replaceAll(RegExp(r'\s+'), ' ');
    text = text.replaceAll(RegExp(r'\s*,\s*'), ', ');
    text = text.replaceAll(RegExp(r'(,\s*){2,}'), ', ');
    text = text.trim();
    text = text.replaceAll(RegExp(r'^[,;:\.\s]+|[,;:\.\s]+$'), '');

    return text;
  }
}
