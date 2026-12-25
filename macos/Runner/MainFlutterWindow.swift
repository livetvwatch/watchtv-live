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

    super.awakeFromNib()
  }
}
