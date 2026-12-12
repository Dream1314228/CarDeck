import WidgetKit
import SwiftUI

// MARK: - Lock Screen terminal snapshot

struct CarDeckLockWidget: Widget {
    let kind = "CarDeckLockWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CarDeckProvider()) { entry in
            CarDeckLockView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("CarDeck 终端车况")
        .description("电量、续航、功率与车辆数据更新时间。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct CarDeckLockView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.widgetFamily) private var family
    let entry: CarDeckEntry

    private var s: CarDeckWidgetSnapshot { entry.snapshot ?? .empty }
    private var soc: Double { s.hasSOC ? Double(s.batteryPercent) : 0 }
    private var terminal: Color { renderingMode == .fullColor ? Color(red: 0.38, green: 0.82, blue: 0.48) : .primary }

    var body: some View {
        switch family {
        case .accessoryInline: inline
        case .accessoryCircular: circular
        default: rectangular
        }
    }

    private var inline: some View {
        Label("SOC \(s.batteryText) · RANGE \(s.rangeText)km", systemImage: "bolt.car.fill")
            .font(.system(.caption2, design: .monospaced, weight: .semibold))
            .accessibilityLabel("电量 \(s.batteryText)，剩余续航 \(s.rangeText) 公里，\(s.freshnessText)")
    }

    private var circular: some View {
        Gauge(value: soc, in: 0...100) {
            Text("SOC").font(.system(.caption2, design: .monospaced, weight: .bold))
        } currentValueLabel: {
            Text(s.batteryText).font(.system(.caption2, design: .monospaced, weight: .bold)).minimumScaleFactor(0.65)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(terminal)
        .accessibilityLabel("电量 \(s.batteryText)，\(s.chargeStatusText)，\(s.freshnessText)")
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text("CARDECK / LIVE").font(.system(.caption2, design: .monospaced, weight: .bold)).foregroundStyle(terminal)
                Spacer(minLength: 0)
                Text(s.online ? "●" : "○").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(terminal)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(s.batteryText).font(.system(.title3, design: .monospaced, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text("SOC").font(.system(.caption2, design: .monospaced, weight: .medium)).foregroundStyle(.secondary)
                Spacer(minLength: 3)
                Text("\(s.rangeText) km").font(.system(.caption2, design: .monospaced, weight: .semibold)).lineLimit(1)
            }
            HStack(spacing: 7) {
                Text(s.chargePowerText)
                Text(s.tempText)
                Spacer(minLength: 0)
                Text(s.lockStatusShortText)
            }
            .font(.system(.caption2, design: .monospaced, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("CarDeck 终端车况，电量 \(s.batteryText)，续航 \(s.rangeText) 公里，功率 \(s.chargePowerText)，\(s.tempText)，\(s.lockStatusText)，\(s.freshnessText)")
    }
}
