import Foundation

/// App 与桌面组件共享的快照。只放展示需要的字段，避免把 241 项原始数据写进 App Group。
struct CarDeckWidgetSnapshot: Codable {
    var updatedAt: TimeInterval
    var rangeKm: Int
    var batteryPercent: Int
    var fuelLiters: Double
    var locked: Bool
    var parked: Bool
    var insideTemp: Double
    var outsideTemp: Double
    var acOn: Bool
    var trunkOpen: Bool
    var sunroofOpen: Bool
    var online: Bool
    var vehicleName: String
    var requestedAt: TimeInterval? = nil
    var lockKnown: Bool? = nil
    var parkedKnown: Bool? = nil
    var chargePowerKW: Double? = nil
    var voltageV: Double? = nil
    var currentA: Double? = nil
    var batteryTemperature: String? = nil
    var chargeMinutesToFull: Int? = nil
    var charging: Bool? = nil
    var chargerType: String? = nil

    init(updatedAt: TimeInterval, rangeKm: Int, batteryPercent: Int, fuelLiters: Double,
         locked: Bool, parked: Bool, insideTemp: Double, outsideTemp: Double,
         acOn: Bool, trunkOpen: Bool, sunroofOpen: Bool, online: Bool, vehicleName: String,
         requestedAt: TimeInterval? = nil, lockKnown: Bool? = nil, parkedKnown: Bool? = nil,
         chargePowerKW: Double? = nil, voltageV: Double? = nil, currentA: Double? = nil,
         batteryTemperature: String? = nil, chargeMinutesToFull: Int? = nil,
         charging: Bool? = nil, chargerType: String? = nil) {
        self.updatedAt = updatedAt; self.rangeKm = rangeKm; self.batteryPercent = batteryPercent
        self.fuelLiters = fuelLiters; self.locked = locked; self.parked = parked
        self.insideTemp = insideTemp; self.outsideTemp = outsideTemp; self.acOn = acOn
        self.trunkOpen = trunkOpen; self.sunroofOpen = sunroofOpen; self.online = online
        self.vehicleName = vehicleName; self.requestedAt = requestedAt; self.lockKnown = lockKnown
        self.parkedKnown = parkedKnown; self.chargePowerKW = chargePowerKW; self.voltageV = voltageV
        self.currentA = currentA; self.batteryTemperature = batteryTemperature
        self.chargeMinutesToFull = chargeMinutesToFull; self.charging = charging; self.chargerType = chargerType
    }

    private enum CodingKeys: String, CodingKey {
        case updatedAt, rangeKm, batteryPercent, fuelLiters, locked, parked, insideTemp, outsideTemp, acOn, trunkOpen, sunroofOpen, online, vehicleName, requestedAt, lockKnown, parkedKnown, chargePowerKW, voltageV, currentA, batteryTemperature, chargeMinutesToFull, charging, chargerType
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        updatedAt = try c.decode(TimeInterval.self, forKey: .updatedAt)
        rangeKm = try c.decode(Int.self, forKey: .rangeKm)
        batteryPercent = try c.decode(Int.self, forKey: .batteryPercent)
        fuelLiters = try c.decode(Double.self, forKey: .fuelLiters)
        locked = try c.decode(Bool.self, forKey: .locked)
        parked = try c.decode(Bool.self, forKey: .parked)
        insideTemp = try c.decode(Double.self, forKey: .insideTemp)
        outsideTemp = try c.decode(Double.self, forKey: .outsideTemp)
        acOn = try c.decode(Bool.self, forKey: .acOn)
        trunkOpen = try c.decode(Bool.self, forKey: .trunkOpen)
        sunroofOpen = try c.decode(Bool.self, forKey: .sunroofOpen)
        online = try c.decode(Bool.self, forKey: .online)
        vehicleName = try c.decode(String.self, forKey: .vehicleName)
        requestedAt = try c.decodeIfPresent(TimeInterval.self, forKey: .requestedAt)
        lockKnown = try c.decodeIfPresent(Bool.self, forKey: .lockKnown)
        parkedKnown = try c.decodeIfPresent(Bool.self, forKey: .parkedKnown)
        chargePowerKW = try c.decodeIfPresent(Double.self, forKey: .chargePowerKW)
        voltageV = try c.decodeIfPresent(Double.self, forKey: .voltageV)
        currentA = try c.decodeIfPresent(Double.self, forKey: .currentA)
        batteryTemperature = try c.decodeIfPresent(String.self, forKey: .batteryTemperature)
        chargeMinutesToFull = try c.decodeIfPresent(Int.self, forKey: .chargeMinutesToFull)
        charging = try c.decodeIfPresent(Bool.self, forKey: .charging)
        chargerType = try c.decodeIfPresent(String.self, forKey: .chargerType)
    }

    static let empty = CarDeckWidgetSnapshot(updatedAt: 0, rangeKm: -1, batteryPercent: -1,
        fuelLiters: -1, locked: false, parked: false, insideTemp: -1000, outsideTemp: -1000,
        acOn: false, trunkOpen: false, sunroofOpen: false, online: false, vehicleName: "未获取")

    var hasSOC: Bool { (0...100).contains(batteryPercent) }

