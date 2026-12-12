import ActivityKit
import Foundation

/// 主 App 与 Widget Extension 共用同一份属性结构。
@available(iOS 16.1, *)
struct CarDeckActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var soc: Int
        var powerKw: Double
        var rangeKm: Int
        var minutesToFull: Int
        var energyKWh: Double
        var voltage: Double
        var current: Double
        var charging: Bool
        var updatedAt: Date
        var showPower: Bool
        var showRange: Bool
        var showEta: Bool
        var showVoltage: Bool
        var showCurrent: Bool
        var showEnergy: Bool
        var showTemp: Bool
        var showSoh: Bool
        var showEvRange: Bool
        var showFuelRange: Bool
        var showCabin: Bool
        var showOdo: Bool
        var compactMetric: String
        var temperature: String
        var soh: Int
        var evRangeKm: Int
        var fuelRangeKm: Int
        var cabinTemp: Double
        var odometerKm: Int
        var isPreview: Bool
        // Optional additions keep already-running activities decodable after upgrade.
        var requestedAt: Date? = nil
        var sourceTimeKnown: Bool? = nil
        var online: Bool? = nil
        var chargingKnown: Bool? = nil
        var previewEndsAt: Date? = nil
        var layoutJSON: String? = nil
        var outsideTemp: Double? = nil
        var gunType: String? = nil
        /// SHA-256(account + vehicle) supplied by the bridge; never a raw account identifier.
        var accountIdentity: String? = nil
        /// Only true when upstream explicitly defines minutesToFull as remaining time.
        var minutesMeaningKnown: Bool? = nil
        var powerIsEstimate: Bool? = nil
        var energyIsEstimate: Bool? = nil
        var etaIsEstimate: Bool? = nil

        /// Call before every Activity.request/update; never send an unbounded raw settings string.
        /// A nil result is a validation failure and must be reported by the caller.
        func boundedForActivity(vehicleName: String) -> Self? {
            var result = self
            if let json = layoutJSON {
                guard let config = CarDeckLiveConfiguration.decode(json),
                      let compact = config.compactJSON() else { return nil }
                result.layoutJSON = compact
            }
            result.temperature = String(temperature.filter { !$0.isNewline && $0.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) } }.prefix(32))
            if let gun = gunType {
                let clean = String(gun.filter { !$0.isNewline && $0.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) } }.prefix(16))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                result.gunType = clean.isEmpty || clean.lowercased() == "unknown" ? nil : clean
            }
            // Old compactMetric is never allowed to become an arbitrary payload string.
            if !["power", "range", "eta"].contains(result.compactMetric) { result.compactMetric = "power" }
            let encoder = JSONEncoder()
            let attributes = CarDeckActivityAttributes(vehicleName: vehicleName)
            guard let content = try? encoder.encode(result),
                  let metadata = try? encoder.encode(attributes),
                  content.count + metadata.count + 256 <= CarDeckLiveConfiguration.maximumActivityBytes
            else { return nil }
            return result
        }

        var socText: String { (0...100).contains(soc) ? "\(soc)%" : "—" }
        var safeSoc: Double { (0...100).contains(soc) ? Double(soc) : 0 }
        var rangeText: String { rangeKm >= 0 ? "\(rangeKm)" : "—" }
    }

    var vehicleName: String
}
