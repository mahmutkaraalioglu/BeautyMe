import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'api_service.dart';
import 'ocr_service.dart';

/// Web / iOS Safari PWA implementation: picks photo via browser camera or photo library
/// and sends it directly to the server-side RapidOCR (PaddleOCR v4) + CosIng normalizer.
Future<OcrResult> scanLabelPlatform(
  BuildContext context,
  ImagePicker picker,
  ApiService apiService,
  ImageSource source, {
  required String cropTitle,
  required Color toolbarColor,
}) async {
  final XFile? image = await picker.pickImage(
    source: source,
    maxWidth: 1800,
    imageQuality: 90,
  );
  if (image == null) {
    return const OcrResult.cancelled();
  }

  final bytes = await image.readAsBytes();
  if (bytes.isEmpty) {
    return const OcrResult.cancelled();
  }

  return OcrResult(
    rawText: '',
    cleanedText: '',
    imageBase64: base64Encode(bytes),
  );
}
