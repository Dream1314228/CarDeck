import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

// The system owns Dynamic Island backgrounds. Only Lock Screen uses plan tint values.
func cdColor(_ hex: String) -> Color {
    let valid = CarDeckLiveConfiguration.color(hex, fallback: CarDeckLiveConfiguration.defaultAccent)
    let rgb = UInt64(valid.dropFirst(), radix: 16) ?? 0
    return Color(red: Double((rgb >> 16) & 255) / 255,
                 green: Double((rgb >> 8) & 255) / 255,
                 blue: Double(rgb & 255) / 255)
}

func cdLightBackground(_ hex: String) -> Bool {
    let rgb = UInt64(hex.dropFirst(), radix: 16) ?? 0
    let red = Double((rgb >> 16) & 255) / 255
    let green = Double((rgb >> 8) & 255) / 255
    let blue = Double(rgb & 255) / 255
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.58
}

func cdWeight(_ value: String) -> Font.Weight {
    switch value {
    case "regular": return .regular
    case "medium": return .medium
    case "semibold": return .semibold
    case "bold": return .bold
    case "heavy": return .heavy
    default: return .semibold // Unreachable for slots resolved by CarDeckLiveDesign.
    }
}

func cdDesign(_ value: String) -> Font.Design {
    switch value {
    case "default": return .default
    case "rounded": return .rounded
    case "monospaced": return .monospaced
    case "serif": return .serif
    default: return .rounded // Unreachable for slots resolved by CarDeckLiveDesign.
    }
}

