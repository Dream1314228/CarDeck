# CarDeck Live Activity client rewrite

## Scope
Native Dynamic Island and Lock Screen use independent region configuration. Main app pages, authentication and ordinary desktop Widget UI are retained. Settings are in 我的 → 灵动岛与提醒. The system Dynamic Island background remains black; only Lock Screen background tint/opacity are configurable.

Regions: compactLeading, compactTrailing, minimal, expandedLeading, expandedTrailing, expandedCenter, expandedBottom, lockScreen. Metrics: SOC, reported power, pack voltage, current, remaining energy, battery/cabin/outside temperature, charging time, range, EV/fuel range, SOH, odometer, gun information. Unsupported or unverified values display — or explicitly pending verification. Labels, icons, units, order, size, weight, font design and foreground colors are configurable with bounded sizes/counts.

## Refresh is not a service guarantee
- Foreground retains existing 15s charging/30s normal fetch opportunities.
- Background task earliest eligibility is requested after 300s, not a guaranteed execution time. BGProcessing still requires phone external power and network.
- Every accepted new snapshot is offered to ActivityKit; same-data/noisy updates may be coalesced. Vehicle source time, not response time, determines freshness.
- At 300s source age the activity is stale. A system countdown or TimelineView is rendering, not a network fetch.
- No server is deployed, no vehicle credentials are uploaded, no 300s background freshness guarantee is made.
- ActivityKit maximum active lifetime is 8h; do not promise permanent island residency.

## Optional future APNs integration seam
Disabled by default. `CarDeckLiveActivityRemoteUpdatesEnabled` in the main app Info.plist may be set true only after a real App ID Push Notifications capability, matching signing profile/entitlement and authorized server are ready. This alone does not deploy a server.

The real activity requests `.token` when this explicit switch is true. The bridge observes token rotation and keeps the latest update token locally under `cardeck.liveActivity.updateToken.<activityID>`; completion removes it. An in-process `CarDeckLiveActivityTokenDidChange` notification carries activityID only. The client does not log tokens or transmit them. A real transport must securely read the token, bind it to the authorized vehicle/task/opaque account identity, replace old tokens, unsubscribe on logout/end, and never send preview activities to the server. This client does not yet obtain push-to-start tokens.

Server requirements: an authorized vehicle data source and safe credential storage; target 300s acquisition during active charging; correct source timestamps; compare/deduplicate samples; ActivityKit APNs headers and `start/update/end` payloads; token rotation and invalidation; retries/expiry; account/vehicle authorization; telemetry-only permissions. APNs delivery and upstream data freshness remain best effort.

## Configuration contract
See Shared/CarDeckLiveConfiguration.swift. Version 1 sparse JSON, canonical color #RRGGBB; malformed JSON/unsupported version/oversized configuration rejected on save. Layout budget 2048 bytes, complete activity/attributes budget 4096 bytes with reserve. The settings panel waits for native acknowledgement and does not claim a native save in a browser-only preview.

## Verification boundaries
macOS CI builds all targets and runs the pure Foundation configuration checks. Browser testing covers only the settings editor. Neither replaces physical-device validation of Dynamic Island, Lock Screen, Always-On, VoiceOver, APNs delivery or vehicle interface semantics. Do not describe these as tested unless recorded separately.
