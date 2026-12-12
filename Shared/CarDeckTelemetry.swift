import Foundation
import CoreFoundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Missing numeric values use -1 only at the Codable boundary; views render them as —.
/// Temperatures use -1000 because a negative temperature is valid telemetry.
struct CarDeckTelemetry {
    let data: NSDictionary
    let online: Bool
    let requestedAt: Date
    let vehicleName: String

    static func number(_ data: NSDictionary, _ keys: [String]) -> Double? {
        for key in keys {
            let raw = data[key]
            // JSON booleans bridge to NSNumber too, but are not numeric telemetry.
            if let n = raw as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { continue }
            let value = (raw as? NSNumber)?.doubleValue ?? (raw as? String).flatMap(Double.init)
            if let value, value.isFinite { return value }
        }
        return nil
    }
    func number(_ keys: [String]) -> Double? { Self.number(data, keys) }
    func nonnegative(_ keys: [String]) -> Double? {
        guard let v = number(keys), v >= 0, v < Double(Int.max) else { return nil }
        return v
    }
    func integer(_ keys: [String]) -> Int {
        guard let value = nonnegative(keys), value.rounded() < Double(Int.max) else { return -1 }
        return Int(value.rounded())
    }
    var soc: Int {
        guard let v = number(["socDsp", "soc", "remainPower"]), (0...100).contains(v) else { return -1 }
        return Int(v.rounded())
    }
    var sourceAt: Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.isLenient = false
        // Server response/request time is never a vehicle sample time. An explicitly invalid
        // primary time is not hidden by falling back to an older GPS timestamp.
        for key in ["lastUpdatedTime", "gpsTime"] {
            guard let raw = data[key] as? String, !raw.isEmpty else { continue }
            let text = String(raw.prefix(19))
            guard text.count == 19, let date = formatter.date(from: text),
                  formatter.string(from: date) == text, date.timeIntervalSince1970 > 0,
                  date <= requestedAt, date <= Date() else { continue }
            return date
        }
        return nil
    }
    var range: Int {
        if let v = nonnegative(["totalRangeKm", "enduranceMileage"]), v.rounded() < Double(Int.max) { return Int(v.rounded()) }
        guard let ev = nonnegative(["remainedPowerMile"]), let fuel = nonnegative(["remainedOilMile"]),
              ev + fuel < Double(Int.max), (ev + fuel).rounded() < Double(Int.max) else { return -1 }
        return Int((ev + fuel).rounded())
    }
    /// Project mapping shared with CCEstimator: AC/DC 1 or 2 means connected, 0 disconnected.
    /// Unknown codes remain unknown; missing fields never become a real zero or unplugged state.
    enum GunState: Equatable { case plugged, unplugged, unknown, missing }
    var gunState: GunState {
        let ac = number(["acChargeGunConnectionState"])
        let dc = number(["dcDhargeGunConnectionState"])
        if ac != nil || dc != nil {
            if ac == 1 || ac == 2 || dc == 1 || dc == 2 { return .plugged }
            if (ac == nil || ac == 0) && (dc == nil || dc == 0) { return .unplugged }
            return .unknown
        }
        guard let combined = number(["chargingGunConnectionState"]) else { return .missing }
        if combined == 0 { return .unplugged }
        if combined == 1 || combined == 2 { return .plugged }
        return .unknown
    }
    var gunIn: Bool? {
        switch gunState {
        case .plugged: return true
        case .unplugged: return false
        case .unknown, .missing: return nil
        }
    }
    var gunType: String? {
        switch gunState {
        case .plugged:
            let ac = number(["acChargeGunConnectionState"]), dc = number(["dcDhargeGunConnectionState"])
            if (ac == 1 || ac == 2) && (dc == 1 || dc == 2) { return "双枪·待核" }
            if dc == 1 || dc == 2 { return "直流 DC" }
            if ac == 1 || ac == 2 { return "交流 AC" }
            return "已插枪"
        case .unplugged: return "未插枪"
        case .unknown: return "枪码待核"
        case .missing: return nil
        }
    }
    var powerIsEstimate: Bool {
        if gunIn == false { return false }
        if let direct = nonnegative(["dcacRealPower", "chargePowerKw", "chargingPower"]), direct > 0.05 {
            return false
        }
        let amp = nonnegative(["totalCurrent"]) ?? 0
        if let pack = nonnegative(["totalVoltage"]), pack > 0, amp > 0.1 { return true }
        if let ac = nonnegative(["acPowerExternalVal"]), ac > 0, amp > 0.1 { return true }
        return false
    }
    /// Match the native charging page. Fallback power is explicitly marked as an estimate in the UI.
    var power: Double {
        if gunIn == false { return 0 }
        if let direct = nonnegative(["dcacRealPower", "chargePowerKw", "chargingPower"]), direct > 0.05 { return direct }
        let amp = nonnegative(["totalCurrent"]) ?? 0
        if let pack = nonnegative(["totalVoltage"]), pack > 0, amp > 0.1 { return pack * amp / 1000 }
        if let ac = nonnegative(["acPowerExternalVal"]), ac > 0, amp > 0.1 { return ac * amp / 1000 }
        return nonnegative(["dcacRealPower", "chargePowerKw", "chargingPower"]) ?? -1
    }
    var charging: Bool? {
        let battery = number(["batteryChargeStatus"])
        let charge = number(["chargeStatus"])
        if gunIn == false { return false }
        if gunIn == true {
            if power > 0.05 || battery == 1 || charge == 1 { return true }
            if let battery, battery == 0 || battery == 2 { return false }
            return nil
        }
        if gunState == .unknown {
            if battery == 1 { return true }
            if battery == 0 || battery == 2 { return false }
            return nil
        }
        if let battery, battery == 0 || battery == 1 || battery == 2 { return battery == 1 }
        if power > 0.3 && charge != 3 { return true }
        if charge == 1 { return true }
        return nil
    }
    var chargingKnown: Bool { charging != nil }
    // chargDeltMins has conflicting elapsed/remaining descriptions in the supplied sources.
    // Preserve the reported value, but ContentState marks its meaning unknown to prohibit ETA/countdown.
    /// Fixed-capacity charging estimate; deliberately labelled as an estimate in the UI.
    var estimatedMinutesToFull: Int? {
        guard charging == true, power > 0.05, (0...100).contains(soc), soc < 100 else { return nil }
        let remainingKWh = 18.4 * Double(100 - soc) / 100
        let minutes = (remainingKWh / power * 60).rounded()
        guard minutes.isFinite, minutes >= 0 else { return nil }
        return min(Int(minutes), 24 * 60)
    }
    var minutes: Int { integer(["chargDeltMins"]) }
    var voltage: Double { nonnegative(["totalVoltage"]) ?? -1 }
    var current: Double { nonnegative(["totalCurrent"]) ?? -1 }
    // Fixed-capacity estimate already used by the native page; UI labels it as estimated.
    var energy: Double { (0...100).contains(soc) ? 18.4 * Double(soc) / 100 : -1 }
    var energyIsEstimate: Bool { energy >= 0 }
    var cabin: Double { number(["vehicleTemperature", "cabinTemp", "inCarTemperature", "insideTemp"]) ?? -1000 }
    var outsideValue: Double? { number(["environmentalTemp", "outsideTemp", "outCarTemperature"]).flatMap { $0 > -1000 && $0 < 215 ? $0 : nil } }
    var outside: Double { number(["environmentalTemp", "outsideTemp", "outCarTemperature"]) ?? -1000 }
    var temperature: String {
        guard let lo = number(["minTemperatureValue"]), let hi = number(["maxTemperatureValue"]),
              lo > -1000, hi > -1000, lo <= hi, lo < 215, hi < 215 else { return "—" }
        return String(format: "%.0f–%.0f °C", lo, hi)
    }
    func flag(_ keys: [String]) -> Bool? {
        for key in keys {
            if let v = data[key] as? NSNumber { return v.boolValue }
            if let v = data[key] as? String {
                if ["1", "true", "on", "open"].contains(v.lowercased()) { return true }
                if ["0", "false", "off", "close", "closed"].contains(v.lowercased()) { return false }
            }
        }
        return nil
    }
    var snapshot: CarDeckWidgetSnapshot {
        var s = CarDeckWidgetSnapshot.empty
        s.updatedAt = sourceAt?.timeIntervalSince1970 ?? 0
        s.requestedAt = requestedAt.timeIntervalSince1970
        s.rangeKm = range; s.batteryPercent = soc
        s.fuelLiters = nonnegative(["remainingFuel"]).map { $0 / 100 * 51 } ?? -1
        let lockFlag = flag(["driverDoorLock"])
        s.locked = lockFlag.map { !$0 } ?? false
        s.lockKnown = lockFlag != nil
        let speed = nonnegative(["speed"])
        s.parked = speed.map { $0 < 1 } ?? false
        s.parkedKnown = speed != nil
        s.insideTemp = cabin; s.outsideTemp = outside
        s.acOn = flag(["airStatus", "airSystemStatus"]) ?? false
        s.trunkOpen = flag(["trunk"]) ?? false
        s.sunroofOpen = flag(["sunroof"]) ?? false
        s.online = online; s.vehicleName = vehicleName
        s.chargePowerKW = power >= 0 ? power : nil
        s.voltageV = voltage >= 0 ? voltage : nil
        s.currentA = current >= 0 ? current : nil
        s.batteryTemperature = temperature == "—" ? nil : temperature
        s.chargeMinutesToFull = estimatedMinutesToFull
        s.charging = charging
        s.chargerType = gunType
        return s
    }
}