@available(iOS 16.1, *)
struct CDMetricView: View {
    let metric: CDMetric
    let slot: CarDeckLiveSlot
    let lightBackground: Bool
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.colorSchemeContrast) private var contrast

    private var compact: Bool { slot.region.isCompact }
    private var lockScreen: Bool { slot.region == .lockScreen }
    private var size: CGFloat {
        if compact { return CGFloat(slot.fontSize) }
        if slot.region == .expandedBottom { return min(CGFloat(slot.fontSize), 16) }
        if slot.region == .expandedLeading || slot.region == .expandedTrailing || slot.region == .expandedCenter {
            return min(CGFloat(slot.fontSize), 20)
        }
        if lockScreen { return min(CGFloat(slot.fontSize), 16) }
        return min(CGFloat(slot.fontSize) * max(1, textScale), CGFloat(slot.region.fontBounds.upperBound))
    }
    private var auxiliarySize: CGFloat {
        lockScreen ? slot.region.fontBounds.lowerBound : max(10, min(size * 0.64, 14))
    }
    private var accessibleColor: Color { lockScreen && lightBackground ? .black : .white }
    private var valueColor: Color {
        isLuminanceReduced || contrast == .increased ? accessibleColor : cdColor(slot.valueColor)
    }
    private var labelColor: Color {
        isLuminanceReduced || contrast == .increased ? accessibleColor : cdColor(slot.labelColor)
    }

    private var valueLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: compact ? 2 : 3) {
            if slot.showIcon {
                Image(systemName: metric.symbol)
                    .font(.system(size: auxiliarySize, weight: cdWeight(slot.weight)))
                    .foregroundColor(isLuminanceReduced || contrast == .increased ? accessibleColor : cdColor(slot.iconColor))
                    .accessibilityHidden(true)
            }
            if compact && slot.showLabel {
                Text(metric.label)
                    .font(.system(size: auxiliarySize))
                    .foregroundColor(labelColor)
            }
            Text(metric.value)
                .font(.system(size: size, weight: cdWeight(slot.weight), design: cdDesign(slot.design)))
                .monospacedDigit()
                .foregroundColor(valueColor)
                .layoutPriority(1)
            if slot.showUnit && metric.value != "—" && !metric.unit.isEmpty {
                Text(metric.unit)
                    .font(.system(size: auxiliarySize, weight: cdWeight(slot.weight), design: cdDesign(slot.design)))
                    .foregroundColor(labelColor)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(lockScreen ? 1 : compact ? 0.7 : 0.8)
    }

    private var compactText: String {
        let value = metric.value
        guard value != "—" else { return value }
        let approximate = metric.label.contains("估算") ? "≈" : ""
        switch metric.id {
        case "gun":
            if value.contains("AC") { return "AC" }
            if value.contains("DC") { return "DC" }
            return value.contains("未插") ? "无枪" : "已插"
        case "temp":
            return value.replacingOccurrences(of: " °C", with: "°").replacingOccurrences(of: "°C", with: "°")
        case "cabin", "outside": return value + "°"
        case "eta": return value + (slot.showUnit ? "分" : "")
        default: return approximate + value + (slot.showUnit ? metric.unit : "")
        }
    }

    private var compactLine: some View {
        HStack(spacing: 2) {
            if slot.showIcon {
                Image(systemName: metric.symbol)
                    .font(.system(size: min(auxiliarySize, 11), weight: cdWeight(slot.weight)))
                    .foregroundColor(cdColor(slot.iconColor)).accessibilityHidden(true)
            }
            Text(compactText)
                .font(.system(size: size, weight: cdWeight(slot.weight), design: cdDesign(slot.design)))
                .monospacedDigit().foregroundColor(valueColor)
        }
        .lineLimit(1).minimumScaleFactor(0.55)
        .frame(maxWidth: slot.region == .minimal ? 32 : 50, maxHeight: 34)
        .accessibilityElement(children: .ignore).accessibilityLabel(metric.spoken)
    }

    private func socBadge(diameter: CGFloat) -> some View {
        let known = (0...100).contains(Int(metric.value) ?? -1)
        return ZStack {
            Circle().stroke(Color.white.opacity(0.18), lineWidth: diameter > 30 ? 3 : 2)
            if known {
                Circle().trim(from: 0, to: Double(Int(metric.value) ?? -1) / 100)
                    .stroke(style: StrokeStyle(lineWidth: diameter > 30 ? 3 : 2, lineCap: .round))
                    .foregroundColor(cdColor(slot.iconColor)).rotationEffect(.degrees(-90))
            }
            Text(known ? "\(Int(metric.value) ?? -1)" : "—")
                .font(.system(size: diameter > 30 ? 13 : 9, weight: .bold, design: .monospaced))
                .monospacedDigit().foregroundColor(valueColor)
                .lineLimit(1).minimumScaleFactor(0.55)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(known ? "电量\(Int(metric.value) ?? -1)%" : "电量未上报")
    }

    var body: some View {
        if compact {
            if metric.id == "soc" {
                socBadge(diameter: 24)
                    .frame(maxWidth: slot.region == .minimal ? 32 : 50, maxHeight: 34)
            } else {
                compactLine
            }
        } else if metric.id == "soc" {
            socBadge(diameter: 34).frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                if slot.showLabel {
                    Text(metric.label)
                        .font(.system(size: auxiliarySize, weight: .medium, design: cdDesign(slot.design)))
                        .foregroundColor(labelColor).lineLimit(1).minimumScaleFactor(0.7)
                }
                valueLine
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(metric.spoken)
        }
    }
}

@available(iOS 16.1, *)
struct CDRegionContent: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let region: CarDeckLiveRegion
    let presentation: CDPresentation

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            let slots = plan.slots(for: region)
            if !slots.isEmpty || !presentation.badge.isEmpty {
                ForEach(slots) { slot in
                    CDMetricView(metric: state.metric(slot.metricID), slot: slot, lightBackground: false)
                        .frame(maxWidth: region.isCompact ? nil : .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue("\(presentation.status)，\(presentation.sourceAccessibility)")
    }
}

@available(iOS 16.1, *)
struct CDRegionView: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let region: CarDeckLiveRegion
    let systemStale: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            CDRegionContent(state: state, plan: plan, region: region,
                presentation: CDPresentation(state: state, now: timeline.date, systemStale: systemStale))
        }
    }
}

@available(iOS 16.1, *)
struct CDSourceLine: View {
    let presentation: CDPresentation
    let lockScreen: Bool
    var lightBackground: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Text(presentation.status)
                .font(.system(size: lockScreen ? 14 : 11, weight: .semibold))
            Spacer(minLength: 2)
            Text(presentation.sourceText)
                .font(.system(size: lockScreen ? 14 : 11))
                .monospacedDigit()
        }
        .foregroundColor(lightBackground ? .black : .white)
        .lineLimit(1)
        .padding(.horizontal, lockScreen ? 4 : 0)
        .padding(.vertical, lockScreen ? 2 : 0)
        .background(lockScreen ? (lightBackground ? Color.white : Color.black) : Color.clear)
        .cornerRadius(4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(presentation.status)，\(presentation.sourceAccessibility)")
    }
}

