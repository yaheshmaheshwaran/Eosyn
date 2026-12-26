import Cocoa
import FlutterMacOS

/// Keep in step with `Sidebar.width` in sidebar.dart.
private let sidebarWidth: CGFloat = 248

class MainFlutterWindow: NSWindow {
  private var displayChannel: FlutterMethodChannel?
  private var menuChannel: FlutterMethodChannel?
  private var vaultChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    flutterViewController.backgroundColor = .clear  // lets the glass behind the sidebar show through
    // The Flutter view must be the window's own content: inside another view, clicks never reach it.
    self.contentViewController = flutterViewController
    addSidebarGlass(behind: flutterViewController.view)

    // Native macOS look: the sidebar runs under a transparent title bar (like Mail or Notes).
    self.title = "Eosyn"
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.styleMask.insert(.fullSizeContentView)
    self.isOpaque = false
    self.backgroundColor = .clear

    // Open at a comfortable size, and never shrink below what the layout needs.
    self.minSize = NSSize(width: 820, height: 560)
    self.setContentSize(NSSize(width: 1120, height: 760))
    self.center()
    self.setFrameAutosaveName("EosynMainWindow")  // remembers size and position between launches

    RegisterGeneratedPlugins(registry: flutterViewController)
    shareDisplaySettings(with: flutterViewController)
    menuChannel = FlutterMethodChannel(
      name: "eosyn/menu", binaryMessenger: flutterViewController.engine.binaryMessenger)
    vaultChannel = KeyVault.register(with: flutterViewController.engine.binaryMessenger)
    self.initialFirstResponder = flutterViewController.view

    super.awakeFromNib()
  }

  /// "Settings…" in the app menu.
  @objc func openSettings(_ sender: Any?) {
    menuChannel?.invokeMethod("settings", arguments: nil)
  }

  /// Tells the app about Reduce Motion, Reduce Transparency and Increase Contrast.
  private func shareDisplaySettings(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(name: "eosyn/display", binaryMessenger: controller.engine.binaryMessenger)
    let current = { () -> [String: Bool] in
      let workspace = NSWorkspace.shared
      return [
        "reduceMotion": workspace.accessibilityDisplayShouldReduceMotion,
        "reduceTransparency": workspace.accessibilityDisplayShouldReduceTransparency,
        "increaseContrast": workspace.accessibilityDisplayShouldIncreaseContrast,
      ]
    }
    channel.setMethodCallHandler { call, result in
      call.method == "get" ? result(current()) : result(FlutterMethodNotImplemented)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
    ) { _ in channel.invokeMethod("changed", arguments: current()) }
    displayChannel = channel
  }

  /// Puts the system's glass behind the left edge of the Flutter view, where the sidebar is.
  private func addSidebarGlass(behind content: NSView) {
    // Blurs the desktop behind the window. Follows light/dark and Reduce Transparency by itself.
    let material = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: sidebarWidth, height: content.bounds.height))
    material.material = .sidebar
    material.blendingMode = .behindWindow
    material.state = .followsWindowActiveState
    material.autoresizingMask = [.height]
    content.addSubview(material, positioned: .below, relativeTo: nil)

    if #available(macOS 26.0, *) {
      let glass = NSGlassEffectView(frame: material.frame)
      glass.cornerRadius = 0
      glass.autoresizingMask = [.height]
      content.addSubview(glass, positioned: .above, relativeTo: material)
    }
  }
}
