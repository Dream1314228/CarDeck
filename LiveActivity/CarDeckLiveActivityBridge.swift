import ActivityKit
import Foundation
import CryptoKit

/// 主 App 调用的 ActivityKit 桥。只在充电时保留一个活动；
/// 非充电状态或用户关闭开关时立即结束。预览在 30 秒后标记过期，进程运行时尽力结束。
@available(iOS 16.2, *)
@objcMembers
public final class CarDeckLiveActivityBridge: NSObject {
    private static let enabledKey = "cardeck.liveActivity.enabled"
    private static let itemsKey = "cardeck.liveActivity.items"
    private static let compactKey = "cardeck.liveActivity.compact"
    // Opt-in only after Push Notifications capability and signing are configured.
    // No token or vehicle credential is sent anywhere by this client.
    private static var remoteUpdatesEnabled: Bool {
        Bundle.main.object(forInfoDictionaryKey: "CarDeckLiveActivityRemoteUpdatesEnabled") as? Bool == true
    }
    private static func requestActivity(attributes: CarDeckActivityAttributes,
                                        content: ActivityContent<CarDeckActivityAttributes.ContentState>) throws {
        let activity = try Activity.request(attributes: attributes, content: content,
                                           pushType: remoteUpdatesEnabled ? .token : nil)
        if remoteUpdatesEnabled {
            Task {
                for await token in activity.pushTokenUpdates {
                    let hex = token.map { String(format: "%02x", $0) }.joined()
                    // Local integration seam only; server transport is deliberately absent.
                    UserDefaults.standard.set(hex, forKey: "cardeck.liveActivity.updateToken." + activity.id)
                    NotificationCenter.default.post(name: Notification.Name("CarDeckLiveActivityTokenDidChange"),
                                                    object: nil, userInfo: ["activityID": activity.id])
                }
                UserDefaults.standard.removeObject(forKey: "cardeck.liveActivity.updateToken." + activity.id)
            }
        }
    }
    private static let layoutKey = "liveActivityLayoutJSON"
    private static let identityKey = "cardeck.liveActivity.identitySeed"
    private static let epochLock = NSLock()
    private static var accountEpoch = 0

    private static func captureIdentity() -> (Int, String) {
        epochLock.lock(); defer { epochLock.unlock() }
        let defaults = UserDefaults.standard
        let seed = defaults.string(forKey: identityKey) ?? UUID().uuidString
        defaults.set(seed, forKey: identityKey)
        let car = CCAPI.carId() ?? ""
        let digest = SHA256.hash(data: Data((seed + ":" + car).utf8))
        let identity = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        CarDeckWidgetStore.defaults?.set(seed, forKey: identityKey)
        CarDeckWidgetStore.defaults?.set(identity, forKey: "cardeck.liveActivity.activeIdentity")
        return (accountEpoch, identity)
    }

    @objc public static func invalidateAccount() {
        epochLock.lock()
        accountEpoch += 1
        let epoch = accountEpoch
        UserDefaults.standard.set(UUID().uuidString, forKey: identityKey)
        CarDeckWidgetStore.defaults?.removeObject(forKey: identityKey)
        CarDeckWidgetStore.defaults?.removeObject(forKey: "cardeck.liveActivity.activeIdentity")
        epochLock.unlock()
        Task { await CarDeckActivityUpdater.shared.invalidateAccount(epoch: epoch) }
    }

    @objc public static func preferences() -> NSDictionary {
        let saved = CarDeckLivePreferenceStore.read(CarDeckWidgetStore.defaults)
            ?? CarDeckLivePreferenceStore.read(UserDefaults.standard)
        let config = CarDeckLiveConfiguration.decode(saved?.layoutJSON ?? UserDefaults.standard.string(forKey: layoutKey))
            ?? CarDeckLiveConfiguration()
        return ["liveActivityLayoutJSON": config.compactJSON() ?? "{\"v\":1}",
                "liveActivityEnabled": isEnabled,
                "liveActivityRefreshTargetSeconds": 300,
                "liveActivityRemoteConfigured": false]
    }

    @objc(savePreferencesWithEnabled:layoutJSON:)
    public static func savePreferences(enabled: Bool, layoutJSON: String) -> NSDictionary {
        guard let config = CarDeckLiveConfiguration.decode(layoutJSON),
              let normalized = config.compactJSON() else {
            return ["ok": false, "error": "配置无效或超过 2048 字节，请减少自定义项"]
        }
        let defaults = UserDefaults.standard
        guard let saved = CarDeckLivePreferenceStore.publish(layoutJSON: normalized, enabled: enabled,
                local: defaults, shared: CarDeckWidgetStore.defaults) else {
            return ["ok": false, "error": "设置保存失败，未确认共享配置写入"]
        }
        // Compatibility mirrors; the single revisioned record above is authoritative.
        defaults.set(normalized, forKey: layoutKey)
        defaults.set(enabled, forKey: enabledKey)
        CarDeckWidgetStore.defaults?.set(enabled, forKey: enabledKey)
        refreshExistingPreferences(saved.revision)
        return ["ok": true, "layoutJSON": normalized, "enabled": enabled]
    }

    private static func refreshExistingPreferences(_ revision: Int64) {
        let (epoch, identity) = captureIdentity()
        Task {
            await CarDeckActivityUpdater.shared.applyPreferences(revision: revision, identity: identity, epoch: epoch)
        }
    }

    private static let allItems = [
        "power", "range", "eta", "voltage", "current", "energy",
        "temp", "soh", "evRange", "fuelRange", "cabin", "odo"
    ]