@available(iOS 16.1, *)
struct CDExpandedCell: View {
    let metric: CDMetric
    let slot: CarDeckLiveSlot
    @Environment(\.isLuminanceReduced) private var reduced

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if slot.showIcon {
                Image(systemName: metric.symbol).font(.system(size: 10))
                    .foregroundColor(cdColor(slot.iconColor)).accessibilityHidden(true)
            }
            if slot.showLabel {
                Text(metric.label).font(.system(size: 10, weight: .medium))
                    .foregroundColor(cdColor(slot.labelColor)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Text(metric.value)
                .font(.system(size: min(CGFloat(slot.fontSize), 15), weight: cdWeight(slot.weight),
                              design: cdDesign(slot.design)))
                .monospacedDigit().foregroundColor(reduced ? .white : cdColor(slot.valueColor))
                .layoutPriority(1).lineLimit(1)
            if slot.showUnit && metric.value != "—" && !metric.unit.isEmpty {
                Text(metric.unit).font(.system(size: 9))
                    .foregroundColor(cdColor(slot.labelColor))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 20)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore).accessibilityLabel(metric.spoken)
    }
}

@available(iOS 16.1, *)
struct CDExpandedBottom: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let systemStale: Bool

    private var columns: [GridItem] {
        let count = plan.slots(for: .expandedBottom).count
        return count <= 1 ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let presentation = CDPresentation(state: state, now: timeline.date, systemStale: systemStale)
            let slots = plan.slots(for: .expandedBottom)
            Group {
                if !slots.isEmpty {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                        ForEach(slots) { slot in
                            CDExpandedCell(metric: state.metric(slot.metricID), slot: slot)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if presentation.stale {
                            Text("旧").font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 3).padding(.vertical, 1)
                                .background(Color.orange).foregroundColor(.black)
                                .cornerRadius(3).accessibilityLabel("数据已过期")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

@available(iOS 16.1, *)
struct CDLockGauge: View {
    let state: CarDeckActivityAttributes.ContentState
    let slot: CarDeckLiveSlot
    let accent: String
    let lightBackground: Bool
    @Environment(\.isLuminanceReduced) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast

    private var known: Bool { (0...100).contains(state.soc) }
    private var numberSize: CGFloat { CGFloat(min(slot.fontSize, 24)) }
    private var chrome: Color { lightBackground ? .black : .white }
    private var ring: Color { reduced || contrast == .increased ? chrome : cdColor(accent) }

    var body: some View {
        ZStack {
            Circle().stroke(style: StrokeStyle(lineWidth: 1))
                .foregroundColor(chrome.opacity(0.25)).accessibilityHidden(true)
            Circle().stroke(style: StrokeStyle(lineWidth: 1, dash: [1, 5]))
                .foregroundColor(chrome.opacity(0.35)).accessibilityHidden(true)
            if known {
                Circle().trim(from: 0, to: Double(state.soc) / 100)
                    .stroke(style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .foregroundColor(ring).padding(6).rotationEffect(.degrees(-90))
            }
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(known ? "\(state.soc)" : "—")
                    .font(.system(size: numberSize, weight: cdWeight(slot.weight), design: .monospaced))
                    .monospacedDigit().lineLimit(1)
                if known {
                    Text("%").font(.system(size: numberSize * 0.4,
                        weight: cdWeight(slot.weight), design: .monospaced))
                        .foregroundColor(chrome.opacity(0.75))
                }
            }
            .foregroundColor(chrome).frame(maxWidth: 44).minimumScaleFactor(0.6)
        }
        .frame(width: 48, height: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(known ? "电量\(state.soc)%" : "电量未上报")
    }
}

@available(iOS 16.1, *)
struct CDLockKPI: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let lightBackground: Bool

    private func cell(_ slot: CarDeckLiveSlot) -> some View {
        let metric = state.metric(slot.metricID)
        let foreground = lightBackground ? Color.black : cdColor(slot.valueColor)
        let secondary = lightBackground ? Color.black.opacity(0.72) : cdColor(slot.labelColor)
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            if slot.showIcon {
                Image(systemName: metric.symbol).font(.system(size: 10))
                    .foregroundColor(lightBackground ? foreground : cdColor(slot.iconColor))
                    .accessibilityHidden(true)
            }
            if slot.showLabel {
                Text(metric.label).font(.system(size: 11, weight: .medium))
                    .foregroundColor(secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(metric.value)
                .font(.system(size: CGFloat(min(slot.fontSize, 16)), weight: cdWeight(slot.weight), design: cdDesign(slot.design)))
                .monospacedDigit().foregroundColor(foreground).layoutPriority(1)
            if slot.showUnit && metric.value != "—" && !metric.unit.isEmpty {
                Text(metric.unit).font(.system(size: 10)).foregroundColor(secondary)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.55)
        .frame(maxWidth: .infinity, maxHeight: 22, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(metric.spoken)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(plan.lockKPIRows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ForEach(row) { slot in cell(slot) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 48)
        .accessibilityElement(children: .contain)
    }
}

@available(iOS 16.1, *)
struct CDLockScreenContent: View {
    let state: CarDeckActivityAttributes.ContentState
    let vehicle: String
    let plan: CarDeckLiveDesign
    let presentation: CDPresentation

    private var gunLabel: String {
        let value = state.metric("gun").value
        if value.contains("DC") { return "FAST CHARGE / DC" }
        if value.contains("AC") { return "SLOW CHARGE / AC" }
        return value == "—" ? "CHARGER / UNKNOWN" : "CHARGER / \(value.uppercased())"
    }
    private var ageText: String {
        guard state.sourceTimeKnown == true else { return "UNKNOWN" }
        let seconds = max(0, Int(Date().timeIntervalSince(state.updatedAt)))
        return seconds < 60 ? "\(seconds) SEC AGO" : "\(seconds / 60) MIN AGO"
    }
    private var etaText: String { state.etaIsEstimate == true ? "\(presentation.remainingText) · \(presentation.fullChargeText)" : "—" }
    private func terminalCell(_ key: String, _ value: String, _ unit: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(key).font(.system(size: 7, weight: .medium, design: .monospaced))
                .foregroundColor(Color(red: 0.42, green: 0.72, blue: 0.51)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 1)
            Text(value == "—" || unit.isEmpty ? value : value + unit)
                .font(.system(size: 8, weight: .medium, design: .monospaced)).monospacedDigit()
                .foregroundColor(Color(red: 0.72, green: 1.0, blue: 0.75)).lineLimit(1).minimumScaleFactor(0.55)
        }
        .frame(maxWidth: .infinity, minHeight: 14, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(key)，\(value == "—" ? "未上报" : value + unit)")
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let age = max(0, Int(timeline.date.timeIntervalSince(state.updatedAt)))
            let stamp = state.sourceTimeKnown == true ? presentation.sourceText.replacingOccurrences(of: "源 ", with: "") : "—"
                HStack(alignment: .top, spacing: 9) {
                VStack(alignment: .center, spacing: 8) {
                    Text("SOC").font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(red: 0.42, green: 0.72, blue: 0.51))
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.18), lineWidth: 4)
                        if (0...100).contains(state.soc) {
                            Circle().trim(from: 0, to: Double(state.soc) / 100)
                                .stroke(Color(red: 0.45, green: 1, blue: 0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        Text((0...100).contains(state.soc) ? "\(state.soc)%" : "—")
                            .font(.system(size: 20, weight: .bold, design: .monospaced)).foregroundColor(.white)
                    }
                    .frame(maxWidth: 88)
                    .accessibilityLabel((0...100).contains(state.soc) ? "电量 \(state.soc)%" : "电量未上报")
                    Text(state.metric("power").value == "—" ? "—" : state.metric("power").value + " kW")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundColor(.white)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                .frame(width: 100)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Text("▸").foregroundColor(Color(red: 0.45, green: 1, blue: 0.55))
                        Text("\(String(vehicle.prefix(18)).uppercased()) · \(gunLabel)")
                            .lineLimit(1).minimumScaleFactor(0.58)
                        Spacer(minLength: 0)
                        Text(presentation.stale ? "STALE" : "LIVE")
                    }
                    .font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundColor(.white)
                    Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 5), count: 3), alignment: .leading, spacing: 4) {
                        terminalCell("VOLTAGE", state.metric("voltage").value, " V")
                        terminalCell("CURRENT", state.metric("current").value, " A")
                        terminalCell("BATTERY TEMP", state.metric("temp").value, "°")
                        terminalCell("ETA", etaText)
                        terminalCell("RANGE", state.rangeText, " km")
                        terminalCell("CABIN", state.metric("cabin").value, "°")
                        terminalCell("OUTSIDE", state.metric("outside").value, "°")
                        terminalCell("更新时间", stamp)
                    }
                    Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
                    HStack(spacing: 4) {
                        Text("数据时龄 / DATA AGE").foregroundColor(.white.opacity(0.56))
                        Text(state.sourceTimeKnown == true ? (age < 60 ? "\(age)秒前" : "\(age / 60)分钟前") : "未知")
                            .foregroundColor(Color(red: 0.72, green: 1, blue: 0.75))
                        Spacer(minLength: 0)
                        Text(presentation.status.uppercased()).foregroundColor(.white.opacity(0.72)).lineLimit(1)
                    }
                    .font(.system(size: 8, weight: .medium, design: .monospaced)).monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(Color(red: 0.035, green: 0.055, blue: 0.04))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.2, green: 0.44, blue: 0.25), lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

@available(iOS 16.1, *)
struct CDLockScreenView: View {
    let state: CarDeckActivityAttributes.ContentState
    let vehicle: String
    let plan: CarDeckLiveDesign
    let systemStale: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            CDLockScreenContent(state: state, vehicle: vehicle, plan: plan,
                presentation: CDPresentation(state: state, now: timeline.date, systemStale: systemStale))
        }
        .widgetURL(URL(string: "cardeck://live"))
        .activityBackgroundTint(Color(red: 0.035, green: 0.055, blue: 0.04))
        .activitySystemActionForegroundColor(cdColor(plan.accentColor))
    }
}
// MARK: - Charging spec scenes

@available(iOS 16.1, *)
extension CDPresentation {
    /// Stable completion clock: sample time + estimated remaining time, never "now + minutes".
    var fullChargeText: String {
        guard state.etaIsEstimate == true, state.minutesToFull >= 0,
              state.updatedAt.timeIntervalSince1970 > 0 else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: state.updatedAt.addingTimeInterval(Double(state.minutesToFull) * 60))
    }

    var remainingText: String {
        guard state.etaIsEstimate == true, state.minutesToFull >= 0 else { return "—" }
        return "≈\(state.minutesToFull)分"
    }
}

@available(iOS 16.1, *)
struct CDSpecCompact: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let leading: Bool
    @Environment(\.isLuminanceReduced) private var reduced

    private var socKnown: Bool { (0...100).contains(state.soc) }
    private var progress: Double { socKnown ? Double(state.soc) / 100 : 0 }

    var body: some View {
        Group {
            if leading {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.18), lineWidth: 2)
                    Circle().trim(from: 0, to: progress)
                        .stroke(reduced ? .white : cdColor(plan.accentColor), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(socKnown ? "\(state.soc)" : "—")
                        .font(.system(size: 9, weight: .bold, design: .monospaced)).monospacedDigit()
                        .foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(width: 24, height: 24)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(socKnown ? "电量 \(state.soc)%" : "电量未上报")
            } else {
                VStack(alignment: .trailing, spacing: 1) {
                    Text("功率").font(.system(size: 8)).foregroundColor(.white.opacity(0.7))
                    Text(state.metric("power").value == "—" ? "—" : state.metric("power").value + " kW")
                        .font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().foregroundColor(.white)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(state.metric("power").spoken)
            }
        }
        .frame(width: leading ? 30 : 50, height: 34, alignment: leading ? .leading : .trailing)
    }
}

@available(iOS 16.1, *)
struct CDSpecMinimal: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign

    var body: some View {
        CDMetricView(metric: state.metric("soc"), slot: plan.styleSlot(for: .minimal),
                     lightBackground: false)
            .frame(maxWidth: 32, maxHeight: 32)
    }
}

@available(iOS 16.1, *)
struct CDSpecExpandedLeading: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let presentation: CDPresentation
    @Environment(\.isLuminanceReduced) private var reduced

    private var gunLabel: String {
        let value = state.metric("gun").value
        if value.contains("DC") { return "直流快充枪" }
        if value.contains("AC") { return "交流慢充枪" }
        return value == "—" ? "充电枪状态待确认" : value
    }
    private var known: Bool { (0...100).contains(state.soc) }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(gunLabel).font(.system(size: 11, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.7).foregroundColor(.white)
                Text(presentation.status).font(.system(size: 9)).lineLimit(1).foregroundColor(.white.opacity(0.68))
            }
            ZStack {
                Circle().stroke(.white.opacity(0.2), lineWidth: 3)
                if known {
                    Circle().trim(from: 0, to: Double(state.soc)/100)
                        .stroke(reduced ? .white : cdColor(plan.accentColor), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(known ? "\(state.soc)" : "—").font(.system(size: 13, weight: .bold, design: .monospaced))
                    .monospacedDigit().foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.6)
            }.frame(width: 34, height: 34).accessibilityLabel(known ? "电量 \(state.soc)%" : "电量未上报")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(gunLabel)，电量 \(known ? "\(state.soc)%" : "未上报")，\(presentation.status)")
    }
}

