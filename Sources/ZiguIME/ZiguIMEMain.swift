import AppKit
import InputMethodKit

/// 字骨 macOS 系统级输入法入口（IMKServer）。
/// 配合 Info.plist 中的 InputMethodConnectionName 与 InputMethodServerControllerClass 启动。
@main
enum ZiguIMEMain {
    private static var server: IMKServer?

    static func main() {
        let app = NSApplication.shared
        let bundleID = Bundle.main.bundleIdentifier ?? "com.chobijaeyu.inputmethod.Zigu"
        let connectionName = (Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String)
            ?? "Zigu_1_Connection"

        server = IMKServer(name: connectionName, bundleIdentifier: bundleID)
        app.run()
    }
}
