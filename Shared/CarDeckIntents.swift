import AppIntents
import Foundation

// MARK: - Widget 控车：回执后延迟五秒读取车况

@available(iOS 17.0, *)
private enum WidgetCommandRunner {
    static func perform(_ action: CarDeckAction) async -> CarDeckOutcome {
        let requestID = CarDeckWidgetStore.beginWidgetAction(action.shortTitle)
        let outcome = await CarDeckExec.perform(action)
        guard outcome.ok else {
            let message = "\(CarDeckExec.dialog(outcome))；车况未刷新。"
            CarDeckWidgetStore.saveWidgetFeedback(message, requestID: requestID)
            return outcome
        }
        CarDeckWidgetStore.saveWidgetFeedback("\(outcome.title) · 已收到执行回执 · 5 秒后刷新", requestID: requestID, refreshTimestamp: false)
        let elapsed = Date().timeIntervalSince1970 - CarDeckWidgetStore.widgetFeedback.timestamp
        let remaining = max(0, 5 - elapsed)
        if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
        CarDeckWidgetStore.saveWidgetFeedback("\(outcome.title) · 正在刷新车况", requestID: requestID)
        let refresh = await CarDeckDataRefresh.run()
        CarDeckWidgetStore.saveWidgetFeedback("\(outcome.title) · \(refresh)", requestID: requestID)
        return outcome
    }
}

@available(iOS 17.0, *)
struct WidgetToggleLockIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 门锁开关"
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let result = await WidgetCommandRunner.perform(.toggleLock)
        return .result(value: result.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(result)))
    }
}

@available(iOS 17.0, *)
struct WidgetToggleAirIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 空调开关"
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let result = await WidgetCommandRunner.perform(.toggleAir)
        return .result(value: result.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(result)))
    }
}

@available(iOS 17.0, *)
struct WidgetToggleTrunkIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 尾门开关"
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let result = await WidgetCommandRunner.perform(.toggleTrunk)
        return .result(value: result.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(result)))
    }
}

@available(iOS 17.0, *)
struct WidgetFindCarIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 寻车"
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let result = await WidgetCommandRunner.perform(.findCar)
        return .result(value: result.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(result)))
    }
}

// MARK: - 明确动作

@available(iOS 17.0, *)
struct LockDoorIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 锁车"
    static var description = IntentDescription("远程锁车。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.lock)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct UnlockDoorIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 解锁"
    static var description = IntentDescription("远程解锁车门。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.unlock)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct OpenTrunkIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 开尾门"
    static var description = IntentDescription("远程打开尾门。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.trunkOpen)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct CloseTrunkIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 关尾门"
    static var description = IntentDescription("远程关闭尾门。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.trunkClose)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct CloseWindowIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 关窗"
    static var description = IntentDescription("远程关闭车窗。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.windowClose)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct OpenWindowIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 开窗"
    static var description = IntentDescription("远程打开车窗。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.windowOpen)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct WindowSlitIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 车窗留缝"
    static var description = IntentDescription("远程把车窗留一条缝。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.windowSlit)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct TiltSunroofIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 天窗起翘"
    static var description = IntentDescription("天窗后部翘起。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.sunroofLift)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct OpenAirIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 开空调"
    static var description = IntentDescription("远程开空调，可设置温度、风量和模式。")
    static var openAppWhenRun = false
    @Parameter(title: "温度 °C") var temperature: Int?
    @Parameter(title: "风量 1–5") var windPower: Int?
    @Parameter(title: "模式 1–3") var airModel: Int?
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let air: [String: Any] = [
            "temperature": temperature ?? 24,
            "windPower": windPower ?? 3,
            "airModel": airModel ?? 1
        ]
        let o = await CarDeckExec.perform(.airOn, air: air)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct CloseAirIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 关空调"
    static var description = IntentDescription("远程关闭空调。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.airOff)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct FindCarIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 寻车"
    static var description = IntentDescription("远程闪灯鸣笛寻车。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.findCar)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct WhistleIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 鸣笛"
    static var description = IntentDescription("远程鸣笛。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.whistle)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct FlashLightIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 闪灯"
    static var description = IntentDescription("远程闪灯。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.flashLight)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct StartEngineIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 启动发动机"
    static var description = IntentDescription("远程启动发动机。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.engineStart)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct StopEngineIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 关闭发动机"
    static var description = IntentDescription("远程关闭发动机。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.engineStop)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

// MARK: - 开关（组件按钮用）：执行前读实时车况定方向

@available(iOS 17.0, *)
struct ToggleLockIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 门锁开关"
    static var description = IntentDescription("先读实时车况再决定锁车还是解锁，返回值说明这次做了什么。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.toggleLock)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct ToggleTrunkIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 尾门开关"
    static var description = IntentDescription("先读实时车况再决定开或关尾门。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.toggleTrunk)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct ToggleAirIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 空调开关"
    static var description = IntentDescription("先读实时车况再决定开或关空调。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.toggleAir)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

@available(iOS 17.0, *)
struct ToggleSunroofIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 天窗开关"
    static var description = IntentDescription("先读实时车况再决定开或关天窗。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let o = await CarDeckExec.perform(.toggleSunroof)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

// MARK: - 统一入口：一次带上动作，Shortcuts 里只加一条也能切全部动作

@available(iOS 17.0, *)
struct CarDeckControlIntent: AppIntent {
    static var title: LocalizedStringResource = "CarDeck 控车"
    static var description = IntentDescription("选一个动作远程控车；开关类会先读实时车况再定方向。")
    static var openAppWhenRun = false

    @Parameter(title: "动作") var action: CarDeckAction
    @Parameter(title: "温度 °C") var temperature: Int?
    @Parameter(title: "风量 1–5") var windPower: Int?
    @Parameter(title: "模式 1–3") var airModel: Int?

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        var air: [String: Any]? = nil
        if action == .airOn || action == .toggleAir {
            air = ["temperature": temperature ?? 24,
                   "windPower": windPower ?? 3,
                   "airModel": airModel ?? 1]
        }
        let o = await CarDeckExec.perform(action, air: air)
        return .result(value: o.json, dialog: IntentDialog(stringLiteral: CarDeckExec.dialog(o)))
    }
}

// MARK: - 刷新车况（后台也能跑）

@available(iOS 17.0, *)
struct RefreshVehicleIntent: AppIntent {
    static var title: LocalizedStringResource = "刷新车况"
    static var description = IntentDescription("立刻拉一次车辆数据，顺带更新共享快照、组件和灵动岛。")
    static var openAppWhenRun = false
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let text = await CarDeckDataRefresh.run()
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}