@available(iOS 16.1, *)
struct CDSpecExpandedTrailing: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let presentation: CDPresentation

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Text("充电功率").font(.system(size: 10, weight: .medium)).foregroundColor(.white.opacity(0.68))
            Text(state.metric("power").value == "—" ? "—" : state.metric("power").value + " kW")
                .font(.system(size: 18, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(state.etaIsEstimate == true ? "预计 \(presentation.remainingText) · \(presentation.fullChargeText)" : "预计充满 —")
                .font(.system(size: 9, weight: .medium, design: .monospaced)).monospacedDigit()
                .foregroundColor(.white.opacity(0.74)).lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("充电功率，\(state.metric("power").spoken)，预计剩余 \(presentation.remainingText)，预计充满 \(presentation.fullChargeText)")
    }
}

@available(iOS 16.1, *)
struct CDSpecCell: View {
    let label: String
    let value: String
    let unit: String
    let style: CarDeckLiveSlot
    @Environment(\.isLuminanceReduced) private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 9, weight: .regular))
                .foregroundColor(reduced ? .white : cdColor(style.labelColor))
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.system(size: min(CGFloat(style.fontSize), 14), weight: .semibold, design: .monospaced))
                    .monospacedDigit().foregroundColor(reduced ? .white : cdColor(style.valueColor))
                    .lineLimit(1).minimumScaleFactor(0.65)
                if value != "—" && !unit.isEmpty {
                    Text(unit).font(.system(size: 9))
                        .foregroundColor(reduced ? .white : cdColor(style.labelColor))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label)，\(value == "—" ? "未上报" : value + unit)")
    }
}