/// ActivityKit-independent decisions, exercised directly by the unit tests.
enum CarDeckActivityEndDecision: Equatable {
    case allowed
    case notConfirmed
    case noSourceTime
    case sampleExpired
    case futureSource
    case olderThanExisting
}

enum CarDeckActivityEndGuard {
    static let staleWindow: TimeInterval = 300

    static func sourceIsFresh(sourceTimeKnown: Bool?, updatedAt: Date, now: Date = Date()) -> Bool {
        guard sourceTimeKnown == true, updatedAt.timeIntervalSince1970.isFinite,
              updatedAt.timeIntervalSince1970 > 0 else { return false }
        let age = now.timeIntervalSince(updatedAt)
        return age >= 0 && age <= staleWindow
    }

    static func canReplace(sourceTimeKnown: Bool?, updatedAt: Date,
                           existingUpdatedAt: Date?, now: Date = Date()) -> Bool {
        guard sourceTimeKnown == true, updatedAt.timeIntervalSince1970.isFinite,
              updatedAt.timeIntervalSince1970 > 0, updatedAt <= now else { return false }
        if let existing = existingUpdatedAt, existing.timeIntervalSince1970 > 0, updatedAt < existing { return false }
        return true
    }

    static func decide(confirmedNotCharging: Bool, sourceTimeKnown: Bool?, updatedAt: Date,
                       existingUpdatedAt: Date?, now: Date = Date()) -> CarDeckActivityEndDecision {
        guard confirmedNotCharging else { return .notConfirmed }
        guard sourceTimeKnown == true, updatedAt.timeIntervalSince1970.isFinite,
              updatedAt.timeIntervalSince1970 > 0 else { return .noSourceTime }
        guard updatedAt <= now else { return .futureSource }
        guard now.timeIntervalSince(updatedAt) <= staleWindow else { return .sampleExpired }
        if let existing = existingUpdatedAt, existing.timeIntervalSince1970 > 0, updatedAt < existing {
            return .olderThanExisting
        }
        return .allowed
    }
}

