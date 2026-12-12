import ActivityKit
import Foundation
import WidgetKit

func cdNumber(_ value: Double, digits: Int = 0, temperature: Bool = false) -> String {
    guard value.isFinite, temperature ? value > -1000 : value >= 0 else { return "—" }
    return String(format: "%.*f", locale: Locale(identifier: "zh_CN"), digits, value == 0 ? 0 : value)
}

struct CDMetric: Identifiable {
    let id: String
    let label: String
    let value: String
    let unit: String
    let symbol: String
    var spoken: String { "\(label)，\(value == "—" ? "未上报" : value + unit)" }
}

@available(iOS 16.1, *)
extension CarDeckActivityAttributes.ContentState {
    /// Rendering-only migration: valid v1 JSON completely supersedes the legacy show flags.
    var liveConfiguration: CarDeckLiveConfiguration {
        if let decoded = CarDeckLiveConfiguration.decode(layoutJSON) { return decoded }
        var c = CarDeckLiveConfiguration()
        var trailing = CarDeckLiveRegionStyle()
        trailing.metrics = [compactMetric == "range" ? "range" : compactMetric == "eta" ? "eta" : "power"]
        c.regions[CarDeckLiveRegion.compactTrailing.rawValue] = trailing
        var expanded = CarDeckLiveRegionStyle()
        expanded.metrics = showEta ? ["eta"] : showPower ? ["power"] : []
        c.regions[CarDeckLiveRegion.expandedTrailing.rawValue] = expanded
        var metrics: [String] = []
        let old: [(Bool, String)] = [(showPower, "power"), (showVoltage, "voltage"),
            (showCurrent, "current"), (showEnergy, "energy"), (showTemp, "temp"),
            (showSoh, "soh"), (showEvRange, "evRange"), (showFuelRange, "fuelRange"),
            (showCabin, "cabin"), (showOdo, "odo")]
        for (show, id) in old where show { metrics.append(id) }
        var bottom = CarDeckLiveRegionStyle()
        bottom.metrics = Array(metrics.prefix(4))
        c.regions[CarDeckLiveRegion.expandedBottom.rawValue] = bottom
        var lock = CarDeckLiveRegionStyle()
        lock.metrics = Array((["soc"] + (showRange ? ["range"] : []) + (showEta ? ["eta"] : []) + metrics).prefix(6))
        c.regions[CarDeckLiveRegion.lockScreen.rawValue] = lock
        return c.normalized()
    }

    func metric(_ id: String) -> CDMetric {
        switch id {
        case "soc": return CDMetric(id: id, label: "电量", value: (0...100).contains(soc) ? "\(soc)" : "—", unit: "%", symbol: "battery.100")
        case "power": return CDMetric(id: id, label: powerIsEstimate == true ? "估算功率" : "充电功率", value: cdNumber(powerKw, digits: 1), unit: "kW", symbol: "bolt.fill")
        case "voltage": return CDMetric(id: id, label: "电压", value: cdNumber(voltage), unit: "V", symbol: "bolt.circle")
        case "current": return CDMetric(id: id, label: "电流", value: cdNumber(current, digits: 1), unit: "A", symbol: "waveform.path")
        case "energy": return CDMetric(id: id, label: energyIsEstimate == true ? "估算电量" : "剩余电量", value: cdNumber(energyKWh, digits: 1), unit: "kWh", symbol: "battery.100")
        case "temp":
            // Temperature is a text interval. Never parse minus as missing or missing as zero.
            let text = String(temperature.prefix(32)).replacingOccurrences(of: "°C", with: "")
                .replacingOccurrences(of: "℃", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let valid = text.rangeOfCharacter(from: .decimalDigits) != nil
            return CDMetric(id: id, label: "电池温度", value: valid ? text : "—", unit: "°C", symbol: "thermometer")
        case "cabin": return CDMetric(id: id, label: "车内温度", value: cdNumber(cabinTemp, digits: 1, temperature: true), unit: "°C", symbol: "car.fill")
        case "outside": return CDMetric(id: id, label: "车外温度", value: cdNumber(outsideTemp ?? -1000, digits: 1, temperature: true), unit: "°C", symbol: "thermometer")
        case "eta": return CDMetric(id: id,
            label: etaIsEstimate == true ? "预计充满" : (minutesMeaningKnown == true ? "预计充满" : "上报时长·待核"),
            value: minutesToFull >= 0 ? (etaIsEstimate == true ? "≈\(minutesToFull)" : "\(minutesToFull)") : "—",
            unit: "分钟", symbol: "clock")
        case "range": return CDMetric(id: id, label: "续航", value: rangeText, unit: "km", symbol: "road.lanes")
        case "evRange": return CDMetric(id: id, label: "纯电续航", value: cdNumber(Double(evRangeKm)), unit: "km", symbol: "bolt.car")
        case "fuelRange": return CDMetric(id: id, label: "燃油续航", value: cdNumber(Double(fuelRangeKm)), unit: "km", symbol: "fuelpump")
        case "soh": return CDMetric(id: id, label: "电池健康", value: (0...100).contains(soh) ? "\(soh)" : "—", unit: "%", symbol: "heart")
        case "odo": return CDMetric(id: id, label: "总里程", value: cdNumber(Double(odometerKm)), unit: "km", symbol: "speedometer")
        case "gun":
            let gun = String((gunType ?? "").prefix(16)).trimmingCharacters(in: .whitespacesAndNewlines)
            return CDMetric(id: id, label: "充电枪", value: gun.isEmpty || gun.lowercased() == "unknown" ? "—" : gun, unit: "", symbol: "powerplug")
        default: return CDMetric(id: id, label: "未支持", value: "—", unit: "", symbol: "questionmark")
        }
    }
}

@available(iOS 16.1, *)
struct CDPresentation {
    let state: CarDeckActivityAttributes.ContentState
    let now: Date
    let systemStale: Bool

    var sourceKnown: Bool {
        state.sourceTimeKnown == true && state.updatedAt.timeIntervalSince1970 > 0
            && state.updatedAt.timeIntervalSince(now) <= 60
    }
    var stale: Bool {
        if state.isPreview {
            return systemStale || state.previewEndsAt.map { $0 <= now } == true
        }
        return systemStale || !sourceKnown || state.online != true || now.timeIntervalSince(state.updatedAt) >= 300
    }
    var badge: String { state.isPreview ? "演" : stale ? "旧" : "" }
    var status: String {
        if state.isPreview { return stale ? "演示已过期" : "演示·非真实" }
        if state.online == false { return "离线·已过期" }
        if !sourceKnown { return "源时间未知" }
        if stale { return "数据已过期" }
        if state.chargingKnown != true { return "状态未上报" }
        return state.charging ? "充电中" : "未充电"
    }
    var sourceText: String {
        guard sourceKnown else { return "源时间未上报" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return "源 \(formatter.string(from: state.updatedAt))"
    }
    var sourceAccessibility: String {
        guard sourceKnown else { return "车辆源时间未上报或无效" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm:ss"
        return "车辆源时间 \(formatter.string(from: state.updatedAt))"
    }
}

@available(iOS 16.1, *)
func cdSystemStale(_ context: ActivityViewContext<CarDeckActivityAttributes>) -> Bool {
    if #available(iOS 16.2, *) { return context.isStale }
    return false
}