    /// 未知状态不得显示成「未锁车 / 未驻车」。
    var lockStatusKnown: Bool { lockKnown == true }
    var parkedStatusKnown: Bool { parkedKnown == true }
    var lockStatusText: String { lockStatusKnown ? (locked ? "已锁车" : "未锁车") : "锁状态未知" }
    var parkedStatusText: String { parkedStatusKnown ? (parked ? "已驻车" : "未驻车") : "驻车状态未知" }
    var lockStatusShortText: String { lockStatusKnown ? (locked ? "已锁" : "未锁") : "锁状态未知" }
    var freshnessText: String {
        if requestedAt == nil { return "等待重新同步" }
        if !online { return "离线 · 缓存数据" }
        if updatedAt <= 0 { return "车辆时间未上报" }
        return Date().timeIntervalSince1970 - updatedAt > 8 * 60 ? "车辆数据已过期" : "车辆数据已同步"
    }

    static let demo = CarDeckWidgetSnapshot(
        updatedAt: Date().timeIntervalSince1970,
        rangeKm: 447,
        batteryPercent: 33,
        fuelLiters: 25.5,
        locked: true,
        parked: true,
        insideTemp: 22,
        outsideTemp: 8,
        acOn: false,
        trunkOpen: false,
        sunroofOpen: false,
        online: true,
        vehicleName: "UNI-Z",
        lockKnown: true,
        parkedKnown: true
    )

    var rangeText: String { rangeKm >= 0 ? "\(rangeKm)" : "—" }
    var batteryText: String { hasSOC ? "\(batteryPercent)%" : "—" }
    var fuelText: String { fuelLiters >= 0 ? String(format: "%.1f L", fuelLiters) : "—" }
    var insideText: String { insideTemp > -1000 && insideTemp.isFinite ? "\(Int(insideTemp.rounded()))°" : "—" }
    var outsideText: String { outsideTemp > -1000 && outsideTemp.isFinite ? "\(Int(outsideTemp.rounded()))°" : "—" }
    var tempText: String { "内 \(insideText) / 外 \(outsideText)" }
    var chargePowerText: String { chargePowerKW.map { String(format: "%.1f kW", $0) } ?? "—" }
    var voltageText: String { voltageV.map { String(format: "%.0f V", $0) } ?? "—" }
    var currentText: String { currentA.map { String(format: "%.1f A", $0) } ?? "—" }
    var chargeStatusText: String {
        guard let charging else { return "充电状态未知" }
        return charging ? (chargerType ?? "充电中") : "未充电"
    }
}

enum CarDeckWidgetStore {
    static let appGroup = "group.com.dream.carddeck"
    static let snapshotKey = "cardeck.widget.snapshot"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroup)
    }

    static func load() -> CarDeckWidgetSnapshot? {
        guard let data = defaults?.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(CarDeckWidgetSnapshot.self, from: data)
    }

    static func save(_ snapshot: CarDeckWidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults?.set(data, forKey: snapshotKey)
        defaults?.synchronize()
    }

    /// A submitted command is not confirmed telemetry; retain the last vehicle sample.
    static func apply(_ command: String) {
        saveControlNote("\(command) · 处理中，车辆状态待确认")
        CarDeckWidgetBridge.reload()
    }

    // MARK: - 回执原文（CCControl 写，快捷指令读）

    static let receiptKey = "cardeck.last.receipt"

    static func lastReceipt() -> [String: Any]? {
        guard let d = defaults?.data(forKey: receiptKey),
              let o = (try? JSONSerialization.jsonObject(with: d, options: [])) as? [String: Any] else {
            return nil
        }
        return o
    }

    // MARK: - 快捷指令 / 车控的最近一次动作

    static let controlNoteKey = "cardeck.control.note"
    static let widgetFeedbackKey = "cardeck.widget.feedback"
    static let widgetFeedbackAtKey = "cardeck.widget.feedback.at"
    static let widgetFeedbackRequestKey = "cardeck.widget.feedback.request"

    static var widgetFeedback: (text: String, timestamp: TimeInterval, requestID: String) {
        let defaults = Self.defaults
        return (defaults?.string(forKey: widgetFeedbackKey) ?? "", defaults?.double(forKey: widgetFeedbackAtKey) ?? 0, defaults?.string(forKey: widgetFeedbackRequestKey) ?? "")
    }

    @discardableResult
    static func beginWidgetAction(_ title: String) -> String {
        let id = UUID().uuidString
        guard let defaults = Self.defaults else { return id }
        defaults.set(id, forKey: widgetFeedbackRequestKey)
        defaults.set("\(title) · 正在下发", forKey: widgetFeedbackKey)
        defaults.set(Date().timeIntervalSince1970, forKey: widgetFeedbackAtKey)
        defaults.synchronize()
        CarDeckWidgetBridge.reload()
        return id
    }

    static func saveWidgetFeedback(_ text: String, requestID: String? = nil, refreshTimestamp: Bool = true) {
        guard let defaults = Self.defaults else { return }
        if let requestID, defaults.string(forKey: widgetFeedbackRequestKey) != requestID { return }
        defaults.set(String(text.prefix(120)), forKey: widgetFeedbackKey)
        if refreshTimestamp { defaults.set(Date().timeIntervalSince1970, forKey: widgetFeedbackAtKey) }
        defaults.synchronize()
        CarDeckWidgetBridge.reload()
    }

    static func saveControlNote(_ text: String) {
        guard let d = defaults else { return }
        let now = Date()
        let stamp = DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .short)
        d.set("\(stamp)  \(text)", forKey: controlNoteKey)
        d.set(now.timeIntervalSince1970, forKey: "cardeck.control.note.at")
        d.synchronize()
    }


    static func controlNote() -> String {
        defaults?.string(forKey: controlNoteKey) ?? "还没有从快捷指令发过动作"
    }
}
