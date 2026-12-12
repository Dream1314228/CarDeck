import Foundation

/// macOS: swiftc Shared/CarDeckTelemetry.swift Shared/CarDeckWidgetShared.swift Shared/CarDeckLiveLifecyclePolicy.swift tests/CarDeckTelemetryChecks.swift -o /tmp/cardeck-telemetry-checks
/// These call the production telemetry struct directly (its ActivityKit plumbing is
/// compiled out on macOS by `#if canImport(ActivityKit)`), not source-text assertions.
@main
struct CarDeckTelemetryChecks {
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError("FAIL: \(message)") }
        print("PASS: \(message)")
    }

    /// A sample whose source time is `sourceAge` seconds before `requestedAt`.
    /// lastUpdatedTime must also not lie in the future, hence the fixed past offset.
    static func sample(_ data: [String: Any], sourceAge: TimeInterval? = nil, now: Date = Date()) -> CarDeckTelemetry {
        var payload: [String: Any] = data
        if let sourceAge {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            payload["lastUpdatedTime"] = formatter.string(from: now.addingTimeInterval(-sourceAge))
        }
        return CarDeckTelemetry(data: payload as NSDictionary, online: true,
                                requestedAt: now, vehicleName: "test")
    }

    static func main() {
        // --- power: direct values first, same-side V×I fallback explicitly marked estimate ---
        check(sample(["dcacRealPower": 7.2]).power == 7.2, "dcacRealPower remains the primary power field")
        check(sample(["chargePowerKw": 5.4]).power == 5.4, "chargePowerKw direct alias is honored")
        check(sample(["chargingPower": 3.3]).power == 3.3, "chargingPower direct alias is honored")
        check(sample(["chargePowerKw": 5.4, "chargingPower": 9.9]).power == 5.4, "first reported alias wins deterministically")
        check(sample(["dcacRealPower": 7.2, "chargePowerKw": 5.4]).power == 7.2, "dcacRealPower takes precedence over aliases")
        let estimated = sample(["totalVoltage": 400, "totalCurrent": 100])
        check(estimated.power == 40, "pack voltage and current provide the native fallback power")
        check(estimated.powerIsEstimate, "fallback power is explicitly marked estimated")
        check(sample(["dcacRealPower": 7.2]).powerIsEstimate == false, "reported power is not marked estimated")
        check(sample(["dcacRealPower": 0]).powerIsEstimate == false, "reported zero power is not called an estimate")
        check(sample(["dcacRealPower": 0, "totalCurrent": 0]).powerIsEstimate == false, "no fallback means no estimate flag")
        check(sample([:]).power == -1, "missing power report stays unknown")
        check(sample(["dcacRealPower": -2]).power == -1, "negative power is treated as unknown")
        check(sample(["chargePowerKw": "4.1"]).power == 4.1, "string-encoded power alias parses")
        check(sample(["acChargeGunConnectionState": 0, "dcDhargeGunConnectionState": 0,
                      "dcacRealPower": 7.2]).power == 0, "unplugged stale power is forced to true zero")
        check(sample(["socDsp": 50]).energy == 9.2, "remaining energy uses the declared fixed-capacity estimate")
        check(sample(["socDsp": 50]).energyIsEstimate, "remaining energy is marked estimated")
        let etaSample = sample(["socDsp": 50, "totalVoltage": 400, "totalCurrent": 25,
                                "acChargeGunConnectionState": 1], sourceAge: 60)
        check(etaSample.estimatedMinutesToFull == 55, "estimated full-charge time uses remaining kWh and reported power")
        check(sample(["socDsp": 100, "totalVoltage": 400, "totalCurrent": 25,
                      "acChargeGunConnectionState": 1], sourceAge: 60).estimatedMinutesToFull == nil,
              "full battery has no misleading remaining-time estimate")
        check(sample(["socDsp": 50, "acChargeGunConnectionState": 0,
                      "dcacRealPower": 7], sourceAge: 60).estimatedMinutesToFull == nil,
              "unplugged sample cannot produce a full-charge estimate")

        // --- charging: project mapping is shared with the native status page ---
        check(sample(["chargeStatus": 1]).charging == true, "chargeStatus=1 is charging")
        check(sample(["dcacRealPower": 0.9]).charging == true, "power above 0.3 kW is charging evidence")
        check(sample([:]).charging == nil, "no evidence keeps charging unknown")
        check(sample([:]).chargingKnown == false, "unknown charging propagates as chargingKnown=false")
        check(sample(["acChargeGunConnectionState": 1]).gunState == .plugged, "AC code 1 is connected")
        check(sample(["dcDhargeGunConnectionState": 2]).gunState == .plugged, "DC code 2 is connected")
        check(sample(["acChargeGunConnectionState": 0, "dcDhargeGunConnectionState": 0]).gunState == .unplugged, "both zero means unplugged")
        check(sample(["acChargeGunConnectionState": 8]).gunState == .unknown, "unknown gun code remains unknown")
        check(sample(["acChargeGunConnectionState": 8, "dcacRealPower": 7.2]).charging == nil, "unknown gun code cannot confirm charging from power")
        check(sample(["acChargeGunConnectionState": 8, "batteryChargeStatus": 0], sourceAge: 100).charging == false, "unknown gun code still honors explicit not-charging state")
        check(sample(["acChargeGunConnectionState": 1]).gunType == "交流 AC", "connected AC gun has a short readable type")
        check(sample(["acChargeGunConnectionState": 0, "dcDhargeGunConnectionState": 0]).charging == false, "unplugged is authoritative over stale power")

        // --- direct end state is evaluated with freshness by EndGuard at send time ---
        check(sample(["batteryChargeStatus": 0], sourceAge: 100).charging == false, "batteryChargeStatus=0 reports not charging")
        check(sample(["batteryChargeStatus": 2], sourceAge: 100).charging == false, "batteryChargeStatus=2 reports not charging")
        check(sample(["batteryChargeStatus": 0], sourceAge: 400).charging == false, "stale state is retained for EndGuard to reject")
        check(sample(["batteryChargeStatus": 0]).charging == false, "undated state still requires source time at send boundary")
        check(sample(["batteryChargeStatus": 7], sourceAge: 100).charging == nil, "unknown batteryChargeStatus codes never end charging")
        check(sample(["batteryChargeStatus": 0], sourceAge: 100).chargingKnown == true, "confirmed end propagates as chargingKnown=true")

        // A malformed primary timestamp falls through to a valid vehicle GPS timestamp.
        let fallbackNow = Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let gps = formatter.string(from: fallbackNow.addingTimeInterval(-60))
        let fallback = CarDeckTelemetry(data: ["lastUpdatedTime": "invalid", "gpsTime": gps] as NSDictionary,
                                        online: true, requestedAt: fallbackNow, vehicleName: "test")
        check(fallback.sourceAt != nil, "invalid primary timestamp does not hide valid GPS source time")

        // --- EndGuard unchanged: freshness and staleness judged at the send boundary ---
        let now = Date()
        func date(_ offset: TimeInterval) -> Date { now.addingTimeInterval(offset) }
        check(CarDeckActivityEndGuard.decide(confirmedNotCharging: true, sourceTimeKnown: true,
            updatedAt: date(-100), existingUpdatedAt: nil, now: now) == .allowed,
            "fresh confirmed end is allowed")
        check(CarDeckActivityEndGuard.decide(confirmedNotCharging: true, sourceTimeKnown: true,
            updatedAt: date(-400), existingUpdatedAt: nil, now: now) == .sampleExpired,
            "stale confirmed end is rejected as expired")
        check(CarDeckActivityEndGuard.decide(confirmedNotCharging: true, sourceTimeKnown: false,
            updatedAt: date(-100), existingUpdatedAt: nil, now: now) == .noSourceTime,
            "unknown source time is rejected")
        check(CarDeckActivityEndGuard.decide(confirmedNotCharging: true, sourceTimeKnown: true,
            updatedAt: date(60), existingUpdatedAt: nil, now: now) == .futureSource,
            "future source time is rejected")
        check(CarDeckActivityEndGuard.decide(confirmedNotCharging: true, sourceTimeKnown: true,
            updatedAt: date(-200), existingUpdatedAt: date(-100), now: now) == .olderThanExisting,
            "time regression against the live activity is rejected")
        check(CarDeckActivityEndGuard.decide(confirmedNotCharging: false, sourceTimeKnown: true,
            updatedAt: date(-100), existingUpdatedAt: nil, now: now) == .notConfirmed,
            "unconfirmed end still requires telemetry evidence")
        print("All CarDeckTelemetryChecks passed")
    }
}
