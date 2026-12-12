import WidgetKit
import SwiftUI

private enum CD {
    static let paper = Color(red: 243/255, green: 240/255, blue: 231/255)
    static let paper2 = Color(red: 240/255, green: 243/255, blue: 224/255)
    static let card = Color(red: 1, green: 253/255, blue: 247/255)
    static let ink = Color(red: 23/255, green: 22/255, blue: 27/255)
    static let sub = Color(red: 95/255, green: 93/255, blue: 86/255)
    static let olive = Color(red: 88/255, green: 107/255, blue: 58/255)
    static let lime = Color(red: 216/255, green: 255/255, blue: 79/255)
    static let coral = Color(red: 255/255, green: 122/255, blue: 89/255)
    static let ok = Color(red: 44/255, green: 122/255, blue: 91/255)
    static let line = Color(red: 23/255, green: 22/255, blue: 27/255).opacity(0.10)

    static var background: some View {
        ZStack {
            LinearGradient(colors: [paper, paper2], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [lime.opacity(0.16), .clear], center: .topLeading, startRadius: 0, endRadius: 210)
            RadialGradient(colors: [olive.opacity(0.10), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 230)
        }
    }
}

struct CarDeckEntry: TimelineEntry {
    let date: Date
    let snapshot: CarDeckWidgetSnapshot?
    let feedback: String
    let feedbackAt: TimeInterval
}

struct CarDeckProvider: TimelineProvider {
    private func makeEntry(snapshot: CarDeckWidgetSnapshot?) -> CarDeckEntry {
        let feedback = CarDeckWidgetStore.widgetFeedback
        return CarDeckEntry(date: Date(), snapshot: snapshot, feedback: feedback.text, feedbackAt: feedback.timestamp)
    }

    func placeholder(in context: Context) -> CarDeckEntry {
        makeEntry(snapshot: .demo)
    }

    func getSnapshot(in context: Context, completion: @escaping (CarDeckEntry) -> Void) {
        completion(makeEntry(snapshot: CarDeckWidgetStore.load() ?? .empty))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CarDeckEntry>) -> Void) {
        let now = Date()
        let snapshot = CarDeckWidgetStore.load() ?? .empty
        let feedback = CarDeckWidgetStore.widgetFeedback
        let age = now.timeIntervalSince1970 - feedback.timestamp
        let pending = age >= 0 && age < 10 && (feedback.text.contains("正在下发") || feedback.text.contains("5 秒后") || feedback.text.contains("正在刷新"))
        let entries: [CarDeckEntry]
        if pending {
            entries = (0...5).map { offset in
                CarDeckEntry(date: now.addingTimeInterval(TimeInterval(offset)), snapshot: snapshot,
                    feedback: feedback.text, feedbackAt: feedback.timestamp)
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(6))))
        } else {
            entries = [CarDeckEntry(date: now, snapshot: snapshot, feedback: feedback.text, feedbackAt: feedback.timestamp)]
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
        }
    }
}

@main
struct CarDeckWidgetBundle: WidgetBundle {
    var body: some Widget {
        CarDeckWidget()
        CarDeckLockWidget()
    }
}

