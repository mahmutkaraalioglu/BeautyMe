import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../screens/label_camera_screen.dart';
import 'api_service.dart';
import 'ocr_service.dart';

Future<OcrResult> scanLabelPlatform(
  BuildContext context,
  ImagePicker picker,
  ApiService apiService,
  ImageSource source, {
  required String cropTitle,
  required Color toolbarColor,
}) async {
  // 1. Open our own in-app Camera or Gallery screen (both have explicit Back buttons!)
  final String? imagePath = await Navigator.of(context).push<String?>(
    MaterialPageRoute(
      builder: (_) => source == ImageSource.camera
          ? LabelCameraScreen(
              cropTitle: cropTitle,
              toolbarColor: toolbarColor,
            )
          : GalleryScanScreen(
              picker: picker,
              cropTitle: cropTitle,
              toolbarColor: toolbarColor,
            ),
    ),
  );

  if (imagePath == null || imagePath.isEmpty) {
    return const OcrResult.cancelled();
  }

  final rawBytes = await File(imagePath).readAsBytes();
  final croppedB64 = base64Encode(rawBytes);

  final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
  File? enhancedTempFile;

  try {
    // 2. Pass 1: Run ML Kit on the captured/cropped RGB image
    final rawInput = InputImage.fromFilePath(imagePath);
    final recognizedRaw = await textRecognizer.processImage(rawInput);
    final textPass1 = _extractOrderedLines(recognizedRaw);
    final cleanPass1 = OcrService.cleanIngredientText(
      textPass1.isNotEmpty ? textPass1 : recognizedRaw.text.trim(),
    );

    // 3. Pass 2: Also run ML Kit on the local-CLAHE enhanced image (helps shadowed curved edges)
    String cleanPass2 = '';
    try {
      final enhancedBytes = await apiService.enhanceImageForOcr(rawBytes);
      if (enhancedBytes != null) {
        enhancedTempFile = File('${imagePath}_clahe.jpg');
        await enhancedTempFile.writeAsBytes(enhancedBytes, flush: true);
        final enhInput = InputImage.fromFilePath(enhancedTempFile.path);
        final recognizedEnh = await textRecognizer.processImage(enhInput);
        final textPass2 = _extractOrderedLines(recognizedEnh);
        cleanPass2 = OcrService.cleanIngredientText(
          textPass2.isNotEmpty ? textPass2 : recognizedEnh.text.trim(),
        );
      }
    } catch (_) {}

    final combinedClean = [cleanPass1, cleanPass2]
        .where((s) => s.trim().isNotEmpty)
        .join(', ');

    return OcrResult(
      rawText: textPass1,
      cleanedText: combinedClean,
      imageBase64: croppedB64,
    );
  } finally {
    await textRecognizer.close();
    if (enhancedTempFile != null) {
      try {
        await enhancedTempFile.delete();
      } catch (_) {}
    }
  }
}

String _extractOrderedLines(RecognizedText recognized) {
  final allLines = <TextLine>[];
  for (final block in recognized.blocks) {
    allLines.addAll(block.lines);
  }
  if (allLines.isEmpty) return '';

  allLines.sort(
      (a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));

  final rows = <List<TextLine>>[];
  for (final line in allLines) {
    if (rows.isEmpty) {
      rows.add([line]);
    } else {
      final lastRow = rows.last;
      final avgY = lastRow
              .map((l) => l.boundingBox.center.dy)
              .reduce((a, b) => a + b) /
          lastRow.length;
      final avgH =
          lastRow.map((l) => l.boundingBox.height).reduce((a, b) => a + b) /
              lastRow.length;
      if ((line.boundingBox.center.dy - avgY).abs() <= avgH * 0.65) {
        lastRow.add(line);
      } else {
        rows.add([line]);
      }
    }
  }

  final orderedRowStrings = <String>[];
  for (final row in rows) {
    row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
    orderedRowStrings.add(row.map((l) => l.text.trim()).join(' '));
  }
  return orderedRowStrings.join('\n').trim();
}
