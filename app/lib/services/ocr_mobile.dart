import 'dart:io' show Platform;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

final bool ocrAvailable = Platform.isAndroid || Platform.isIOS;

/// Reads the text of a photo on the phone. Lines are joined from top to bottom.
Future<String> readReceiptText(String path) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    final lines = [for (final block in result.blocks) ...block.lines];
    lines.sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));

    // ML Kit often splits "Total" and its amount, so words at the same height become one row again.
    final rows = <List<TextLine>>[];
    for (final line in lines) {
      final middle = line.boundingBox.center.dy;
      if (rows.isNotEmpty && middle < rows.last.first.boundingBox.bottom && middle > rows.last.first.boundingBox.top) {
        rows.last.add(line);
      } else {
        rows.add([line]);
      }
    }
    return rows.map((row) {
      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      return row.map((l) => l.text).join(' ');
    }).join('\n');
  } finally {
    await recognizer.close();
  }
}
