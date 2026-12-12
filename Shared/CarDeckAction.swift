import AppIntents
import Foundation

/// 一张表定义全部控车动作。加动作只改这里一行，执行管线不用动。
@available(iOS 17.0, *)
enum CarDeckAction: String, AppEnum {
    case lock
    case unlock
    case trunkOpen
    case trunkClose
    case windowClose
    case windowOpen
    case windowSlit
    case sunroofLift
    case sunroofClose
    case airOn
    case airOff
    case findCar
    case whistle
    case flashLight
    case engineStart
    case engineStop
    case toggleLock
    case toggleTrunk
    case toggleAir
    case toggleSunroof

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "CarDeck 动作")

    static var caseDisplayRepresentations: [CarDeckAction: DisplayRepresentation] = [
        .lock: DisplayRepresentation(title: "锁车"),
        .unlock: DisplayRepresentation(title: "解锁"),
        .trunkOpen: DisplayRepresentation(title: "开尾门"),
        .trunkClose: DisplayRepresentation(title: "关尾门"),
        .windowClose: DisplayRepresentation(title: "关窗"),
        .windowOpen: DisplayRepresentation(title: "开窗"),
        .windowSlit: DisplayRepresentation(title: "车窗留缝"),
        .sunroofLift: DisplayRepresentation(title: "天窗起翘"),
        .sunroofClose: DisplayRepresentation(title: "关天窗"),
        .airOn: DisplayRepresentation(title: "开空调"),
        .airOff: DisplayRepresentation(title: "关空调"),
        .findCar: DisplayRepresentation(title: "寻车"),
        .whistle: DisplayRepresentation(title: "鸣笛"),
        .flashLight: DisplayRepresentation(title: "闪灯"),
        .engineStart: DisplayRepresentation(title: "启动发动机"),
        .engineStop: DisplayRepresentation(title: "关闭发动机"),
        .toggleLock: DisplayRepresentation(title: "门锁开关"),
        .toggleTrunk: DisplayRepresentation(title: "尾门开关"),
        .toggleAir: DisplayRepresentation(title: "空调开关"),
        .toggleSunroof: DisplayRepresentation(title: "天窗开关")
    ]

    /// 真正下发给 TBOX 的指令名（官方抓包口径）。
    var code: String {
        switch self {
        case .lock: return "LockDoor"
        case .unlock: return "UnLockDoor"
        case .trunkOpen: return "OpenTrunk"
        case .trunkClose: return "CloseTrunk"
        case .windowClose: return "CloseWindow"
        case .windowOpen: return "OpenWindow"
        case .windowSlit: return "WindowSlit"
        case .sunroofLift: return "SkyWindowLiftUp"
        case .sunroofClose: return "CloseDormer"
        case .airOn: return "OpenAir"
        case .airOff: return "CloseAir"
        case .findCar: return "RemoteSearchCar"
        case .whistle: return "Whistle"
        case .flashLight: return "FlashLight"
        case .engineStart: return "OpenEngine"
        case .engineStop: return "CloseEngine"
        case .toggleLock: return "LockDoor"
        case .toggleTrunk: return "OpenTrunk"
        case .toggleAir: return "OpenAir"
        case .toggleSunroof: return "SkyWindowLiftUp"
        }
    }

    var title: String {
        switch self {
        case .lock: return "已闭锁"
        case .unlock: return "已解锁"
        case .trunkOpen: return "已开启尾门"
        case .trunkClose: return "已关闭尾门"
        case .windowClose: return "已关窗"
        case .windowOpen: return "已开窗"
        case .windowSlit: return "已留缝"
        case .sunroofLift: return "天窗已起翘"
        case .sunroofClose: return "天窗已关闭"
        case .airOn: return "已开空调"
        case .airOff: return "已关空调"
        case .findCar: return "已寻车"
        case .whistle: return "已鸣笛"
        case .flashLight: return "已闪灯"
        case .engineStart: return "已启动发动机"
        case .engineStop: return "已关闭发动机"
        case .toggleLock: return "门锁"
        case .toggleTrunk: return "尾门"
        case .toggleAir: return "空调"
        case .toggleSunroof: return "天窗"
        }
    }

    var shortTitle: String {
        switch self {
        case .lock: return "锁车"
        case .unlock: return "解锁"
        case .trunkOpen: return "开尾门"
        case .trunkClose: return "关尾门"
        case .windowClose: return "关窗"
        case .windowOpen: return "开窗"
        case .windowSlit: return "留缝"
        case .sunroofLift: return "天窗起翘"
        case .sunroofClose: return "关天窗"
        case .airOn: return "开空调"
        case .airOff: return "关空调"
        case .findCar: return "寻车"
        case .whistle: return "鸣笛"
        case .flashLight: return "闪灯"
        case .engineStart: return "启动发动机"
        case .engineStop: return "关闭发动机"
        case .toggleLock: return "门锁开关"
        case .toggleTrunk: return "尾门开关"
        case .toggleAir: return "空调开关"
        case .toggleSunroof: return "天窗开关"
        }
    }

    /// 开关类：执行前必须拉一次实时车况判方向，不吃旧快照。
    var isToggle: Bool {
        switch self {
        case .toggleLock, .toggleTrunk, .toggleAir, .toggleSunroof: return true
        default: return false
        }
    }

    /// 按实时车况决定这次真正要下发的动作。
    func resolved(locked: Bool, trunkOpen: Bool, acOn: Bool, sunroofOpen: Bool) -> CarDeckAction {
        switch self {
        case .toggleLock: return locked ? .unlock : .lock
        case .toggleTrunk: return trunkOpen ? .trunkClose : .trunkOpen
        case .toggleAir: return acOn ? .airOff : .airOn
        case .toggleSunroof: return sunroofOpen ? .sunroofClose : .sunroofLift
        default: return self
        }
    }

    /// 空调默认参数，仅 airOn 用得上。
    var defaultAir: [String: Any]? {
        self == .airOn ? ["temperature": 24, "windPower": 3, "airModel": 1] : nil
    }
}