@available(iOS 16.1, *)
struct CDSpecExpandedBottom: View {
    let state: CarDeckActivityAttributes.ContentState
    let plan: CarDeckLiveDesign
    let presentation: CDPresentation

    private var style: CarDeckLiveSlot { plan.styleSlot(for: .expandedBottom) }
    private var socProgress: Double? {
        (0...100).contains(state.soc) ? Double(state.soc) / 100 : nil
    }

    private func cell(_ label: String, _ value: String, _ unit: String = "") -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased()).font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.58)).lineLimit(1).minimumScaleFactor(0.7)
            Text(value == "—" || unit.isEmpty ? value : value + unit)
                .font(.system(size: 10, weight: .medium, design: .monospaced)).monospacedDigit()
                .foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, minHeight: 23, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(label)，\(value == "—" ? "未上报" : value + unit)")
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let age = max(0, Int(timeline.date.timeIntervalSince(state.updatedAt)))
            let ageText = state.sourceTimeKnown == true ? (age < 60 ? "\(age)秒前" : "\(age / 60)分前") : "未知"
            let sourceClock = state.sourceTimeKnown == true ? presentation.sourceText.replacingOccurrences(of: "源 ", with: "") : "—"
            let temp = state.metric("temp").value == "—" ? "—" : state.metric("temp").value + "°"
            let eta = state.etaIsEstimate == true ? presentation.remainingText : "—"
            VStack(spacing: 4) {
                if let progress = socProgress {
                    ProgressView(value: progress).progressViewStyle(.linear)
                        .tint(cdColor(plan.accentColor)).frame(maxWidth: .infinity)
                        .accessibilityLabel("充电进度 \(state.soc)%")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 4), count: 4), alignment: .leading, spacing: 2) {
                    cell("电压", state.metric("voltage").value, "V")
                    cell("电流", state.metric("current").value, "A")
                    cell("电池温", temp)
                    cell("预计充满", eta)
                    cell("总续航", state.rangeText, "km")
                    cell("车内温", state.metric("cabin").value, "°")
                    cell("车外温", state.metric("outside").value, "°")
                    cell("更新", sourceClock + " · " + ageText)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
}