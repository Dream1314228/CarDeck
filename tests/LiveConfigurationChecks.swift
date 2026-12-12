import Foundation

@main
struct LiveConfigurationChecks {
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError("FAIL: \(message)") }
        print("PASS: \(message)")
    }

    static func main() throws {
        guard let defaults = CarDeckLiveConfiguration.decode(#"{"v":1}"#) else { fatalError("default decode") }
        check(defaults.region(.compactLeading).metrics == ["soc"], "default SOC region")
        check(defaults.region(.lockScreen).fontSize == 18, "default Lock Screen 18pt")
        check(defaults.compactJSON() == #"{"v":1}"#, "sparse default is exactly seven bytes")
        check(CarDeckLiveConfiguration.decode(nil) == nil, "nil preserves legacy migration")
        check(CarDeckLiveConfiguration.decode(#"{"v":2}"#) == nil, "future version rejected")
        check(CarDeckLiveConfiguration.decode("not json") == nil, "malformed JSON rejected")
        check(CarDeckLiveConfiguration.decode(String(repeating: " ", count: 2049)) == nil, "oversize input rejected")

        let zero = CarDeckLiveConfiguration.decode(#"{"v":1,"regions":{"lockScreen":{"backgroundOpacity":0}}}"#)!
        check(zero.region(.lockScreen).backgroundOpacity == 0, "zero opacity is not missing")
        let hidden = CarDeckLiveConfiguration.decode(#"{"v":1,"regions":{"minimal":{"metrics":[]}}}"#)!
        check(hidden.region(.minimal).metrics == [], "explicit empty hides region")
        check(hidden.region(.compactLeading).metrics == ["soc"], "omitted region is not hidden")

        let invalid = CarDeckLiveConfiguration.decode(##"{"v":1,"accentColor":"red","regions":{"compactLeading":{"metrics":["bogus","soc","soc","eta"],"fontSize":99,"weight":"invalid","design":"comic","valueColor":"#abc"},"lockScreen":{"fontSize":0,"backgroundOpacity":-4,"backgroundColor":"url(x)"}}}"##)!
        check(invalid.accentColor == "#C8F56A", "invalid accent falls back")
        check(invalid.region(.compactLeading).metrics == ["soc"], "unknown removed, duplicate removed, compact count limited")
        check(invalid.region(.compactLeading).fontSize == 16, "compact font upper bound")
        check(invalid.region(.compactLeading).valueColor == "#FFFFFF", "invalid value color falls back")
        check(invalid.region(.compactLeading).weight == "semibold", "invalid weight falls back")
        check(invalid.region(.compactLeading).design == "rounded", "invalid design falls back")
        check(invalid.region(.lockScreen).fontSize == 14, "lock font lower bound")
        check(invalid.region(.lockScreen).backgroundOpacity == 0, "opacity lower bound")
        check(invalid.region(.lockScreen).backgroundColor == "#101014", "invalid background falls back")

        let bounded = CarDeckLiveConfiguration.decode(##"{"v":1,"accentColor":"#aabbcc","regions":{"expandedBottom":{"metrics":["outside","outside","no","gun","soc","eta","odo"],"fontSize":100},"lockScreen":{"metrics":["soc","power","voltage","current","energy","temp","cabin"],"fontSize":99,"backgroundOpacity":99}}}"##)!
        check(bounded.accentColor == "#AABBCC", "color canonical uppercase")
        check(bounded.region(.expandedBottom).metrics == ["outside", "gun", "soc", "eta"], "bottom count and order")
        check(bounded.region(.expandedBottom).fontSize == 22, "bottom font upper bound")
        check(bounded.region(.lockScreen).metrics == ["soc", "power", "voltage", "current", "energy", "temp"], "six Lock Screen fields")
        check(bounded.region(.lockScreen).fontSize == 24, "lock font upper bound")
        check(bounded.region(.lockScreen).backgroundOpacity == 1, "opacity upper bound")
        let encoded = bounded.compactJSON()!
        check(encoded.utf8.count <= 2048, "encoded layout respects 2KB cap")
        check(CarDeckLiveConfiguration.decode(encoded) == bounded.normalized(), "normalized roundtrip")
        check(bounded.compactJSON(maxBytes: 7) == nil, "caller byte budget fails without truncation")

        var worst = CarDeckLiveConfiguration()
        worst.accentColor = "#123456"
        for key in CarDeckLiveRegion.allCases {
            var s = CarDeckLiveRegionStyle()
            s.metrics = ["gun", "outside", "fuelRange", "evRange", "voltage", "current"]
            s.fontSize = key.isCompact ? 15.123456789012345 : 21.123456789012345
            s.weight = "regular"; s.design = "monospaced"
            s.valueColor = "#123456"; s.labelColor = "#234567"; s.iconColor = "#345678"
            s.showLabel = key.isCompact; s.showUnit = false; s.showIcon = false
            s.backgroundColor = "#456789"; s.backgroundOpacity = 0.45
            worst.regions[key.rawValue] = s
        }
        check(worst.compactJSON(maxBytes: 1024) == nil, "worst all-region styles fail a constrained 1KB budget without truncation")
        if let json = worst.compactJSON() {
            check(json.utf8.count <= 2048, "dense settings fit standard 2KB budget or are rejected")
            check(CarDeckLiveConfiguration.decode(json) == worst.normalized(), "dense settings are never silently dropped")
        }
        var nonfinite = CarDeckLiveConfiguration()
        var s = CarDeckLiveRegionStyle(); s.fontSize = .infinity; s.backgroundOpacity = .nan
        nonfinite.regions["lockScreen"] = s
        check(nonfinite.region(.lockScreen).fontSize == 18, "nonfinite font uses default")
        check(nonfinite.region(.lockScreen).backgroundOpacity == 0.92, "nonfinite opacity uses default")
        check(nonfinite.compactJSON() == #"{"v":1}"#, "nonfinite values do not reach encoder")
        check(CarDeckLiveConfiguration.maximumActivityBytes == 4096, "Activity budget is 4096 bytes")
        print("All LiveConfigurationChecks passed")
    }
}
