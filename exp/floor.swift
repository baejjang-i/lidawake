// 하한선 측정용: 메뉴 막대 아이콘만 있는 최소 앱 (Swift)
import Cocoa
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.title = "L"
    app.run()
    _ = item
}
