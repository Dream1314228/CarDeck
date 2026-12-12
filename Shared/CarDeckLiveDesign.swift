import Foundation

/// One resolved metric occurrence. All v1 defaults and validation have already been applied.
/// SwiftUI only maps these values to platform fonts and colors; it never supplies fallbacks.
struct CarDeckLiveSlot: Hashable, Identifiable {
    let region: CarDeckLiveRegion
    let metricID: String
    let fontSize: Double
    let weight: String
    let design: String
    let valueColor: String
    let labelColor: String
    let iconColor: String
    let showLabel: Bool
    let showUnit: Bool
    let showIcon: Bool

    var id: String { metricID }

    init(region: CarDeckLiveRegion, metricID: String, style: CarDeckLiveRegionStyle) {
        // region(_:) is the sole resolver: sparse styles cannot leak unresolved values here.
        let resolved = CarDeckLiveConfiguration().normalized().region(region)
        self.region = region
        self.metricID = metricID
        fontSize = style.fontSize ?? resolved.fontSize ?? 0
        weight = style.weight ?? resolved.weight ?? "regular"
        design = style.design ?? resolved.design ?? "default"
        valueColor = style.valueColor ?? resolved.valueColor ?? "#000000"
        labelColor = style.labelColor ?? resolved.labelColor ?? "#000000"
        iconColor = style.iconColor ?? resolved.iconColor ?? "#000000"
        showLabel = style.showLabel ?? resolved.showLabel ?? false
        showUnit = style.showUnit ?? resolved.showUnit ?? false
        showIcon = style.showIcon ?? resolved.showIcon ?? false
    }
}

/// Immutable scene plan for all eight persisted v1 regions.
/// regionSlots is private so every renderer must use the same ordered slot API.
struct CarDeckLiveDesign: Hashable {
    let accentColor: String
    let lockBackgroundColor: String
    let lockBackgroundOpacity: Double
    let lockGauge: CarDeckLiveSlot?
    let lockKPIs: [CarDeckLiveSlot]
    let lockKPIRows: [[CarDeckLiveSlot]]
    private let regionSlots: [CarDeckLiveRegion: [CarDeckLiveSlot]]
    private let regionStyleSlots: [CarDeckLiveRegion: CarDeckLiveSlot]

    init(configuration: CarDeckLiveConfiguration = CarDeckLiveConfiguration()) {
        var resolved: [CarDeckLiveRegion: [CarDeckLiveSlot]] = [:]
        var styles: [CarDeckLiveRegion: CarDeckLiveSlot] = [:]
        for region in CarDeckLiveRegion.allCases {
            let style = configuration.region(region)
            let ids = style.metrics ?? []
            resolved[region] = ids.map {
                CarDeckLiveSlot(region: region, metricID: $0, style: style)
            }
            styles[region] = CarDeckLiveSlot(region: region, metricID: "", style: style)
        }
        regionSlots = resolved
        regionStyleSlots = styles
        accentColor = CarDeckLiveConfiguration.color(
            configuration.accentColor,
            fallback: CarDeckLiveConfiguration.defaultAccent
        )
        let lockStyle = configuration.region(.lockScreen)
        lockBackgroundColor = lockStyle.backgroundColor ?? "#101014"
        lockBackgroundOpacity = lockStyle.backgroundOpacity ?? 0.92
        let lockSlots = resolved[.lockScreen] ?? []
        lockGauge = lockSlots.first { $0.metricID == "soc" }
        lockKPIs = lockSlots.filter { $0.metricID != "soc" }
        lockKPIRows = Self.makeLockRows(lockKPIs)
    }

    func slots(for region: CarDeckLiveRegion) -> [CarDeckLiveSlot] {
        regionSlots[region] ?? []
    }

    /// Resolved styling for a fixed semantic slot. Metric composition is owned by the
    /// charging spec, not by arbitrary region selections.
    func styleSlot(for region: CarDeckLiveRegion) -> CarDeckLiveSlot {
        regionStyleSlots[region] ?? CarDeckLiveSlot(region: region, metricID: "",
            style: CarDeckLiveConfiguration().normalized().region(region))
    }

    /// At most two KPI rows. SOC is exclusively represented by lockGauge, when configured.
    private static func makeLockRows(_ slots: [CarDeckLiveSlot]) -> [[CarDeckLiveSlot]] {
        guard !slots.isEmpty else { return [] }
        let columns = slots.count > 4 ? 3 : 2
        return stride(from: 0, to: min(slots.count, columns * 2), by: columns).map { start in
            Array(slots[start..<min(start + columns, slots.count)])
        }
    }
}
