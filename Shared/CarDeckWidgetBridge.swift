import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// 主 App 写完 App Group 快照后调用，让桌面组件尽快刷新。
@objcMembers
final class CarDeckWidgetBridge: NSObject {
    private static func reloadTimelines() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
    @objc static func reload() {
        reloadTimelines()
    }
}