    private static var isEnabled: Bool {
        if let saved = CarDeckLivePreferenceStore.read(CarDeckWidgetStore.defaults) { return saved.enabled }
        if UserDefaults.standard.object(forKey: enabledKey) == nil { return true }
        return UserDefaults.standard.bool(forKey: enabledKey)
    }

    private static func selectedItems() -> Set<String> {
        let raw = UserDefaults.standard.string(forKey: itemsKey)
            ?? allItems.joined(separator: ",")
        let selected = raw.split(separator: ",").map(String.init).filter { allItems.contains($0) }
        return selected.isEmpty ? Set(allItems) : Set(selected)
    }

    private static func compactMetric() -> String {
        let raw = UserDefaults.standard.string(forKey: compactKey) ?? "power"
        return ["power", "range", "eta"].contains(raw) ? raw : "power"
    }

    @objc(setPreferencesWithEnabled:items:compact:)
    public static func setPreferences(enabled: Bool, items: String, compact: String) {
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        UserDefaults.standard.set(items, forKey: itemsKey)
        UserDefaults.standard.set(compact, forKey: compactKey)

        CarDeckWidgetStore.defaults?.set(enabled, forKey: enabledKey)
        if !enabled { stop() }

    }

    @objc(updateWithData:online:vehicleName:)
    public static func update(data: NSDictionary, online: Bool, vehicleName: String) {
        let telemetry = CarDeckTelemetry(data: data, online: online, requestedAt: Date(), vehicleName: vehicleName)
        var state = telemetry.activityState(items: selectedItems(), compact: compactMetric())
        let (epoch, identity) = captureIdentity()
        state.accountIdentity = identity
        state.layoutJSON = preferences()["liveActivityLayoutJSON"] as? String
        let enabled = isEnabled
        Task {
            await CarDeckActivityUpdater.shared.submit(state, vehicle: vehicleName, allowCreate: true, enabled: enabled, epoch: epoch) { content in
                try requestActivity(attributes: CarDeckActivityAttributes(vehicleName: vehicleName), content: content)
            }
        }
    }

    /// 手动预览：不依赖当前是否充电；使用独立演示值，30 秒后标记过期。
    @objc public static func preview() -> Bool {
        // Temporary appearance preview is independent of the real-activity preference.
        // Never create a demo beside a real charging activity.
        let activities = Activity<CarDeckActivityAttributes>.activities
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              !activities.contains(where: { !$0.content.state.isPreview }) else { return false }
        guard !activities.contains(where: { $0.content.state.isPreview && ($0.content.state.previewEndsAt ?? .distantFuture) > Date() }) else { return false }
        let expiredPreviews = activities.filter { $0.content.state.isPreview }
        for activity in expiredPreviews where activity.content.state.previewEndsAt == nil { return false }
        let items = selectedItems()
        let compact = compactMetric()
        var base = CarDeckActivityAttributes.ContentState(
            soc: 62, powerKw: 3.3, rangeKm: 447, minutesToFull: 80,
            energyKWh: 11.4, voltage: 359.4, current: 9.2,
            charging: true, updatedAt: Date(),
            showPower: true, showRange: true, showEta: true,
            showVoltage: true, showCurrent: true, showEnergy: true,
            showTemp: false, showSoh: false, showEvRange: false,
            showFuelRange: false, showCabin: false, showOdo: false,
            compactMetric: "power", temperature: "12–13°C",
            soh: 96, evRangeKm: 75, fuelRangeKm: 372,
            cabinTemp: 19, odometerKm: 2846, isPreview: true
        )
        base.charging = true
        base.updatedAt = Date()
        base.isPreview = true
        base.showPower = items.contains("power")
        base.showRange = items.contains("range")
        base.showEta = items.contains("eta")
        base.showVoltage = items.contains("voltage")
        base.showCurrent = items.contains("current")
        base.showEnergy = items.contains("energy")
        base.showTemp = items.contains("temp")
        base.showSoh = items.contains("soh")
        base.showEvRange = items.contains("evRange")
        base.showFuelRange = items.contains("fuelRange")
        base.showCabin = items.contains("cabin")
        base.showOdo = items.contains("odo")
        base.compactMetric = compact
        base.previewEndsAt = Date().addingTimeInterval(30)
        base.sourceTimeKnown = true
        base.online = true
        base.chargingKnown = true

        let (epoch, identity) = captureIdentity()
        base.accountIdentity = identity
        base.layoutJSON = preferences()["liveActivityLayoutJSON"] as? String
        base.outsideTemp = -3
        base.minutesMeaningKnown = true
        base.etaIsEstimate = true
        base.gunType = "交流 AC · 演示"
        let attributes = CarDeckActivityAttributes(vehicleName: "CarDeck 演示")
        Task {
            for activity in expiredPreviews { await activity.end(nil, dismissalPolicy: .immediate) }
            await CarDeckActivityUpdater.shared.submit(base, vehicle: attributes.vehicleName, allowCreate: true, epoch: epoch) { content in
                _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
            }
            try? await Task.sleep(nanoseconds: 30 * 1_000_000_000)
            // Best effort cleanup remains expiry guarded in the updater.
            await CarDeckActivityUpdater.shared.expirePreviews()
        }
        return true
    }

    @objc public static func stopPreview() {
        let (epoch, _) = captureIdentity()
        Task { await CarDeckActivityUpdater.shared.endPreview(epoch: epoch) }
    }

    @objc public static func stop() {
        let (epoch, _) = captureIdentity()
        Task { await CarDeckActivityUpdater.shared.submit(nil, vehicle: "", enabled: false, epoch: epoch) }
    }
}