/// ActivityKit-dependent plumbing compiles only on iOS; the telemetry struct, end decision
/// and end guard above stay Foundation-only so macOS unit tests can exercise them directly.
#if canImport(ActivityKit)

/// Each operation is chained, including account cleanup. Epoch adoption itself happens before
/// awaiting the queue, so an arriving account change immediately revokes old in-flight work.
@available(iOS 16.2, *)
actor CarDeckActivityUpdater {
    static let shared = CarDeckActivityUpdater()
    private var tail: Task<Void, Never>?
    private var currentEpoch = 0
    private var signature = ""
    private var pushedAt = Date.distantPast
    private var fullSOCActivityID: String? = nil

    /// A newer submit may arrive before its corresponding invalidate Task. Adopt it here too.
    /// Equal-epoch invalidation is idempotent: it must not erase the newly-created session.
    private func adopt(epoch: Int) -> Bool {
        guard epoch >= currentEpoch else { return false }
        if epoch > currentEpoch {
            currentEpoch = epoch
            signature = ""
            pushedAt = .distantPast
            let previous = tail
            let next = Task {
                await previous?.value
                guard epoch == self.currentEpoch else { return }
                await self.endAll(epoch: epoch)
            }
            tail = next
        }
        return true
    }

    func invalidateAccount(epoch: Int) async {
        guard adopt(epoch: epoch) else { return }
        // New-epoch adoption has already put cleanup ahead of any same-epoch submit.
        let cleanup = tail
        await cleanup?.value
    }

    func submit(_ state: CarDeckActivityAttributes.ContentState?, vehicle: String,
                allowCreate: Bool = false, enabled: Bool = true, epoch: Int = 0,
                lease: CarDeckLiveFetchLease? = nil,
                create: ((ActivityContent<CarDeckActivityAttributes.ContentState>) throws -> Void)? = nil) async {
        guard adopt(epoch: epoch) else { return }
        let previous = tail
        let next = Task {
            await previous?.value
            guard epoch == self.currentEpoch else { return }
            await self.apply(state, vehicle: vehicle, allowCreate: allowCreate,
                             enabled: enabled, epoch: epoch, lease: lease, create: create)
        }
        tail = next
        await next.value
    }

    /// Queue a preference command, not a telemetry snapshot. Read each activity only
    /// when the command executes, after earlier telemetry commands have completed.
    func applyPreferences(revision: Int64, identity: String, epoch: Int) async {
        guard adopt(epoch: epoch) else { return }
        let previous = tail
        let next = Task {
            await previous?.value
            guard epoch == self.currentEpoch,
                  CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.activeIdentity") == identity,
                  let authority = CarDeckLivePreferenceStore.read(CarDeckWidgetStore.defaults),
                  authority.revision == revision else { return }
            if !authority.enabled {
                await self.endAll(epoch: epoch, onlyWhileDisabled: true)
                return
            }
            for activity in Activity<CarDeckActivityAttributes>.activities {
                guard activity.content.state.accountIdentity == identity else { continue }
                await self.apply(activity.content.state, vehicle: activity.attributes.vehicleName,
                                 allowCreate: false, enabled: true, epoch: epoch,
                                 preferenceRevision: revision, create: nil)
            }
        }
        tail = next
        await next.value
    }

    private func leaseIsCurrent(_ lease: CarDeckLiveFetchLease?) -> Bool {
        guard let lease = lease else { return true }
        let current = CarDeckLiveFetchLease(generation: CCAPI.accountGeneration(), car: CCAPI.carId() ?? "",
            seed: CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.identitySeed"),
            identity: CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.activeIdentity"))
        return lease.isCurrent(current)
    }

    func endPreview(epoch: Int) async {
        guard adopt(epoch: epoch) else { return }
        let previous = tail
        let next = Task {
            await previous?.value
            guard epoch == self.currentEpoch else { return }
            for act in Activity<CarDeckActivityAttributes>.activities where act.content.state.isPreview {
                guard epoch == self.currentEpoch else { return }
                await act.end(nil, dismissalPolicy: .immediate)
            }
        }
        tail = next
        await next.value
    }

    func expirePreviews() async {
        let epoch = currentEpoch
        let previous = tail
        let next = Task {
            await previous?.value
            guard epoch == self.currentEpoch else { return }
            for act in Activity<CarDeckActivityAttributes>.activities where act.content.state.isPreview {
                guard epoch == self.currentEpoch else { return }
                if let end = act.content.state.previewEndsAt, end <= Date() {
                    await act.end(nil, dismissalPolicy: .immediate)
                    guard epoch == self.currentEpoch else { return }
                }
            }
        }
        tail = next
        await next.value
    }

    private func endAll(epoch: Int, onlyWhileDisabled: Bool = false) async {
        guard epoch == currentEpoch else { return }
        for act in Activity<CarDeckActivityAttributes>.activities {
            guard epoch == currentEpoch else { return }
            let enabled = CarDeckLivePreferenceStore.read(CarDeckWidgetStore.defaults)?.enabled
                ?? (CarDeckWidgetStore.defaults?.object(forKey: "cardeck.liveActivity.enabled") as? Bool)
            if onlyWhileDisabled && enabled == true { return }
            await act.end(nil, dismissalPolicy: .immediate)
            guard epoch == currentEpoch else { return }
        }
        signature = ""
        pushedAt = .distantPast
        fullSOCActivityID = nil
    }

    private func apply(_ submitted: CarDeckActivityAttributes.ContentState?, vehicle: String,
                       allowCreate: Bool, enabled: Bool, epoch: Int,
                       lease: CarDeckLiveFetchLease? = nil, preferenceRevision: Int64? = nil,
                       create: ((ActivityContent<CarDeckActivityAttributes.ContentState>) throws -> Void)?) async {
        guard epoch == currentEpoch, leaseIsCurrent(lease) else { return }
        let authority = CarDeckLivePreferenceStore.read(CarDeckWidgetStore.defaults)
        let sharedEnabled = authority?.enabled ?? (CarDeckWidgetStore.defaults?.object(forKey: "cardeck.liveActivity.enabled") as? Bool)
        if sharedEnabled == false {
            await endAll(epoch: epoch, onlyWhileDisabled: true)
            return
        }
        // A delayed stop captured before re-enable must not kill the newly-enabled session.
        if !enabled {
            guard sharedEnabled != true else { return }
            await endAll(epoch: epoch, onlyWhileDisabled: true)
            return
        }
        guard let submitted else {
            await endAll(epoch: epoch)
            return
        }
        // Telemetry owns samples, never the saved layout. Resolve authority before
        // payload validation so a delayed sample's obsolete layout is not sent.
        let resolved = CarDeckLiveLifecyclePolicy.telemetry(submitted,
            submittedLayout: submitted.layoutJSON, authority: authority)
        var incoming = resolved.sample
        incoming.layoutJSON = resolved.layoutJSON
        guard var state = incoming.boundedForActivity(vehicleName: vehicle) else { return }
        guard let identity = state.accountIdentity, !identity.isEmpty else {
            // An unintegrated extension must not erase an already identified session.
            // Only anonymous legacy activities can be safely migrated without an identity.
            for act in Activity<CarDeckActivityAttributes>.activities {
                guard epoch == currentEpoch else { return }
                if act.content.state.accountIdentity?.isEmpty != false {
                    await act.end(nil, dismissalPolicy: .immediate)
                    guard epoch == currentEpoch else { return }
                    signature = ""
                }
            }
            return
        }
        guard CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.activeIdentity") == identity else { return }
        // Restored activities without an identity are deliberately migrated by ending them.
        // The installation/session hash is opaque; it is never logged or inferred from a token.
        for act in Activity<CarDeckActivityAttributes>.activities {
            guard epoch == currentEpoch, leaseIsCurrent(lease),
                  CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.activeIdentity") == identity else { return }
            if act.content.state.accountIdentity != identity {
                await act.end(nil, dismissalPolicy: .immediate)
                guard epoch == currentEpoch else { return }
                signature = ""
            }
        }
        guard epoch == currentEpoch else { return }
        let all = Activity<CarDeckActivityAttributes>.activities.filter { $0.content.state.accountIdentity == identity }
        if state.isPreview && all.contains(where: { !$0.content.state.isPreview }) { return }
        let live = all.filter { $0.content.state.isPreview == state.isPreview }
            .max { $0.content.state.updatedAt < $1.content.state.updatedAt }
        let now = Date()
        let layoutOnly = preferenceRevision != nil
        if let revision = preferenceRevision {
            guard let live = live,
                  let resolved = CarDeckLiveLifecyclePolicy.preferences(latestSample: live.content.state,
                    commandRevision: revision, authority: authority) else { return }
            state = resolved.sample
            state.layoutJSON = resolved.layoutJSON
        }
        let layoutChanged = live.map { $0.content.state.layoutJSON != state.layoutJSON } ?? false
        let fresh = CarDeckActivityEndGuard.sourceIsFresh(sourceTimeKnown: state.sourceTimeKnown,
                                                         updatedAt: state.updatedAt, now: now)
        if !state.isPreview && !layoutOnly {
            // Unknown time, future time and time regression never replace the existing payload.
            guard CarDeckActivityEndGuard.canReplace(sourceTimeKnown: state.sourceTimeKnown,
                updatedAt: state.updatedAt, existingUpdatedAt: live?.content.state.updatedAt, now: now) else { return }
            if state.online == true && state.chargingKnown == true && !state.charging && state.soc != 100 {
                let decision = CarDeckActivityEndGuard.decide(confirmedNotCharging: true,
                    sourceTimeKnown: state.sourceTimeKnown, updatedAt: state.updatedAt,
                    existingUpdatedAt: live?.content.state.updatedAt, now: now)
                if decision == .allowed {
                    for act in all where !act.content.state.isPreview {
                        guard epoch == currentEpoch else { return }
                        await act.end(nil, dismissalPolicy: .immediate)
                        guard epoch == currentEpoch else { return }
                    }
                    signature = ""
                    return
                }
                // An expired "not charging" report must not overwrite or end a real session.
                return
            }
            if live == nil {
                // A charging session may outlive the 300s freshness window. Show its last
                // confirmed sample as stale rather than refusing to create any activity.
                guard allowCreate, state.sourceTimeKnown == true, state.online == true,
                      state.chargingKnown == true, state.charging else { return }
            }
        }
        var comparable = state
        comparable.requestedAt = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let encoded = try? encoder.encode(comparable) else { return }
        let key = String(decoding: encoded, as: UTF8.self)
        let reachedFull = live.map { (0..<100).contains($0.content.state.soc) && state.soc == 100 && fullSOCActivityID != $0.id } ?? false
        if !state.isPreview && live != nil && key == signature && !reachedFull { return }
        let freshnessChanged = live.map {
            $0.content.state.online != state.online || $0.content.state.chargingKnown != state.chargingKnown
        } ?? true
        if !state.isPreview && !layoutChanged && !freshnessChanged && !reachedFull && live != nil && now.timeIntervalSince(pushedAt) < 10 { return }
        let expiry = state.isPreview ? (state.previewEndsAt ?? state.updatedAt.addingTimeInterval(30))
            : (fresh && state.online == true ? state.updatedAt.addingTimeInterval(CarDeckActivityEndGuard.staleWindow) : Date.distantPast)
        for extra in all where extra.id != live?.id {
            guard epoch == currentEpoch else { return }
            if !state.isPreview || extra.content.state.isPreview {
                await extra.end(nil, dismissalPolicy: .immediate)
                guard epoch == currentEpoch else { return }
            }
        }
        // Check the bounded payload immediately at the final send boundary as well.
        guard epoch == currentEpoch, leaseIsCurrent(lease),
              CarDeckLivePreferenceStore.read(CarDeckWidgetStore.defaults) == authority,
              CarDeckWidgetStore.defaults?.string(forKey: "cardeck.liveActivity.activeIdentity") == identity,
              sharedEnabled != false,
              let bounded = state.boundedForActivity(vehicleName: vehicle) else { return }
        let content = ActivityContent(state: bounded, staleDate: expiry)
        if let live {
            await live.update(content)
            guard epoch == currentEpoch else { return }
        } else {
            guard ActivityAuthorizationInfo().areActivitiesEnabled, let create else { return }
            if !state.isPreview {
                guard state.sourceTimeKnown == true, state.updatedAt <= Date(), state.online == true else { return }
            }
            guard epoch == currentEpoch else { return }
            do { try create(content) }
            catch { NSLog("[CarDeck] Live Activity request failed"); return }
        }
        guard epoch == currentEpoch else { return }
        signature = key
        pushedAt = Date()
        if reachedFull, let live { fullSOCActivityID = live.id }
    }
}

@available(iOS 16.2, *)
extension CarDeckTelemetry {
    func activityState(items: Set<String>, compact: String) -> CarDeckActivityAttributes.ContentState {
        let estimatedFull = estimatedMinutesToFull
        var s = CarDeckActivityAttributes.ContentState(
            soc: soc, powerKw: power, rangeKm: range, minutesToFull: estimatedFull ?? minutes,
            energyKWh: energy, voltage: voltage, current: current, charging: charging ?? false,
            updatedAt: sourceAt ?? Date(timeIntervalSince1970: 0),
            showPower: items.contains("power"), showRange: items.contains("range"), showEta: items.contains("eta"),
            showVoltage: items.contains("voltage"), showCurrent: items.contains("current"), showEnergy: items.contains("energy"),
            showTemp: items.contains("temp"), showSoh: items.contains("soh"), showEvRange: items.contains("evRange"),
            showFuelRange: items.contains("fuelRange"), showCabin: items.contains("cabin"), showOdo: items.contains("odo"),
            compactMetric: compact, temperature: temperature, soh: (0...100).contains(integer(["soh"])) ? integer(["soh"]) : -1,
            evRangeKm: integer(["remainedPowerMile"]), fuelRangeKm: integer(["remainedOilMile"]),
            cabinTemp: cabin, odometerKm: integer(["totalOdometer", "totalMileage", "odometer", "totalMileageKm"]), isPreview: false)
        s.requestedAt = requestedAt; s.sourceTimeKnown = sourceAt != nil
        s.online = online; s.chargingKnown = chargingKnown
        s.outsideTemp = outsideValue
        s.gunType = gunType
        s.minutesMeaningKnown = estimatedFull != nil
        s.etaIsEstimate = estimatedFull != nil
        s.powerIsEstimate = powerIsEstimate
        s.energyIsEstimate = energyIsEstimate
        return s
    }
}

@objcMembers
final class CarDeckTelemetryBridge: NSObject {
    @objc(writeWithData:online:vehicleName:)
    static func write(data: NSDictionary, online: Bool, vehicleName: String) {
        CarDeckWidgetStore.save(CarDeckTelemetry(data: data, online: online, requestedAt: Date(), vehicleName: vehicleName).snapshot)
        CarDeckWidgetBridge.reload()
    }
}

#endif
