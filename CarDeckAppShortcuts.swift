import AppIntents

@available(iOS 17.0, *)
struct CarDeckAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LockDoorIntent(), phrases: ["用 \(.applicationName) 锁车", "\(.applicationName) 锁车"], shortTitle: "锁车", systemImageName: "lock.fill")
        AppShortcut(intent: UnlockDoorIntent(), phrases: ["用 \(.applicationName) 解锁", "\(.applicationName) 解锁"], shortTitle: "解锁", systemImageName: "lock.open.fill")
        AppShortcut(intent: CloseWindowIntent(), phrases: ["用 \(.applicationName) 关窗"], shortTitle: "关窗", systemImageName: "rectangle.split.2x1")
        AppShortcut(intent: OpenAirIntent(), phrases: ["用 \(.applicationName) 开空调"], shortTitle: "开空调", systemImageName: "snowflake")
        AppShortcut(intent: CloseAirIntent(), phrases: ["用 \(.applicationName) 关空调"], shortTitle: "关空调", systemImageName: "power")
        AppShortcut(intent: OpenTrunkIntent(), phrases: ["用 \(.applicationName) 开尾门"], shortTitle: "开尾门", systemImageName: "bag.fill")
        AppShortcut(intent: FindCarIntent(), phrases: ["用 \(.applicationName) 寻车"], shortTitle: "寻车", systemImageName: "location.fill")
        AppShortcut(intent: RefreshVehicleIntent(), phrases: ["用 \(.applicationName) 刷新车况", "\(.applicationName) 刷新车况"], shortTitle: "刷新车况", systemImageName: "arrow.clockwise")
        AppShortcut(intent: StartEngineIntent(), phrases: ["用 \(.applicationName) 启动发动机", "\(.applicationName) 启动发动机"], shortTitle: "启动发动机", systemImageName: "engine.combustion")
        AppShortcut(intent: StopEngineIntent(), phrases: ["用 \(.applicationName) 关闭发动机", "\(.applicationName) 关闭发动机"], shortTitle: "关闭发动机", systemImageName: "engine.combustion.fill")
    }
}
