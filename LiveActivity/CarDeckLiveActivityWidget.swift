import ActivityKit
import SwiftUI
import WidgetKit

@available(iOS 16.1, *)
struct CarDeckLiveActivityWidget: Widget {
    @ViewBuilder private func leading(_ state: CarDeckActivityAttributes.ContentState,
                                      plan: CarDeckLiveDesign, stale: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            CDSpecExpandedLeading(state: state, plan: plan,
                presentation: CDPresentation(state: state, now: timeline.date, systemStale: stale))
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
    }

    @ViewBuilder private func trailing(_ state: CarDeckActivityAttributes.ContentState,
                                       plan: CarDeckLiveDesign, stale: Bool) -> some View {
        CDSpecExpandedTrailing(state: state, plan: plan,
            presentation: CDPresentation(state: state, now: .now, systemStale: stale))
            .padding(.horizontal, 12).padding(.vertical, 4)
    }

    @ViewBuilder private func bottom(_ state: CarDeckActivityAttributes.ContentState,
                                     plan: CarDeckLiveDesign, stale: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            CDSpecExpandedBottom(state: state, plan: plan,
                presentation: CDPresentation(state: state, now: timeline.date, systemStale: stale))
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CarDeckActivityAttributes.self) { context in
            CDLockScreenView(state: context.state, vehicle: context.attributes.vehicleName,
                plan: CarDeckLiveDesign(configuration: context.state.liveConfiguration),
                systemStale: cdSystemStale(context))
        } dynamicIsland: { context in
            let plan = CarDeckLiveDesign(configuration: context.state.liveConfiguration)
            let stale = cdSystemStale(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if #available(iOS 17.0, *) {
                        leading(context.state, plan: plan, stale: stale)
                            .contentMargins(.horizontal, 12).contentMargins(.vertical, 4)
                    } else { leading(context.state, plan: plan, stale: stale) }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if #available(iOS 17.0, *) {
                        trailing(context.state, plan: plan, stale: stale)
                            .contentMargins(.horizontal, 12).contentMargins(.vertical, 4)
                    } else { trailing(context.state, plan: plan, stale: stale) }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if #available(iOS 17.0, *) {
                        bottom(context.state, plan: plan, stale: stale)
                            .contentMargins(.horizontal, 12).contentMargins(.vertical, 4)
                    } else { bottom(context.state, plan: plan, stale: stale) }
                }
            } compactLeading: {
                CDSpecCompact(state: context.state, plan: plan, leading: true)
            } compactTrailing: {
                CDSpecCompact(state: context.state, plan: plan, leading: false)
            } minimal: {
                CDSpecMinimal(state: context.state, plan: plan)
            }
            .widgetURL(URL(string: "cardeck://live"))
            .keylineTint(cdColor(plan.accentColor))
        }
    }
}

@main
struct CarDeckWidgetBundle: WidgetBundle {
    var body: some Widget { CarDeckLiveActivityWidget() }
}
