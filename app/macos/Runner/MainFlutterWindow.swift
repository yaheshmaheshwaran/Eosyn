import Cocoa
import FlutterMacOS

/// Keep in step with `Sidebar.width` in sidebar.dart.
private let sidebarWidth: CGFloat = 248

class MainFlutterWindow: NSWindow {
  private var displayChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    flutterViewController.backgroundColor = .clear  // lets the glass behind the sidebar show through
    self.contentViewController = GlassSidebarViewController(content: flutterViewController)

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
    self.initialFirstResponder = flutterViewController.view

    super.awakeFromNib()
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
}

/// Puts the system's glass behind the left edge of the Flutter view, where the sidebar is.
private class GlassSidebarViewController: NSViewController {
  private let content: NSViewController

  init(content: NSViewController) {
    self.content = content
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 1120, height: 760))

    // Blurs the desktop behind the window. Follows light/dark and Reduce Transparency by itself.
    let material = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: sidebarWidth, height: root.bounds.height))
    material.material = .sidebar
    material.blendingMode = .behindWindow
    material.state = .followsWindowActiveState
    material.autoresizingMask = [.height]
    root.addSubview(material)

    if #available(macOS 26.0, *) {
      let glass = NSGlassEffectView(frame: material.frame)
      glass.cornerRadius = 0
      glass.autoresizingMask = [.height]
      root.addSubview(glass)
    }

    addChild(content)
    content.view.frame = root.bounds
    content.view.autoresizingMask = [.width, .height]
    root.addSubview(content.view)
    view = root
  }
}
