import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

typedef OcrText = ({String original, String rows});

abstract class OcrService {
  Future<OcrText> extractText(String imagePath);
}

class MlKitOcrService implements OcrService {
  @override
  Future<OcrText> extractText(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(imagePath));
      return (original: result.text, rows: _rebuildRows(result));
    } finally {
      await recognizer.close();
    }
  }

  /// ML Kit returns columns as separate blocks (names, then prices). Group text
  /// lines that sit at the same height so "Milk Tea" and "RM 680.0" share a row.
  String _rebuildRows(RecognizedText result) {
    final lines = <TextLine>[
      for (final b in result.blocks) ...b.lines,
    ];
    if (lines.isEmpty) return result.text;
    lines.sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));

    final rows = <List<TextLine>>[];
    for (final l in lines) {
      if (rows.isNotEmpty) {
        final row = rows.last;
        final cy = row.map((e) => e.boundingBox.center.dy).reduce((a, b) => a + b) / row.length;
        if ((l.boundingBox.center.dy - cy).abs() < l.boundingBox.height * 0.5) {
          row.add(l);
          continue;
        }
      }
      rows.add([l]);
    }
    return rows.map((r) {
      r.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      return r.map((e) => e.text).join('  ');
    }).join('\n');
  }
}