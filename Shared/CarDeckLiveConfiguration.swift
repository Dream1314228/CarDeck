import Foundation

/// Wire names are shared with the settings bridge; do not rename raw values.
enum CarDeckLiveRegion: String, CaseIterable, Codable {
    case compactLeading, compactTrailing, minimal
    case expandedLeading, expandedTrailing, expandedCenter, expandedBottom, lockScreen

    var maximumMetrics: Int {
        switch self {
        case .expandedBottom: return 4
        case .lockScreen: return 6
        default: return 1
        }
    }

    var fontBounds: ClosedRange<Double> {
        switch self {
        case .compactLeading, .compactTrailing, .minimal: return 10...16
        case .expandedBottom: return 12...22
        case .lockScreen: return 14...24
        default: return 12...28
        }
    }

    var isCompact: Bool {
        self == .compactLeading || self == .compactTrailing || self == .minimal
    }
}

/// Optional properties allow sparse JSON. An explicit empty metrics array hides a region.
struct CarDeckLiveRegionStyle: Codable, Hashable {
    var metrics: [String]? = nil
    var fontSize: Double? = nil
    var weight: String? = nil
    var design: String? = nil
    var valueColor: String? = nil
    var labelColor: String? = nil
    var iconColor: String? = nil
    var showLabel: Bool? = nil
    var showUnit: Bool? = nil
    var showIcon: Bool? = nil
    var backgroundColor: String? = nil
    var backgroundOpacity: Double? = nil
}

