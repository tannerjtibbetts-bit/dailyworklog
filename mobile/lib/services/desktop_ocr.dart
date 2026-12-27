// Reading the text in a picture on a computer, with the reader built into Windows (Windows.Media.Ocr)
// or the Mac (Vision). Works offline, like the phone app's reader. See windows/runner/ocr.cpp and
// macos/Runner/MainFlutterWindow.swift.
import 'package:flutter/services.dart';

/// One line of text and where it is in the picture, in pixels.
class OcrLine {
  final String text;
  final double left, top, right, bottom;
  const OcrLine(this.text, this.left, this.top, this.right, this.bottom);
}

class DesktopOcr {
  DesktopOcr._();

  static const _channel = MethodChannel('dailyworklog/ocr');

  /// The lines of text in the picture at [path], top to bottom. Throws if this computer can't read text.
  static Future<List<OcrLine>> read(String path) async {
    final raw = await _channel.invokeListMethod<Object?>('read', {'path': path}) ?? const [];
    final lines = [
      for (final o in raw)
        if (o is Map)
          OcrLine(
            '${o['text'] ?? ''}',
            (o['l'] as num).toDouble(),
            (o['t'] as num).toDouble(),
            (o['r'] as num).toDouble(),
            (o['b'] as num).toDouble(),
          ),
    ]..removeWhere((l) => l.text.trim().isEmpty);
    return lines;
  }
}
