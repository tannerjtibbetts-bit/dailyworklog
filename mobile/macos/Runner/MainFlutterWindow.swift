import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // A comfortable size for the app's screens, centred on the screen.
    self.setContentSize(NSSize(width: 1000, height: 860))
    self.minSize = NSSize(width: 420, height: 600)
    self.title = "Daily Work Log"
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
