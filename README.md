# Location Recap

Native iPhone beta for reviewing time at saved places and in cities/regions. Built with SwiftUI, Core Location and MapKit. No app account or developer-operated backend. Requires iOS 17 or newer; currently built with Xcode 26.6 / iOS 26.5 SDK.

**TestFlight preparation and next steps: [release/START_HERE.md](release/START_HERE.md).** Signed upload, Apple enrollment and beta approval remain external steps. Unsigned preflight archives are not distributable builds.

## Development

Open LocationRecap.xcodeproj and select the normal LocationRecap scheme. Debug retains the existing development team and com.example.LocationRecap bundle ID, preserving the current development app/container. Select the connected phone and Run. A fresh phone needs trust/Developer Mode for direct development installs; TestFlight testers do not need those development steps.

Release uses com.senthilshelke.LocationRecap, version 0.1.0, and a paid team chosen after enrollment. LocationRecap-Preflight / Preflight uses the same release identity without signing. The TestFlight app is separate from the development install and starts with fresh history; no personal device data is bundled or imported automatically.

## Using the app

The three tabs are Recap, Visits and Capture. Enable capture in Capture, grant While Using, then request Always with the same control (or use iPhone Settings if iOS delays the upgrade). Precise Location improves matching. Capture can be disabled at any time. Capture > About includes the offline privacy policy and app version.

Apple detects visits independently of saved-place circles; arrivals/departures can be delayed and short stops may be missed. Unassigned visits offer suggested Apple Maps places or custom names with Save and assign. Choosing an existing suggestion reuses the saved place by Apple identity/normalized name; a duplicate custom name offers Use existing location. Assigned visits load their existing Matching radius and use Save changes. Radius changes update the saved place, preserve the edited visit’s assignment and do not edit arrival/departure timestamps. Capture’s saved-place radius controls save immediately. In Visit details, Assignment → Miscellaneous marks an individual stop as reviewed without creating a saved place or circle. Miscellaneous visits clear the naming badge, retain their timestamps/geography and combine in Visits Breakdown; other visits at the same coordinates still match normally. Change the assignment to Automatic or a saved place to undo it. Saved places can have multiple tags, managed from Capture or an assigned visit’s saved-place section. Tags apply retrospectively and to future matched visits; there are no visit-specific tags. Add Tags Breakdown through Edit layout to see period totals and contributing places. Tag percentages use the same tracked/accounted-for denominator as visits, can overlap beyond 100%, and never tag travel or miscellaneous visits.

Recap supports Day/Week/Month/Year with specific historical periods. ISO weeks start Monday; calculations use the device’s current time zone and clip current periods to now. Visit totals include the current ongoing stay estimate and reconcile when departure arrives. A reliable independent reading clearly outside a visit’s uncertainty area removes its current-stop status and freezes its estimate at the last supporting reading (or arrival if none). The intervening gap remains unknown; the raw visit is not closed or renamed. A return reading cannot revive the old stay, and a later Apple departure takes precedence. Include travel time (off initially) adds inferred gaps between observed stops to the visit denominator. Genuine data gaps stay separate. Travel is not a measured route or mode of transport.

Recap opens with a compact saved-places map beneath the period/travel controls. Tap it to expand a full-screen map with Done to return. The minimap supports native pan/zoom; a single tap expands it. Both map sizes share Recap’s selected period and data source; map calculations always include travel independently of Recap’s Include travel time switch. A shared Show place percentages switch is off initially, using compact dots/cluster counts instead of percentage bubbles. Nearby places cluster and group members can be selected. The crosshair restores the overview with native animated pan/zoom, respecting Reduce Motion. Text percentages outside the map show two decimal places. Map labels retain whole numbers. Edit layout moves/hides Recap cards. Geography Breakdown switches between Cities, Regions, Countries and Continents in one section; older country/continent layout entries consolidate into Geography. The standalone Map tab is replaced by the expandable Recap map. New and upgraded layouts put the map first; Edit layout can move or hide it.

Recap’s Data picker includes Sample day and Travel replay. These are explicitly synthetic and never write to personal history. They allow exploration without location permission and give Apple reviewers immediate examples. The DEBUG-only map-cluster rendering fixture is disabled in the shared schemes and excluded from release binaries.

## Geography capture and estimates

Geography uses its own timestamped location readings and monitored-area evidence, independently of visit assignments. The shared location manager now requests best accuracy with 5 m movement updates during movement (10 m in Low Power Mode), backing off after two minutes of stationary evidence to nearest-10-m accuracy / 25 m movement, with automatic pauses and significant-change/area-exit resumption. A distinct poor-signal fallback reduces sampling after 120 seconds without a usable route fix while execution is available; it does not establish stationary geography. These are requests; actual accuracy/delivery is controlled by iOS. Normal sample retention is limited to about one per minute; establishing a new area may retain an extra anchor.

