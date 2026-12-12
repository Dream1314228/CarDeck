import Foundation

/// Immutable ownership captured before a fetch. Never reconstruct ownership from the
/// account that happens to be active when a suspended fetch result is consumed.
struct CarDeckLiveFetchLease: Equatable {
    let generation: UInt
    let car: String
    let seed: String?
    let identity: String?

    func isCurrent(_ current: Self) -> Bool { self == current }

    func permitsActivity(current: Self, activityIdentity: String?) -> Bool {
        guard isCurrent(current), !car.isEmpty, let seed = seed, !seed.isEmpty,
              let identity = identity, !identity.isEmpty else { return false }
        return activityIdentity == identity
    }
}

/// One dictionary is the publication unit: readers cannot combine a new revision
/// with an old layout. Only the main app publishes; extensions are read-only.
struct CarDeckLivePreferences: Equatable {
    let revision: Int64
    let layoutJSON: String
    let enabled: Bool
}

enum CarDeckLivePreferenceStore {
    static let key = "cardeck.liveActivity.preferences.v1"
    private static let lock = NSLock()

    static func read(_ defaults: UserDefaults?) -> CarDeckLivePreferences? {
        guard let record = defaults?.dictionary(forKey: key),
              let revision = record["revision"] as? NSNumber, revision.int64Value > 0,
              let layout = record["layoutJSON"] as? String,
              let enabled = record["enabled"] as? Bool else { return nil }
        return CarDeckLivePreferences(revision: revision.int64Value, layoutJSON: layout, enabled: enabled)
    }

    /// Requires an App Group publication target. A failed read-back is not success.
    static func publish(layoutJSON: String, enabled: Bool, local: UserDefaults,
                        shared: UserDefaults?) -> CarDeckLivePreferences? {
        lock.lock(); defer { lock.unlock() }
        guard let shared = shared else { return nil }
        let previous = max(read(local)?.revision ?? 0, read(shared)?.revision ?? 0)
        guard previous < Int64.max else { return nil }
        let value = CarDeckLivePreferences(revision: previous + 1, layoutJSON: layoutJSON, enabled: enabled)
        let record: [String: Any] = ["revision": value.revision, "layoutJSON": layoutJSON, "enabled": enabled]
        shared.set(record, forKey: key)
        local.set(record, forKey: key)
        guard read(shared) == value, read(local) == value else { return nil }
        return value
    }
}

/// Platform-independent arbitration used by the actual ActivityKit send path.
/// The sample and preferences have separate owners: telemetry cannot roll back a
/// layout, and a preference command always uses the latest sample at execution.
struct CarDeckLivePresentation<Sample> {
    let sample: Sample
    let layoutJSON: String?
    let revision: Int64?
}

enum CarDeckLiveLifecyclePolicy {
    static func telemetry<Sample>(_ sample: Sample, submittedLayout: String?,
                                  authority: CarDeckLivePreferences?) -> CarDeckLivePresentation<Sample> {
        CarDeckLivePresentation(sample: sample, layoutJSON: authority?.layoutJSON ?? submittedLayout,
                                revision: authority?.revision)
    }

    static func preferences<Sample>(latestSample: Sample, commandRevision: Int64,
                                    authority: CarDeckLivePreferences?) -> CarDeckLivePresentation<Sample>? {
        guard let authority = authority, authority.revision == commandRevision else { return nil }
        return CarDeckLivePresentation(sample: latestSample, layoutJSON: authority.layoutJSON,
                                       revision: authority.revision)
    }
}
