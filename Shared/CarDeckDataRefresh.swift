import ActivityKit
import Foundation
import WidgetKit
import CryptoKit

/// 一次车况拉取的产物：更新后的共享快照 + 原始 data。
@available(iOS 17.0, *)
struct CarDeckFetched {
    let snap: CarDeckWidgetSnapshot
    let data: NSDictionary?
    let lease: CarDeckLiveFetchLease
}

/// App 与组件共用：拉一次 car/data，写共享快照；run() 额外推实时活动与组件刷新。
@available(iOS 17.0, *)
enum CarDeckDataRefresh {

    static func num(_ d: NSDictionary?, _ keys: [String]) -> Double? {
        guard let d else { return nil }
        for k in keys {
            if let v = d[k] as? NSNumber { return v.doubleValue }
            if let v = d[k] as? String, let x = Double(v) { return x }
        }
        return nil
    }

    static func on(_ d: NSDictionary?, _ keys: [String]) -> Bool? {
        guard let d else { return nil }
        for k in keys {
            if let v = d[k] as? NSNumber { return v.boolValue }
            if let v = d[k] as? String {
                let s = v.lowercased()
                if ["1", "true", "on", "open"].contains(s) { return true }
                if ["0", "false", "off", "close", "closed"].contains(s) { return false }
            }
        }
        return nil
    }

    private static func currentLease() -> CarDeckLiveFetchLease {
        CarDeckLiveFetchLease(generation: CCAPI.accountGeneration(), car: CCAPI.carId() ?? "",
            seed: CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.identitySeed"),
            identity: CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.activeIdentity"))
    }

    /// 只拉数据、写快照，不做活动推送。开关类判方向用这个。
    static func fetch() async -> CarDeckFetched? {
        let started = Date()
        let lease = currentLease()
        let fetched: (data: NSDictionary?, online: Bool, error: Error?) = await withCheckedContinuation { c in
            CCAPI.fetchAll { data, _loc, _detail, online, error in
                c.resume(returning: (data as NSDictionary?, online, error as Error?))
            }
        }
        guard lease.isCurrent(currentLease()),
              let data = fetched.data, data.count > 0 else { return nil }

        let telemetry = CarDeckTelemetry(data: data, online: fetched.online, requestedAt: started,
            vehicleName: CarDeckWidgetStore.load()?.vehicleName ?? "未获取")
        let snap = telemetry.snapshot
        guard lease.isCurrent(currentLease()) else { return nil }
        CarDeckWidgetStore.save(snap)
        return CarDeckFetched(snap: snap, data: data, lease: lease)
    }

    /// 刷新车况：fetch + 实时活动 + 组件刷新 + 一句人话。
    @discardableResult
    static func run() async -> String {
        guard let f = await fetch() else {
            let msg = "刷新失败：没拿到车辆数据"
            CarDeckWidgetStore.saveControlNote(msg)
            return msg
        }
        guard f.lease.isCurrent(currentLease()) else { return "账户已切换：已忽略旧刷新结果" }
        if let data = f.data {
            await pushActivities(data: data, snap: f.snap, lease: f.lease)
        }
        guard f.lease.isCurrent(currentLease()) else { return "账户已切换：已忽略旧刷新结果" }
        WidgetCenter.shared.reloadAllTimelines()

        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)
        let text = f.snap.online
            ? "已请求 \(stamp) · \(f.snap.batteryText) · \(f.snap.rangeText) km · \(f.snap.freshnessText)"
            : "已刷新 \(stamp) · 车辆离线，数据可能是旧的"
        CarDeckWidgetStore.saveControlNote(text)
        return text
    }

    private static func pushActivities(data: NSDictionary, snap: CarDeckWidgetSnapshot,
                                       lease: CarDeckLiveFetchLease) async {
        let telemetry = CarDeckTelemetry(data: data, online: snap.online,
            requestedAt: Date(timeIntervalSince1970: snap.requestedAt ?? 0), vehicleName: snap.vehicleName)
        // Reuse the live activity's existing display preferences; an extension never creates a session.
        guard let act = Activity<CarDeckActivityAttributes>.activities.first(where: { !$0.content.state.isPreview }) else { return }
        let old = act.content.state
        let flags: [(String, Bool)] = [("power",old.showPower),("range",old.showRange),("eta",old.showEta),
            ("voltage",old.showVoltage),("current",old.showCurrent),("energy",old.showEnergy),
            ("temp",old.showTemp),("soh",old.showSoh),("evRange",old.showEvRange),
            ("fuelRange",old.showFuelRange),("cabin",old.showCabin),("odo",old.showOdo)]
        let items = Set(flags.filter { $0.1 }.map { $0.0 })
        guard lease.permitsActivity(current: currentLease(), activityIdentity: old.accountIdentity),
              let seed = lease.seed, let identity = lease.identity else { return }
        let digest = SHA256.hash(data: Data((seed + ":" + lease.car).utf8))
        let verified = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        guard verified == identity else { return }
        var state = telemetry.activityState(items: items, compact: old.compactMetric)
        state.accountIdentity = identity
        state.layoutJSON = old.layoutJSON
        await CarDeckActivityUpdater.shared.submit(state, vehicle: snap.vehicleName, lease: lease)
    }
}
