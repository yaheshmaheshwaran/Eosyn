import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Native macOS look: the sidebar runs under a transparent title bar (like Mail or Notes).
    self.title = "Eosyn"
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.styleMask.insert(.fullSizeContentView)

    // Open at a comfortable size, and never shrink below what the layout needs.
    self.minSize = NSSize(width: 820, height: 560)
    self.setContentSize(NSSize(width: 1120, height: 760))
    self.center()
    self.setFrameAutosaveName("EosynMainWindow")  // remembers size and position between launches

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