struct CarDeckLiveConfiguration: Codable, Hashable {
    static let maximumLayoutBytes = 2048
    static let maximumActivityBytes = 4096
    static let metricIDs = ["soc", "power", "voltage", "current", "energy", "temp", "cabin",
                            "outside", "eta", "range", "evRange", "fuelRange", "soh", "odo", "gun"]
    static let defaultAccent = "#C8F56A"
    var v: Int = 1
    var accentColor: String = CarDeckLiveConfiguration.defaultAccent
    var regions: [String: CarDeckLiveRegionStyle] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey { case v, accentColor, regions }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        v = try c.decodeIfPresent(Int.self, forKey: .v) ?? 1
        accentColor = try c.decodeIfPresent(String.self, forKey: .accentColor) ?? Self.defaultAccent
        regions = try c.decodeIfPresent([String: CarDeckLiveRegionStyle].self, forKey: .regions) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(v, forKey: .v)
        if accentColor != Self.defaultAccent { try c.encode(accentColor, forKey: .accentColor) }
        if !regions.isEmpty { try c.encode(regions, forKey: .regions) }
    }

    static func decode(_ json: String?) -> CarDeckLiveConfiguration? {
        guard let json = json, json.utf8.count <= maximumLayoutBytes,
              let data = json.data(using: .utf8),
              let value = try? JSONDecoder().decode(Self.self, from: data), value.v == 1 else { return nil }
        return value.normalized()
    }

    /// Strict six-digit sRGB, no arbitrary CSS or platform-specific color names.
    static func color(_ text: String?, fallback: String) -> String {
        guard let text = text, text.utf8.count == 7, text.first == "#",
              text.dropFirst().utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) })
        else { return fallback }
        return text.uppercased()
    }

    private func defaults(_ region: CarDeckLiveRegion) -> CarDeckLiveRegionStyle {
        var s = CarDeckLiveRegionStyle()
        switch region {
        case .compactLeading, .minimal: s.metrics = ["soc"]; s.fontSize = 12
        case .compactTrailing: s.metrics = ["power"]; s.fontSize = 12
        case .expandedLeading: s.metrics = ["soc"]; s.fontSize = 26
        case .expandedTrailing: s.metrics = ["eta"]; s.fontSize = 22
        case .expandedCenter: s.metrics = []; s.fontSize = 14
        case .expandedBottom: s.metrics = ["voltage", "current", "energy"]; s.fontSize = 14
        case .lockScreen: s.metrics = ["soc", "power", "range", "eta", "energy", "cabin"]; s.fontSize = 18
        }
        s.weight = "semibold"; s.design = "rounded"
        s.valueColor = "#FFFFFF"; s.labelColor = "#B8B8C2"
        s.iconColor = Self.color(accentColor, fallback: Self.defaultAccent)
        s.showLabel = !region.isCompact; s.showUnit = true; s.showIcon = true
        if region == .lockScreen { s.backgroundColor = "#101014"; s.backgroundOpacity = 0.92 }
        return s
    }

    /// Resolved values are all filled except background properties outside Lock Screen.
    func region(_ region: CarDeckLiveRegion) -> CarDeckLiveRegionStyle {
        let d = defaults(region)
        guard let input = regions[region.rawValue] else { return d }
        var s = d
        if let metrics = input.metrics {
            var seen = Set<String>()
            s.metrics = Array(metrics.filter { Self.metricIDs.contains($0) && seen.insert($0).inserted }
                .prefix(region.maximumMetrics))
        }
        if let size = input.fontSize, size.isFinite {
            s.fontSize = min(max(size, region.fontBounds.lowerBound), region.fontBounds.upperBound)
        }
        if let w = input.weight, ["regular", "medium", "semibold", "bold", "heavy"].contains(w) { s.weight = w }
        if let f = input.design, ["default", "rounded", "monospaced", "serif"].contains(f) { s.design = f }
        s.valueColor = Self.color(input.valueColor, fallback: d.valueColor ?? "#FFFFFF")
        s.labelColor = Self.color(input.labelColor, fallback: d.labelColor ?? "#B8B8C2")
        s.iconColor = Self.color(input.iconColor, fallback: d.iconColor ?? Self.defaultAccent)
        s.showLabel = input.showLabel ?? d.showLabel
        s.showUnit = input.showUnit ?? d.showUnit
        s.showIcon = input.showIcon ?? d.showIcon
        if region == .lockScreen {
            s.backgroundColor = Self.color(input.backgroundColor, fallback: "#101014")
            if let opacity = input.backgroundOpacity, opacity.isFinite {
                s.backgroundOpacity = min(max(opacity, 0), 1)
            }
        }
        return s
    }

    func normalized() -> CarDeckLiveConfiguration {
        var result = CarDeckLiveConfiguration()
        result.accentColor = Self.color(accentColor, fallback: Self.defaultAccent)
        for key in CarDeckLiveRegion.allCases { result.regions[key.rawValue] = region(key) }
        return result
    }

    /// Encode only differences from defaults, never truncate JSON or silently drop regions.
    func compactJSON(maxBytes: Int = CarDeckLiveConfiguration.maximumLayoutBytes) -> String? {
        let n = normalized()
        var sparse = CarDeckLiveConfiguration()
        sparse.accentColor = n.accentColor
        for key in CarDeckLiveRegion.allCases {
            let s = n.region(key), d = n.defaults(key)
            var delta = CarDeckLiveRegionStyle()
            if s.metrics != d.metrics { delta.metrics = s.metrics }
            if s.fontSize != d.fontSize { delta.fontSize = s.fontSize }
            if s.weight != d.weight { delta.weight = s.weight }
            if s.design != d.design { delta.design = s.design }
            if s.valueColor != d.valueColor { delta.valueColor = s.valueColor }
            if s.labelColor != d.labelColor { delta.labelColor = s.labelColor }
            if s.iconColor != d.iconColor { delta.iconColor = s.iconColor }
            if s.showLabel != d.showLabel { delta.showLabel = s.showLabel }
            if s.showUnit != d.showUnit { delta.showUnit = s.showUnit }
            if s.showIcon != d.showIcon { delta.showIcon = s.showIcon }
            if s.backgroundColor != d.backgroundColor { delta.backgroundColor = s.backgroundColor }
            if s.backgroundOpacity != d.backgroundOpacity { delta.backgroundOpacity = s.backgroundOpacity }
            if delta != CarDeckLiveRegionStyle() { sparse.regions[key.rawValue] = delta }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(sparse), data.count <= min(maxBytes, Self.maximumLayoutBytes)
        else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