struct CarDeckWidget: Widget {
    let kind = "CarDeckWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CarDeckProvider()) { entry in
            CarDeckWidgetView(entry: entry)
                .containerBackground(for: .widget) { CD.background }
        }
        .configurationDisplayName("CarDeck 车况")
        .description("续航和实时车况；点按控车后等待回执，并在五秒后刷新状态。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct CarDeckWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CarDeckEntry

    private var s: CarDeckWidgetSnapshot { entry.snapshot ?? .empty }
    private var powerText: String { s.chargePowerKW.map { String(format: "%.1f kW", $0) } ?? "—" }
    private var chargingText: String {
        guard let charging = s.charging else { return "充电状态未知" }
        if charging { return s.chargerType ?? "充电中" }
        return s.chargerType == "未插枪" ? "未接充电枪" : "未充电"
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            case .systemMedium: medium
            default: large
            }
        }
        .padding(family == .systemSmall ? 13 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label("CARDECK", systemImage: "bolt.car.fill")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(CD.olive)
                Spacer(minLength: 2)
                FreshnessMark(snapshot: s)
            }
            Spacer(minLength: 1)
            HStack(alignment: .center, spacing: 9) {
                SOCRing(percent: s.hasSOC ? s.batteryPercent : nil, size: 52, lineWidth: 4)
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.rangeText).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    Text("KM RANGE").font(.system(size: 8, weight: .semibold, design: .monospaced)).foregroundStyle(CD.sub)
                }
            }
            Spacer(minLength: 1)
            HStack(alignment: .firstTextBaseline) {
                Label(powerText, systemImage: "bolt.fill").font(.system(size: 9, weight: .semibold, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                Text(s.tempText).font(.system(size: 7, weight: .medium, design: .monospaced)).foregroundStyle(CD.sub).lineLimit(1).minimumScaleFactor(0.65)
            }
            HStack(spacing: 6) {
                WidgetActionButton(kind: .lock, title: "门锁", symbol: s.locked ? "lock.fill" : "lock.open.fill", compact: true)
                WidgetActionButton(kind: .air, title: "空调", symbol: "snowflake", compact: true)
            }
            WidgetFeedbackLine(entry: entry, compact: true)
        }
        .foregroundStyle(CD.ink)
        .accessibilityLabel("CarDeck，电量 \(s.batteryText)，剩余续航 \(s.rangeText) 公里，充电功率 \(powerText)，\(s.freshnessText)")
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.vehicleName.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(CD.olive).lineLimit(1)
                Spacer(minLength: 4)
                FreshnessMark(snapshot: s)
            }
            HStack(alignment: .center, spacing: 14) {
                SOCRing(percent: s.hasSOC ? s.batteryPercent : nil, size: 70, lineWidth: 5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.rangeText).font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text("KM REMAINING").font(.system(size: 8, weight: .semibold, design: .monospaced)).foregroundStyle(CD.sub)
                }
                Spacer(minLength: 2)
                Rectangle().fill(CD.line).frame(width: 1, height: 62)
                VStack(alignment: .leading, spacing: 8) {
                    CompactMetric(label: "充电功率", value: powerText, symbol: "bolt.fill", tint: CD.olive)
                    CompactMetric(label: "油量", value: s.fuelText, symbol: "fuelpump.fill", tint: CD.coral)
                    CompactMetric(label: "车内 / 外", value: "\(s.insideText) / \(s.outsideText)", symbol: "thermometer.medium", tint: CD.ink)
                }.frame(minWidth: 90, alignment: .leading)
            }
            HStack(spacing: 6) {
                StatusChip(text: s.parkedStatusText, on: s.parkedKnown == true ? s.parked : nil)
                StatusChip(text: s.lockStatusText, on: s.lockKnown == true ? s.locked : nil)
                Text(chargingText).font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(CD.sub).lineLimit(1)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 2)
            HStack(spacing: 6) {
                WidgetActionButton(kind: .lock, title: s.locked ? "门锁" : "门锁", symbol: s.locked ? "lock.fill" : "lock.open.fill", compact: false)
                WidgetActionButton(kind: .air, title: s.acOn ? "关空调" : "开空调", symbol: "snowflake", compact: false)
                WidgetActionButton(kind: .trunk, title: s.trunkOpen ? "关尾门" : "开尾门", symbol: "car.rear.trunk.fill", compact: false)
                WidgetActionButton(kind: .findCar, title: "寻车", symbol: "location.fill", compact: false)
            }
            WidgetFeedbackLine(entry: entry, compact: false)
        }
        .foregroundStyle(CD.ink)
        .accessibilityLabel("CarDeck，电量 \(s.batteryText)，续航 \(s.rangeText) 公里，\(chargingText)，\(s.freshnessText)")
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label("CARDECK / LIVE TELEMETRY", systemImage: "bolt.car.fill")
                    .font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(CD.olive)
                Spacer(minLength: 4)
                FreshnessMark(snapshot: s)
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    SOCRing(percent: s.hasSOC ? s.batteryPercent : nil, size: 110, lineWidth: 7)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(s.rangeText).font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                        Text("km").font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(CD.olive)
                    }
                    Text("剩余综合续航").font(.system(size: 9, weight: .medium)).foregroundStyle(CD.sub)
                }
                Rectangle().fill(CD.line).frame(width: 1)
                VStack(alignment: .leading, spacing: 11) {
                    TerminalMetric(label: "充电功率", value: powerText, unit: "", symbol: "bolt.fill")
                    TerminalMetric(label: "充电状态", value: chargingText, unit: "", symbol: "powerplug.fill")
                    TerminalMetric(label: "电压 / 电流", value: "\(s.voltageText) / \(s.currentText)", unit: "", symbol: "waveform.path.ecg")
                    TerminalMetric(label: "电池温度", value: s.batteryTemperature ?? "—", unit: "", symbol: "thermometer.medium")
                    TerminalMetric(label: "油量", value: s.fuelText, unit: "", symbol: "fuelpump.fill")
                    TerminalMetric(label: "车内 / 外", value: "\(s.insideText) / \(s.outsideText)", unit: "", symbol: "thermometer")
                    TerminalMetric(label: "车辆状态", value: "\(s.parkedStatusText) · \(s.lockStatusText)", unit: "", symbol: "car.side.fill")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                WidgetActionButton(kind: .lock, title: "门锁", symbol: s.locked ? "lock.fill" : "lock.open.fill", compact: false)
                WidgetActionButton(kind: .air, title: s.acOn ? "关空调" : "开空调", symbol: "snowflake", compact: false)
                WidgetActionButton(kind: .trunk, title: s.trunkOpen ? "关尾门" : "开尾门", symbol: "car.rear.trunk.fill", compact: false)
                WidgetActionButton(kind: .findCar, title: "寻车", symbol: "location.fill", compact: false)
            }
            WidgetFeedbackLine(entry: entry, compact: false)
            HStack {
                Text(s.vehicleName).font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(CD.sub)
                Spacer()
                Text(s.freshnessText).font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(CD.sub).lineLimit(1)
            }
        }
        .foregroundStyle(CD.ink)
        .accessibilityLabel("CarDeck 车况：电量 \(s.batteryText)，续航 \(s.rangeText) 公里，\(chargingText)，\(s.freshnessText)")
    }
}