A fresh fix within 250 m accuracy can register one 200–500 m area while the device is not known to be moving quickly. Core Location’s inside-state confirmation starts an estimated interval. Quiet stationary periods continue to count without waiting for a pause callback. New outside readings, region exit, unknown state, monitoring failure or disable end the interval. Fresh readings resolving in a new city replace an old anchor. There is no movement-polling timer. Area boundaries can straddle city boundaries, and delayed exits can temporarily overestimate presence.

Usable sample pairs at most 15 minutes apart in the same session estimate label transitions at the midpoint. Widely separated same-city endpoints never bridge a route. Resolved sample evidence has priority over area estimates. Restart gaps are conservative: abandoned intervals stop at their last confirmation rather than assuming continued presence. A one-time, backed-up repair restores known earlier visit time as labeled estimates through a fixed migration cutoff; future geography stays independent. Cities/regions/countries/continents share this timeline. Visit and geography totals are separate views, not additive categories.

## Local data and privacy

Visit/geography history is stored in Application Support/LocationRecap/history.json. Dense route readings append in daily Routes/route-<UTC-day>.jsonl files with iOS data protection until first unlock after reboot. Route batches save every 15 seconds and on background/disable/other saves; an abrupt termination can lose the pending batch. Route files avoid rewriting all historic route points for each save. Original raw visit callbacks, reconciliation archives and migration backups are retained. Reconciliation merges updates with identical known arrival timestamps even if Apple revises the coordinate. Invalid/unknown arrivals do not receive invented start times. Conflicting overlapping labels are marked unknown rather than double-counted.

Apple receives coordinates for geography/place lookups and map requests. Resolution is paced/cached, can remain pending offline and can be retried from Capture. The app adds no advertising, cross-app tracking or analytics SDK. TestFlight separately shares beta usage/crash information and submitted feedback under Apple’s terms. Read the bundled [policy source](LocationRecap/Resources/PrivacyPolicy.json) and [privacy/compliance worksheet](release/PRIVACY_AND_COMPLIANCE.md). Delete App removes local storage; Offload App retains it. Device/iCloud backups are managed through Apple’s settings.

## Validation and release tools

```sh
swift test
python3 scripts/render-release-pages.py
scripts/archive-testflight.sh --unsigned 1
```

The last command makes an unsigned optimized device archive and runs scripts/validate-release.py against the packaged app. A command runner with restricted CoreSimulator service access may fail asset compilation; use the unsigned Preflight scheme’s Product > Archive in Xcode instead, then run the validator against that archive. A paid team and normal scheme are required for an actual signed TestFlight upload. Follow release/START_HERE.md rather than uploading a preflight archive.

Original app-icon artwork is in Design/AppIcon.svg; regenerate it with `swift scripts/render-app-icon.swift`. Support/privacy HTML is generated from the bundled policy using scripts/render-release-pages.py and is ready to host, not already published. Build outputs, archives, device containers and IPAs are ignored by Git. Never commit credentials, private keys or personal device exports.

VERIFICATION.md records tests and device checks. Unit tests and an initial live area confirmation do not establish overnight background delivery or battery behavior. Continue locked-phone, departure, offline/restart and commute trials before widening the beta. Force-quitting, shutdown, permission changes, poor fixes and delayed background events can leave gaps. This beta is not a safety/emergency service.

## Apple references

