import Cocoa
import FlutterMacOS
import Vision

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Opens filling the screen (the app zooms itself to suit); a smaller centred window if there's no screen info.
    self.setContentSize(NSSize(width: 1000, height: 860))
    self.minSize = NSSize(width: 420, height: 600)
    self.title = "Daily Work Flow"
    self.center()
    if let screen = NSScreen.main {
      self.setFrame(screen.visibleFrame, display: true)
    }

    RegisterGeneratedPlugins(registry: flutterViewController)
    TextReader.register(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// Reads the text in a picture with the Mac's own reader (Vision), for the "dailyworklog/ocr" channel
/// (lib/services/desktop_ocr.dart). Lines come back top to bottom, with their box in pixels.
enum TextReader {
  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "dailyworklog/ocr", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "read" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
        result(FlutterError(code: "bad_args", message: "No picture given", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let answer = read(path)
        DispatchQueue.main.async { result(answer) }
      }
    }
  }

  private static func read(_ path: String) -> Any {
    guard let image = NSImage(contentsOfFile: path),
      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    else {
      return FlutterError(code: "ocr_failed", message: "Couldn't open the picture", details: nil)
    }
    let w = Double(cg.width)
    let h = Double(cg.height)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    do {
      try VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
    } catch {
      return FlutterError(code: "ocr_failed", message: error.localizedDescription, details: nil)
    }
    var lines: [[String: Any]] = []
    for o in request.results ?? [] {
      guard let text = o.topCandidates(1).first?.string else { continue }
      let b = o.boundingBox  // 0...1, origin at the bottom left
      lines.append([
        "text": text,
        "l": b.minX * w,
        "t": (1 - b.maxY) * h,
        "r": b.maxX * w,
        "b": (1 - b.minY) * h,
      ])
    }
    lines.sort { ($0["t"] as! Double) < ($1["t"] as! Double) }
    return lines
  }
}
