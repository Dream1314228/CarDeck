import Foundation

@main
struct LiveDesignChecks {
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError("FAIL: \(message)") }
        print("PASS: \(message)")
    }
    static func main() {
        let plan = CarDeckLiveDesign()
        check(plan.slots(for: .compactLeading).map(\.metricID) == ["soc"], "compact leading default")
        check(plan.slots(for: .compactTrailing).map(\.metricID) == ["power"], "compact trailing default")
        check(plan.slots(for: .expandedBottom).map(\.metricID) == ["voltage", "current", "energy"], "expanded bottom order")
        check(plan.lockGauge?.metricID == "soc", "SOC is the lock gauge")
        check(plan.styleSlot(for: .compactLeading).metricID == "", "fixed semantic slot carries resolved style only")
        check(plan.styleSlot(for: .compactTrailing).fontSize == 12, "fixed slot keeps user font size")
        check(plan.styleSlot(for: .expandedBottom).valueColor == "#FFFFFF", "fixed slot keeps user value color")
        check(plan.lockKPIs.map(\.metricID) == ["power", "range", "eta", "energy", "cabin"], "lock KPIs exclude SOC")
        check(plan.lockKPIRows.count == 2 && plan.lockKPIRows[0].count == 3, "five KPIs use two rows and three columns")

        let json = ##"{"v":1,"accentColor":"#ABCDEF","regions":{"minimal":{"metrics":[]},"expandedBottom":{"metrics":["outside","power","voltage","current"],"fontSize":20,"weight":"heavy","design":"serif","valueColor":"#123456","labelColor":"#234567","iconColor":"#345678","showLabel":false,"showUnit":false,"showIcon":false},"lockScreen":{"metrics":["power","soc"],"backgroundColor":"#EEEEEE","backgroundOpacity":0.4}}}"##
        let custom = CarDeckLiveDesign(configuration: CarDeckLiveConfiguration.decode(json)!)
        check(custom.slots(for: .minimal).isEmpty, "explicit empty region stays empty")
        let slots = custom.slots(for: .expandedBottom)
        check(slots.map(\.metricID) == ["outside", "power", "voltage", "current"], "custom metric order is preserved")
        check(slots[0].fontSize == 20 && slots[0].weight == "heavy" && slots[0].design == "serif", "typography resolved into slots")
        check(slots[0].valueColor == "#123456" && slots[0].labelColor == "#234567" && slots[0].iconColor == "#345678", "colors resolved into slots")
        check(!slots[0].showLabel && !slots[0].showUnit && !slots[0].showIcon, "visibility flags resolved into slots")
        check(custom.lockGauge?.metricID == "soc" && custom.lockKPIs.map(\.metricID) == ["power"], "SOC is excluded from KPI even when not first")
        check(custom.lockBackgroundColor == "#EEEEEE" && custom.lockBackgroundOpacity == 0.4, "lock surface resolved")
        check(custom.accentColor == "#ABCDEF", "accent resolved")
        print("All LiveDesignChecks passed")
    }
}