- [TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)
- [Visit monitoring](https://developer.apple.com/documentation/corelocation/cllocationmanager/startmonitoringvisits())
- [Location authorization](https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services)
- [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)
- [Required reason APIs](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest)

### Recorded travel paths

The expanded map has a **Show travel path** switch, off by default, saved on this device and shared with the Recap minimap. It is independent of Include travel time (which changes accounting). Paths join existing location readings within bounded departure-to-arrival travel intervals for the selected period. They are approximate traces, not navigation directions: no road snapping, route lookup or fabricated links between visits. Routes now have separate dense capture; the geography/geocoding cadence stays about once per minute. Drawn segments require readings within 35 m reported accuracy, at most 20 seconds and 200 m apart, in the same capture session, below 100 m/s. Rejected readings and longer gaps break the line rather than drawing a speculative shortcut. Older trips without readings cannot be reconstructed. Paths can appear even when visits are unnamed. Each chronological trip has a color and direction arrows. In the expanded map, previous/next arrows cycle through All trips (the initial selection) and each trip with its time. Arrow selection frames a trip; tapping its trace selects it and updates the carousel while preserving the current viewport. Repeated taps on exact overlapping traces cycle between them. Choosing a place or cluster clears trip focus. The display toggle does not switch route capture on/off; Capture controls recording. More accurate movement capture increases battery use relative to the earlier coarse sampler; locked-phone commute and stationary battery trials remain necessary.

Drag or pinch the minimap to navigate it; single-tap to expand. Double-tap retains native map zoom. The header expand icon also opens the full-screen map. Scroll Recap from outside the map.

### First installation

On a fresh installation, opening Recap enables capture setup and requests When In Use location access. Setup requests temporary Precise Location if reduced accuracy was selected, then requests Always access for locked-phone/background capture. Pending steps persist across interrupted launches, and existing installations retain their capture choice. iOS controls the prompts and grants: Allow Once cannot be upgraded automatically; denied/restricted permissions are respected. Capture remains available for checking access or opening Settings later. Notification permission is requested on first opening this version, before the location setup on a fresh install. Contacts, motion and tracking permission are not needed. The next uploaded TestFlight build will include this flow; installing a local Debug build does not update TestFlight.

### Map trip replay

The expanded map's play icon replays all supported path segments chronologically and enables path visibility. Playback slides the normal header/footer away into a fullscreen map. The Free button explicitly releases the camera while playback continues, allowing native pan, pinch and double-tap zoom. It changes to Follow, which returns to the tracker without resetting playback and retains the browsed zoom. Gestures do not change camera mode. A pause/play control and compact speed menu remain; tapping the speed label opens checked options from 1× (initial) through 5×. Pause restores the normal map controls. Play resumes the same segment, phase, elapsed progress and coordinate; it does not restart the day. Explicit place/trip/period/overview navigation or dismissing the expanded map ends the replay session. Backgrounding pauses it. Completion returns to normal controls; starting again after completion starts a new replay.

A single screen-layer navigation marker projects its recorded coordinate in every camera mode, avoiding competing moving-annotation/camera animations. Distance-based marker easing and logarithmic zoom share one progress value: departure zoom-in overlaps acceleration, arrival zoom-out overlaps deceleration. Each zoom starts gently, accelerates and settles smoothly at its endpoint. Neighborhood framing uses the same map-rect fitting geometry as normal navigation. Unknown gaps use hidden-marker cuts rather than invented travel. Travel playback is compressed to 6–30 seconds per supported segment at 1×; 2×–5× scale moving time, while brief framing and stop beats retain their short UI durations. No playback state is written into visit or route history.

Reduce Motion uses a segment overview instead of camera following and responds to changes during an active session. Playback requests up to 60 fps with virtual-time stepping independent of actual frame rate. Visual smoothness, safe-area placement, ghosting elimination and performance still need physical-phone confirmation.

### Home and visit alerts

Home is a dedicated saved-place role. An unset Home option is always available in Visit assignment and Capture, without a fake map coordinate. Selecting Home on a visit establishes its saved circle (or reuses an existing assigned place); later Home assignments reuse that same place. Upgrades promote an existing normalized “Home” name, preserving its ID, radius, tags and history. New custom places named Home receive the role too. House icons identify assigned Home visits and map markers even with percentages off.

Recap shows a Home setup reminder until it is set. An on-device suggestion uses completed, reasonably accurate stays from the last 30 days, requiring at least two midnight-to-6am hours on three separate nights within 150 m. Competing equally frequent overnight locations suppress the guess. The setup screen previews the candidate on a map and requires confirmation; nothing is assigned automatically.

New-visit notifications use UserNotifications locally, with permission requested at first opening this version. Capture has an alert toggle and permission status/Settings recovery. New reconciled arrivals that need a name or assignment trigger one generic alert per visit; visits matched to saved places, Miscellaneous and explicit No saved place choices stay quiet. Alerts use the same pending rule as the Visits badge, with persisted deduplication; departure callbacks and existing history do not send another alert. Tapping opens that visit. Notification delivery follows delayed Core Location visit callbacks and iOS notification settings/Focus; it is not immediate arrival detection. No APNs server or remote push registration is used.

The expanded map has an icon-only horizontal style/camera control: globe switches to hybrid satellite imagery with road labels and realistic elevation; folded map returns to the flat standard map. Satellite uses an initial 45° camera pitch and permits pitch gestures in Free mode. The device remembers the style and shares it with the minimap. Switching styles keeps the map instance, selected trip and replay progress. Imagery/elevation detail depends on Apple Maps coverage and zoom.

Both styles support native two-finger rotation in the minimap, expanded browsing, and replay Free mode. Follow mode owns the camera; use the hand icon to release it before rotating during playback.

Replay waits for the fullscreen layout to settle before starting its camera frames and keeps the current heading at handoff. Resizing temporarily suspends the replay clock. Local Xcode runs disable Metal API Validation as a workaround for an observed MapKit drawable-lifetime assertion; this does not establish that the framework resource issue is repaired.

Map annotations use separate native reuse pools for place pins and clusters, retaining unchanged pins as totals update. The DEBUG-only --map-cluster-preview launch fixture runs 20 synthetic satellite focus/period/member transitions and reports completion in Xcode; it never writes synthetic places or visits. Keep this launch argument disabled for ordinary testing.

Replay uses a single ground-plane MapKit overlay for the tracker and the same projected route-edge interpolation as the polyline. Style switches and zoom transitions do not show loading covers or wait for tile readiness. One locked renderer snapshot supports concurrent tile draws; localized old/new dirty rectangles keep updates bounded. Satellite terrain and imagery still stream from MapKit and can refine during playback. The DEBUG fixture checks replay with four style switches, pause/resume and Free/Follow changes.