private enum WidgetActionKind { case lock, air, trunk, findCar }

private struct WidgetActionButton: View {
    let kind: WidgetActionKind
    let title: String
    let symbol: String
    let compact: Bool
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var feedback: (text: String, timestamp: TimeInterval, requestID: String) { CarDeckWidgetStore.widgetFeedback }
    private var pendingText: Bool { feedback.text.contains("正在下发") || feedback.text.contains("5 秒后") || feedback.text.contains("正在刷新") }
    private var isPending: Bool { pendingText && Date().timeIntervalSince1970 - feedback.timestamp < 20 }
    private var isReady: Bool { !pendingText && !feedback.text.isEmpty && Date().timeIntervalSince1970 - feedback.timestamp < 20 }
    private var didFail: Bool { feedback.text.contains("失败") || feedback.text.contains("未确认") }
    private var tint: Color { didFail ? CD.coral : (renderingMode == .fullColor ? CD.olive : .primary) }

    private func buttonContents(isPressed: Bool) -> some View {
        VStack(spacing: compact ? 3 : 4) {
            Image(systemName: isPending ? "hourglass" : didFail ? "exclamationmark.circle.fill" : isReady ? "checkmark.circle.fill" : symbol)
                .font(.system(size: compact ? 12 : 15, weight: .semibold))
                .symbolEffect(.pulse, isActive: isPending)
            Text(isPending ? "等待" : isReady ? "完成" : title)
                .font(.system(size: compact ? 8 : 9, weight: .semibold, design: .monospaced))
                .lineLimit(1).minimumScaleFactor(0.65)
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
        .frame(height: compact ? 34 : 42)
        .background(RoundedRectangle(cornerRadius: 9).fill(isPressed ? tint.opacity(0.25) : tint.opacity(isPending ? 0.14 : 0.08)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(tint.opacity(isPressed || isPending ? 0.55 : 0.18), lineWidth: 1))
        .contentTransition(.symbolEffect(.replace))
    }

    @ViewBuilder
    private var commandButton: some View {
        switch kind {
        case .lock:
            Button(intent: WidgetToggleLockIntent()) { buttonContents(isPressed: false) }
                .buttonStyle(WidgetActionButtonStyle(contents: { buttonContents(isPressed: $0) }))
        case .air:
            Button(intent: WidgetToggleAirIntent()) { buttonContents(isPressed: false) }
                .buttonStyle(WidgetActionButtonStyle(contents: { buttonContents(isPressed: $0) }))
        case .trunk:
            Button(intent: WidgetToggleTrunkIntent()) { buttonContents(isPressed: false) }
                .buttonStyle(WidgetActionButtonStyle(contents: { buttonContents(isPressed: $0) }))
        case .findCar:
            Button(intent: WidgetFindCarIntent()) { buttonContents(isPressed: false) }
                .buttonStyle(WidgetActionButtonStyle(contents: { buttonContents(isPressed: $0) }))
        }
    }

    var body: some View {
        commandButton
            .accessibilityLabel("\(title)，\(isPending ? feedback.text : "点按后五秒刷新车况")")
            .accessibilityHint("仅在车辆回执成功后刷新车况")
    }
}

private struct WidgetActionButtonStyle<Label: View>: ButtonStyle {
    let contents: (Bool) -> Label
    func makeBody(configuration: Configuration) -> some View {
        contents(configuration.isPressed)
    }
}

private struct WidgetFeedbackLine: View {
    let entry: CarDeckEntry
    let compact: Bool
    private var isFresh: Bool { Date().timeIntervalSince1970 - entry.feedbackAt < 20 }
    private var text: String {
        guard isFresh && !entry.feedback.isEmpty else { return "点击控车 · 5 秒后读取车况" }
        if entry.feedback.contains("5 秒后") {
            let remaining = max(1, 5 - Int(Date().timeIntervalSince1970 - entry.feedbackAt))
            let title = entry.feedback.components(separatedBy: " · ").first ?? "控车"
            return "\(title) · \(remaining) 秒后刷新"
        }
        return entry.feedback
    }
    private var failed: Bool { text.contains("失败") || text.contains("未确认") }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: failed ? "exclamationmark.circle.fill" : isFresh ? "checkmark.circle.fill" : "arrow.clockwise.circle")
                .font(.system(size: compact ? 8 : 9, weight: .semibold))
            Text(text).font(.system(size: compact ? 7 : 8, weight: .medium, design: .monospaced))
                .lineLimit(1).minimumScaleFactor(0.55)
            Spacer(minLength: 0)
        }
        .foregroundStyle(failed ? CD.coral : isFresh ? CD.olive : CD.sub)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("控车反馈：\(text)")
    }
}

