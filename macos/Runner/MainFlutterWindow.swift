import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.minSize = NSSize(width: 820, height: 600)
    if windowFrame.width < 1100 || windowFrame.height < 720 {
      self.setContentSize(NSSize(width: 1100, height: 720))
    }
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "watchtv/fullscreen",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] (call, result) in
      guard let self = self else {
        result(nil)
        return
      }
      if call.method == "toggleFullscreen" {
        if let args = call.arguments as? [String: Any], let enable = args["enable"] as? Bool {
          let isFull = self.styleMask.contains(.fullScreen)
          if enable != isFull {
            self.toggleFullScreen(nil)
          }
        } else {
          self.toggleFullScreen(nil)
        }
        result(nil)
      } else if call.method == "isFullscreen" {
        let isFull = self.styleMask.contains(.fullScreen)
        result(isFull)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}
