import Foundation

/// macOS: swiftc Shared/CarDeckLiveLifecyclePolicy.swift tests/LiveActivityLifecycleChecks.swift -o /tmp/cardeck-live-lifecycle-checks
/// These call the production policy/store, not source-text assertions or an ActivityKit mock.
@main
struct LiveActivityLifecycleChecks {
    struct Sample: Equatable {
        let sourceSeconds: Int
        let soc: Int
    }

    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError("FAIL: \(message)") }
        print("PASS: \(message)")
    }

    static func main() throws {
        let a = CarDeckLiveFetchLease(generation: 1, car: "vehicle-A", seed: "session-A", identity: "identity-A")
        let b = CarDeckLiveFetchLease(generation: 2, car: "vehicle-B", seed: "session-B", identity: "identity-B")
        let sameCarNewAccount = CarDeckLiveFetchLease(generation: 2, car: "vehicle-A", seed: "session-C", identity: "identity-C")
        let result = (sample: Sample(sourceSeconds: 102, soc: 17), lease: a)
        check(result.lease.permitsActivity(current: a, activityIdentity: "identity-A"), "same-account result may update its own activity")
        check(!result.lease.permitsActivity(current: b, activityIdentity: "identity-B"), "switch after fetch returns: A result cannot become B telemetry")
        check(!result.lease.permitsActivity(current: sameCarNewAccount, activityIdentity: "identity-C"), "same car under a new account still rejects captured result")
        check(!result.lease.permitsActivity(current: a, activityIdentity: "identity-B"), "foreign restored activity cannot receive result")
        let revoked = CarDeckLiveFetchLease(generation: 1, car: "vehicle-A", seed: nil, identity: nil)
        check(!result.lease.isCurrent(revoked), "shared revocation rejects result even without local generation change")
        let generationChanged = CarDeckLiveFetchLease(generation: 3, car: a.car, seed: a.seed, identity: a.identity)
        check(!result.lease.isCurrent(generationChanged), "generation is part of immutable ownership")
        // Explicit consumption boundary then send boundary: revocation between them
        // must invalidate the exact lease previously admitted, not re-label the result.
        let admittedAtConsumption = result.lease.permitsActivity(current: a, activityIdentity: "identity-A")
        let admittedAtSend = result.lease.isCurrent(b)
        check(admittedAtConsumption && !admittedAtSend, "account switch between consumption and send revokes admitted fetch")

        let prefix = "CarDeckLifecycleChecks." + UUID().uuidString
        let localName = prefix + ".local", sharedName = prefix + ".shared"
        let local = UserDefaults(suiteName: localName)!, shared = UserDefaults(suiteName: sharedName)!
        defer {
            local.removePersistentDomain(forName: localName)
            shared.removePersistentDomain(forName: sharedName)
        }
        let l0 = #"{"v":1}"#
        let l1 = #"{"v":1,"regions":{"minimal":{"metrics":[]}}}"#
        let l2 = #"{"v":1,"regions":{"minimal":{"metrics":["range"]}}}"#
        guard let initial = CarDeckLivePreferenceStore.publish(layoutJSON: l0, enabled: true, local: local, shared: shared) else { fatalError("initial publish") }
        check(initial.revision == 1, "first publication starts at revision one")
        // Captured telemetry predates a settings save. Sending it later must use L1.
        let delayedSample = Sample(sourceSeconds: 100, soc: 62)
        guard let saved = CarDeckLivePreferenceStore.publish(layoutJSON: l1, enabled: true, local: local, shared: shared) else { fatalError("save L1") }
        let delayed = CarDeckLiveLifecyclePolicy.telemetry(delayedSample, submittedLayout: l0,
            authority: CarDeckLivePreferenceStore.read(shared))
        check(delayed.layoutJSON == l1 && delayed.sample == delayedSample && delayed.revision == 2,
              "late telemetry keeps its sample but cannot roll saved layout back to L0")

        // Config was queued while the current sample was T=100; telemetry advances
        // to T=101 before command execution. Apply to T=101, not the saved snapshot.
        let latest = Sample(sourceSeconds: 101, soc: 63)
        let applied = CarDeckLiveLifecyclePolicy.preferences(latestSample: latest,
            commandRevision: saved.revision, authority: CarDeckLivePreferenceStore.read(shared))
        check(applied?.sample == latest && applied?.layoutJSON == l1,
              "queued config uses latest telemetry without source-time regression")
        let stale = Sample(sourceSeconds: 1, soc: 0)
        let staleConfigured = CarDeckLiveLifecyclePolicy.preferences(latestSample: stale,
            commandRevision: saved.revision, authority: saved)
        check(staleConfigured?.sample.sourceSeconds == 1 && staleConfigured?.sample.soc == 0,
              "config updates stale activity without inventing freshness or losing zero")

        guard let newest = CarDeckLivePreferenceStore.publish(layoutJSON: l2, enabled: true, local: local, shared: shared) else { fatalError("save L2") }
        check(CarDeckLiveLifecyclePolicy.preferences(latestSample: latest, commandRevision: saved.revision,
            authority: CarDeckLivePreferenceStore.read(shared)) == nil, "out-of-order old config command is rejected")
        let duplicate = CarDeckLiveLifecyclePolicy.preferences(latestSample: latest,
            commandRevision: newest.revision, authority: newest)
        check(duplicate?.sample == latest && duplicate?.layoutJSON == l2, "latest config command is repeatable without changing telemetry")
        let restarted = UserDefaults(suiteName: sharedName)!
        check(CarDeckLivePreferenceStore.read(restarted) == newest, "restart reads the same atomic revision-layout record")
        let resumed = CarDeckLiveLifecyclePolicy.telemetry(latest, submittedLayout: l0,
            authority: CarDeckLivePreferenceStore.read(restarted))
        check(resumed.layoutJSON == l2, "restored process cannot resurrect its stale layout")
        check(CarDeckLivePreferenceStore.publish(layoutJSON: l0, enabled: true, local: local, shared: nil) == nil,
              "missing App Group reports failure rather than acknowledged publication")
        guard let disabled = CarDeckLivePreferenceStore.publish(layoutJSON: l2, enabled: false, local: local, shared: shared) else { fatalError("disable") }
        check(disabled.revision == 4 && CarDeckLivePreferenceStore.read(shared)?.enabled == false,
              "disable is published with layout in the same revision")
        print("All LiveActivityLifecycleChecks passed")
    }
}