private struct SOCRing: View {
    let percent: Int?
    let size: CGFloat
    let lineWidth: CGFloat
    var body: some View {
        ZStack {
            Circle().stroke(CD.line, lineWidth: lineWidth)
            if let percent, (0...100).contains(percent) {
                Circle().trim(from: 0, to: CGFloat(percent) / 100)
                    .stroke(CD.olive, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Text(percent.map { "\($0)%" } ?? "—")
                .font(.system(size: size * 0.23, weight: .bold, design: .monospaced)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.55)
                .foregroundStyle(CD.ink)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(percent.map { "电量 \($0)%" } ?? "电量未知")
    }
}

private struct FreshnessMark: View {
    let snapshot: CarDeckWidgetSnapshot
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(snapshot.online ? CD.ok : CD.coral).frame(width: 5, height: 5)
            Text(snapshot.online ? "LIVE" : "STALE").font(.system(size: 8, weight: .bold, design: .monospaced))
        }
        .foregroundStyle(snapshot.online ? CD.ok : CD.coral)
        .accessibilityLabel(snapshot.freshnessText)
    }
}

private struct CompactMetric: View {
    let label: String
    let value: String
    let symbol: String
    let tint: Color
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: symbol).font(.system(size: 8, weight: .semibold)).foregroundStyle(tint)
            Text(label).font(.system(size: 7, weight: .medium)).foregroundStyle(CD.sub).lineLimit(1)
            Spacer(minLength: 2)
            Text(value).font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(CD.ink).lineLimit(1).minimumScaleFactor(0.65)
        }
    }
}

private struct TerminalMetric: View {
    let label: String
    let value: String
    let unit: String
    let symbol: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(CD.olive).frame(width: 12)
            Text(label.uppercased()).font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundStyle(CD.sub).lineLimit(1)
            Spacer(minLength: 3)
            Text(unit.isEmpty ? value : value + unit).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(CD.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(label)，\(value)\(unit)")
    }
}

private struct StatusChip: View {
    let text: String
    let on: Bool?
    private var tint: Color { on.map { $0 ? CD.ok : CD.coral } ?? CD.sub }
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(tint).frame(width: 5, height: 5)
            Text(text).font(.system(size: 8, weight: .semibold, design: .monospaced)).foregroundStyle(tint).lineLimit(1)
        }
    }
}
