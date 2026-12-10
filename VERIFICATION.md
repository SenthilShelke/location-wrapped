# Verification · 2026-11-14

- PASS: Xcode 26.6 / iOS 26.5 SDK unsigned arm64 iPhone build, deployment target iOS 17.0 (`BUILD SUCCEEDED`).
- PASS: 8 XCTest cases in the shared RecapCore Swift package, zero failures. Uses the same source files compiled into the app.
- PASS: sample day arithmetic: 8 tracked hours, 16 missing, Gym 25%, city 100%.
- PASS: duplicate interval union, open-visit exclusion, later departure reconciliation, midnight clipping, conflicting overlap attribution, overlapping circles and manual overrides, offline stub failure, border itinerary and Toronto DST boundary.
- NOT RUN: simulator UI launch. CoreSimulator's runtime service was unavailable in this environment.
- NOT RUN: signed installation, actual permission prompt flow, locked-device visit delivery, relaunch recovery on hardware, live Apple geocoder behavior, and battery impact. Follow README's physical trial checklist.

Build output had an informational App Intents metadata warning because this app has no App Intents dependency. Initial SwiftPM invocation encountered restricted global cache directories; tests passed using temporary local caches. No signing team was selected.

## Period navigation update · 2026-11-16

- PASS: unsigned iPhone build with Day / Week / Month / Year selection, date selection, previous/next navigation, current-period shortcut and explicit date bounds.
- PASS: 11 shared-core tests, zero failures, including historical Sunday vs new Monday week, month/year and leap-year durations, month/year navigation and a 25-hour DST day.
- Existing archive schema, storage path and bundle identifier retained.
- Before installation, downloaded and parsed the phone history: 4 visits, 3 saved places, 6 raw observations. Xcode reported a container-transfer warning; history.json was successfully copied and validated. Backup: /private/tmp/LocationRecap-before-period-picker.xcappdata.
- PASS: Xcode installed and launched the update on the connected iPhone. Post-install history snapshot confirms every original visit, saved place and observation is preserved; capture enabled state is unchanged.

## Nearby place suggestions · 2026-11-16

- PASS: iPhone build and launch through Xcode. 12 shared-core tests passed, including confirmation, duplicate-place reuse, and preservation of saved circles and manual decisions.
- PASS: before/after device history snapshots preserve all 4 visits, 3 places, 6 observations and enabled state. Xcode container export reports a transfer warning but history.json copies successfully and parses.
- New candidates are fetched on opening unconfirmed visits, displayed with map pins and require confirmation. Custom naming remains available. No archive schema changes.
- Still requires exercising the actual suggestions list and confirmation on an unconfirmed visit on the phone; existing confirmed visits intentionally do not show it. Apple network search failure, no results and retries have UI handling but were not exercised end to end here.

## Travel toggle · 2026-11-16

- PASS: unsigned iPhone build; 14 core tests, zero failures. New checks cover default/off and enabled denominators, coverage, travel ending at open arrival, open stays excluded, duplicate gap union, overlapping stop subtraction, historical-window clipping and initial setup exclusion.
- No archive or capture changes; travel is derived at display time.

## Independent geography capture · 2026-11-16

- PASS: 17 shared-core tests, including migration from legacy archives, round-trip sample storage, city transitions/midpoint attribution, midnight clipping, duplicate samples, unknown geography, rejected poor fixes, 15-minute gap cutoff and session discontinuities. Existing visit/travel tests still pass.
- PASS: unsigned device build and Xcode signed installation/launch. Built Info.plist includes location background mode.
- PASS: before/after phone snapshot confirms existing 6 visits, 4 saved places and 11 raw visit observations preserved. Xcode container transfer reports an error but the history file successfully copies and parses.
- Device sampler receipt/resolution counts are recorded in the handoff. Full locked-device movement/stationary/resumption, offline lookup retry and battery effects still require a new physical trial. No claim of uninterrupted capture or complete stationary coverage.

## Historical geography cutover · 2026-11-16

- PASS: 18 tests, zero failures; unsigned iPhone build passes. New test covers historical-only periods, new-only periods, straddling visits/readings and an exact cutoff without double counting.
- Legacy geography is derived from preserved completed visits strictly before geographyStartedAt. New independent observations apply at/after that timestamp. No archive mutation or inferred historical travel.

## Layout editor and country/continent cards · 2026-11-16

- PASS: 20 core tests, zero failures. Covers default layout, custom order persistence, all-hidden state, duplicate/unknown layout identifiers, country/continent mapping and legacy/new timeline aggregation.
- PASS: unsigned iPhone build. Optional countryCode decodes from existing archives without requiring a migration rewrite. Capture and saved-place matching are unchanged.
- Layout interactions (drag, hide/add, reset and relaunch persistence) still require manual UI exercise on the physical phone; only compilation/core preference serialization is verified here.

## Pending visit naming · 2026-11-16

- PASS: iPhone build and 21 core tests. Pending naming counts distinct visit IDs, includes open and ambiguous visits, ignores confident/confirmed named matches and explicit No saved place decisions, and becomes zero after assignment.
- Visits tab uses the native numeric badge (zero is hidden). Pending rows show an orange Name this visit alert and warm tint; latest-stop gray remains intact.
- Custom Save and assign now confirms the current visit in the same action so naming clears its pending state even when the accuracy radius is ambiguous. No automatic edits to existing records.

## Ongoing visit estimates · 2026-11-16

- PASS: 23 tests, zero failures; unsigned iPhone build passes. New checks cover clock growth, duplicate/overlap-safe coverage, travel separation, midnight clipping, superseded open events, unchanged raw visits and final reconciliation to completed totals.
- Estimates are computed in memory only. No history schema or capture changes.

## Unaccounted time independent of travel toggle

- PASS: 23 tests with revised gap expectations and assertions that missing time stays fixed across toggle states, including a current ongoing visit. Visit time + inferred travel + missing time equals elapsed time in the tested bounded-trip case.

## Commute repair · 2026-11-19

- PASS: 28 tests; unsigned iPhone build. Regressions cover a 274 m arrival/departure coordinate correction, delayed arrival callbacks, assignment preservation, repair idempotence and archived originals, stale-open travel suppression, stationary intervals and session restarts, and cutoff-limited gap backfill without double counting.
- PASS: replay of the actual Nov 19 snapshot in memory: 13 active visits become 12 active plus one archived duplicate; saved-place IDs and raw event count remain intact. Restored travel is approximately 240.35 minutes and visit-model missing time becomes zero for the inspected day/window. This does not establish accuracy of all Apple timestamps.
- Fresh external backup verified before installation: 13 visits, 35 raw observations, 10 saved places. An additional full original backup is created on-device by the migration before any repair writes.
- Geography stationary state and labeled backfill are estimates; they do not invent the missing morning station/office boundary. Locked-phone/battery validation remains required.

- PASS after signed installation: actual phone archive has 12 active visits and 1 archived duplicate. All 10 saved places, 35 raw observations and surviving manual place assignments preserved. On-device history-before-repair-v1.json matches the fresh external original exactly. Repair version is 1; all active visit geographies resolved. Stationary-state lifecycle remains to be exercised by the next physical trial.

## Duplicate saved places · 2026-11-19

- PASS: 32 tests and unsigned iPhone build. New regressions verify suggestion reuse beyond 50 m, normalized-name uniqueness and nonmutation on rejected custom saves, stable circle/label preservation, Apple identity reuse, idempotent consolidation and visit-time preservation.
- Fresh backup before installation: 12 active visits, 35 raw observations and 11 saved circles, including pairs of Kitchener Station, Union Station and Work. External snapshot: /private/tmp/LocationRecap-before-place-dedupe.xcappdata.
- PASS after signed installation on the connected iPhone: 8 unique saved places and 3 archived original circles; one Kitchener Station, Union Station and Work each. All 12 visit IDs/timestamps and 35 raw observations unchanged, assignment names preserved, and geography backfill cutoff unchanged. The on-device history-before-place-dedupe-v2.json matches the external pre-install archive exactly. All original place IDs remain active or archived. Duplicate-alert UI is compiled; interaction behavior is covered by core tests rather than a live duplicate save on personal data.

## Places Map insight · 2026-11-19

- PASS: 34 core tests, including saved-place ID totals/counts, period clipping, ongoing stays, identical percentage denominators with the travel toggle, duplicate observation IDs and exclusion of ambiguous/conflicting time from pins. Unsigned iPhone build succeeds.
- The implementation adds no archive fields or capture changes. Layout addition uses UserDefaults and preserves existing nonempty layout ordering; an explicitly empty layout stays empty.
- PASS in iPhone 17 Pro iOS 26.5 simulator: sample-day map shows Gym · 25%, agreeing with Visits Breakdown; selecting the annotation shows 2 h, 25%, 1 visit. Unassigned remainder is 75%. Expanded map opens with the same details and a Choose a place control. Visually checked compact/expanded layout and compact dark appearance. Map tiles load, labels remain legible, and the page scrolls past the fixed compact map. Crowded clustering, large accessibility type and long labels have implementation handling but were not exhaustively exercised on-device.
- PASS: final signed build installed and launched on Senthil’s connected iPhone through Xcode after the touch-target refinement. Same bundle/container; no history migration or capture changes in this feature.

## Map cluster drill-down · 2026-11-19

- PASS: unsigned iPhone build; signed simulator build. No changes to aggregation, capture, or persisted history.
- PASS: interactive five-place DEBUG fixture in iPhone 17 Pro simulator (dark appearance). Tapping a three-place cluster fits that group's bounds and separates Office from a two-place cluster; member list shows Home, Cafe and Office with 1 h / 20% each. Tapping the coincident Home/Cafe pair fits to street/building scale and lists both. Selecting Cafe shows 1 h / 20% / 1 visit, dismisses the member list and focuses its location. Group lists remain available when geometry prevents separate labels. Shared scheme preview argument disabled after verification.
- PASS: final signed update launched on Senthil’s connected iPhone with the fixture argument disabled. Same bundle and history container retained.
- PASS: Release iPhone build, excluding DEBUG fixture code. Confirmed preview launch checkbox off in Xcode Scheme editor and on disk (`isEnabled = "NO"`), then relaunched the normal app on the connected iPhone.

## Dedicated Map tab · 2026-11-19

- PASS: 34 core tests and unsigned iPhone build. Legacy placesMap layout tokens are ignored, remaining cards keep their order, default Recap layout returns to summary/visits/geography. No persistence/capture changes.
- PASS in iPhone 17 Pro simulator: visible tab order Recap, Visits, Map, Capture. Map has its own interactive viewport and date/travel controls. Choosing Nov 18 in Map's calendar sheet changes Recap's date to Nov 18; selecting Sample day in Recap shows Gym · 25% in Map; enabling travel in Map shows the toggle enabled in Recap. Empty-period state and full-map dark layout inspected. Edit layout contains no map option. Existing cluster/member-list implementation is retained.
- PASS: final signed build launched on Senthil’s connected iPhone with preview argument disabled. Bundle/container retained; existing visits and saved locations require no migration.

## Map initial framing / missing labels · 2026-11-19

- Diagnosis: the Nov 19 post-dedupe phone snapshot yields saved-place map totals for Home, Kitchener Station, Union Station, Work and Georgetown Station; Kitchener's 2% is not the sole saved-place time. Xcode's phone console reports a zero-width/height map drawable during initialization. Camera fitting previously ran once in updateUIView, before final map layout.
- Fix: native layout callback fits again when bounds settle/change; explicit annotation identity refresh and nonclustered cluster views; Show all places control. Pan/zoom remains untouched when bounds and framing identity are unchanged. No history/aggregation/capture changes.
- PASS: unsigned iPhone build and signed simulator build. Cold launch of five-place Waterloo/Toronto fixture shows both 60% and 40% groups at Southern Ontario scale, rather than one pin at continental scale. Group tap lists all three Waterloo members; Show all places returns to both groups. Coincident pair retained in fixture.
- PASS: signed final update launched on Senthil’s connected iPhone. Fixture argument disabled in Xcode and confirmed on disk. Same history container and totals retained.

## Smooth map recentering · 2026-11-20

- Native MapKit animated region/visible-rect transitions replace immediate camera movement after initial fitting; subsequent layout corrections also animate. Reduce Motion retains immediate transitions. Capture, saved history and time calculations unchanged.
- PASS: unsigned iPhone build and final signed update launched on Senthil’s connected iPhone. Native animation is enabled in both single-place and multi-place fitting paths; animation timing has not been measured on the physical device.

## Percentage precision · 2026-11-20

- Text details now use a shared locale-aware percent formatter with exactly two fractional digits. Map annotations retain their existing whole-number formatter. Applies to Recap visits/geography, member lists, selected-place details, place chooser, legends and progress accessibility value. Calculations and persisted data unchanged.
- PASS: unsigned iPhone build and signed update launched on the connected iPhone. Source audit confirms only annotation/cluster labels use whole-number mapPercent; all explicit detail percentages use detailPercent. No new tests for this formatting-only change.

## Monitored-area stationary geography fix · 2026-11-20

- Confirmed the undercount came from long distance-filter silence with no stationary interval. A pause-only callback can be absent; a late pause can also fail the anchor freshness guard. A fixed historical repair cutoff does not cover later gaps. Personal location traces and device exports remain outside this repository.
- PASS: 39 core tests (five new regressions) and unsigned iPhone build. Tests cover fresh/accurate anchor acceptance, stale/poor/cross-session rejection, 18-hour silence without pause or visits, confirmation-time start, ending on exit, inside/outside/uncertain fixes, unsupported travel and restart gaps, one-time historical repair and preservation of input history. Sample evidence retains priority over area estimates.
- PASS: in-memory repair of a locally held device snapshot restores known stay intervals as labeled visit-based estimates while preserving visits, raw observations, saved places and location samples. Unsupported gaps remain unknown. The repair cutoff advances once and remains fixed afterward.
- PASS: signed installation on a physical iPhone. Verified a fresh high-accuracy location fix and an open 200 m monitored-area interval created by an actual Core Location inside-state callback. Existing visit, event and saved-place arrays are unchanged; original location samples are retained as an identical prefix. The on-device pre-migration backup matches the external pre-install archive byte-for-byte.
- PASS: replay of the installed archive with its live monitoring session advances monitored-area time by exactly 60 seconds when the window advances one minute without additional readings.
- Overnight/locked-phone departure, OS exit latency and battery use still need a sustained physical field trial; the initial live confirmation and software tests do not establish those outcomes.

## Visit matching-radius editor · 2026-11-20

- PASS: 41 core tests and unsigned iPhone build. New regressions verify saving an existing place's smaller radius preserves its identity/name/center and current visit's assignment/timestamps, survives JSON round-trip, and rejects invalid radii or an unrelated place without mutations.
- Assigned editor uses the saved circle center/radius with Save changes; unassigned creation keeps Save and assign. The draft reloads on appearance and assignment identity changes. Additional explanatory note intentionally omitted.
- PASS: final signed build launched on the connected iPhone. Save/reopen persistence and assignment preservation are covered by core tests; the physical-device slider/save interaction was not driven remotely. No capture algorithm or visit timestamps changed in this UI update.

## TestFlight local preparation · 2026-11-20

- Added original opaque app icon/asset catalog, bundled required-reason privacy manifest, offline in-app privacy policy, static support/privacy pages, beta description, What to Test, reviewer notes and owner handoff.
- Release identity is com.senthilshelke.LocationRecap / 0.1.0 (1); Debug identity/team remains unchanged. Unsigned Preflight configuration allows local archive checks before paid enrollment. Brand-new installs mark area capture as current without later applying a legacy backfill migration.
- PASS: 41 core tests. Xcode UI built an optimized unsigned device archive with icon/resources; command-runner asset compilation cannot access its installed CoreSimulator service. Archive validator checks 17 actual packaging properties. All beta-copy fields fit the checked 4,000-character limit and public-page internal links resolve.
- PASS: simulator policy navigation before capture/permission, bundled text, dark/light rendering and bottom-link scrolling; final light link contrast checked. Home Screen icon visually confirmed. Static HTML source/links validated, not browser-rendered. Details and remaining external steps are recorded in release/VALIDATION.md and release/START_HERE.md.
- Paid signing/upload, identifier/name availability, public policy hosting, external beta approval and sustained physical-device trials remain outside the local preparation. No credentials or personal device history are bundled.


## Stale current visit after independent departure evidence · 2026-11-22

- Current-stop highlighting, live visit totals and map percentages now share independent geography-sample evidence. A valid reading with accuracy at most 100 m disproves presence only when its uncertainty disk is outside max(150 m, visit accuracy + 100 m). Saved-place matching radii and reverse-geocoding success do not control this check.
- After the first clear away reading, the estimated stay ends at the last supporting reading before it, or arrival if none. Later return readings never revive that open visit. Raw visits, observations, assignments and departure fields are unchanged; a later Apple departure remains authoritative. No synthetic Home visit or travel interval is created.
- PASS: 45 core tests, including overnight clipping, unsorted samples, noisy/pre-arrival/future/undelivered/invalid fixes, missing supporting evidence, no resurrection on return, and reconciliation of a delayed departure preserving visit identity/assignment.
- PASS: local replay of the private device snapshot removes the stale cafe's current-stop status, freezes its estimate, and leaves the input history byte-for-byte unchanged. Personal traces are not included in this repository.
- PASS: Xcode signed iPhone build with the existing Debug identifier. Renewed profile expires November 29, 2026 at 1:08 a.m. Toronto time. Initial physical launch is blocked by iOS requesting developer-certificate trust; on-device launch/UI verification remains pending.
- The November 20 unsigned TestFlight preflight archive predates this fix. Rebuild the normal distribution scheme for a future upload.


## Miscellaneous visit category · 2026-11-22

- Added an optional per-visit Miscellaneous assignment. Old archives decode without a migration; no saved place or matching radius is created. The assignment overrides matching only for the selected visit, clears pending-name alerts/badges and blocks nearby-place suggestions until reassigned.
- Visits Breakdown combines miscellaneous durations across coordinates, with the existing travel denominator behavior. Geography, raw observations, arrival/departure times and future visits at the same coordinates remain independent. Map saved-place pins exclude the category.
- PASS: 48 core tests. New regressions cover legacy/new JSON, assignment transitions, future-place matching, badge resolution, combining category time, geography/travel preservation, no map-place allocation and preservation through Apple departure updates.
- PASS: iOS simulator UI: assignment option visible directly below the map; selecting Miscellaneous hides radius/creation/suggestions, changes the visit title, clears the orange naming alert and decreases badge from 2 to 1. Reopening retains selection; switching to Automatic restores suggestions. The synthetic simulator-only visual fixture was removed from source before the device build. Recap grouping/percentages are verified by core tests; the Recap category row was not visually inspected.
- PASS: signed build launched on the physical iPhone with the existing identifier. Post-install history preserves all 27 prior visits, 18 saved places and 63 raw observations exactly, including the manual café departure. No personal visit was automatically marked miscellaneous.


## Saved-place tags · 2026-11-22

- SavedPlace has optional tags for backward-compatible archives; visits have no tag field. Tags are edited on saved places through Capture or an assigned visit. Changes persist immediately, reuse existing labels and ignore case/whitespace duplicates. Tags apply to all matched past/future visits without changing assignments, matching radii or raw history.
- Optional Tags Breakdown insight can be added/reordered through Edit layout; existing layouts/defaults stay intact. Tag details list contributing saved places. Tags count each attributed time segment once per tag; labels can overlap, so summed percentages can exceed 100%. Travel changes the denominator but has no tags; miscellaneous/ambiguous/unassigned visits do not inherit place tags. Existing time/geography aggregation remains unchanged.
- PASS: 52 core tests, including legacy JSON, normalized/deduplicated persistence, retrospective edits, shared/multiple tags, removal, travel denominator, midnight/period clipping, ongoing estimates, duplicate visits and miscellaneous/ambiguity exclusion.
- PASS: simulator UI using temporary synthetic places: Campus 16m / 100.00%, Studying 6m / 37.50%; Campus detail Library 10m / 62.50%, E7 6m / 37.50%. Added Restaurants in the editor, removed Campus from E7 and verified both selection changes after reopening. The temporary simulator fixture was removed from source before the physical-device build.
- Bundled privacy policy and generated support/privacy pages now explicitly include locally stored place tags. November 20 preflight archives still predate subsequent app changes and must be rebuilt for distribution.
- PASS: final signed build launched on the connected iPhone. Post-install snapshot retains all 27 prior visits, 18 saved places and 63 raw observations, with the manual café departure preserved. No personal place was automatically tagged.


## TestFlight archive attempt · 2026-11-24

- Owner reports paid Individual membership active on team 23ZW3G3GF4, release App ID/app record created and TestFlight test information saved. Support-site/GitHub repository creation deferred by owner; no website was published.
- Release now explicitly selects the existing enrolled team. Built a fresh normal-scheme Release archive (0.1.0 build 1) in Xcode containing the latest miscellaneous/tag features and current privacy policy, copied to .release-build/LocationRecap-testflight-0.1.0-1.xcarchive. All 17 packaging checks pass. Restricted CLI codesign trust validation failed, so this does not establish distribution-signing validity.
- Xcode's App Store Connect validation is blocked: it still identifies the team as a Personal Team not enrolled in the Developer Program. Apple Accounts settings shows the Gmail account and developer team, but the distribution flow has not refreshed the membership. Requested owner sign out/sign back in locally in Xcode to refresh account/2FA. No build has been uploaded or submitted for beta review in this attempt.

- FOLLOW-UP PASS: after the owner refreshed Xcode account sign-in, Apple App Store Connect validation and normal App Store Connect upload both completed for 0.1.0 (1). Only warning: iOS 27 SDK required beginning April 2027. Upload completion was observed in Xcode; processing/tester availability and external beta review are not yet verified.

## Recap and Visits presentation refresh · 2026-12-05

- Replaced Recap's always-visible form sections with a scrolling analytics layout: compact previous/period/next control, travel toggle above insights, proportional visit/travel/missing coverage strip, ranked breakdown bars, expandable time/travel details, and Cities/Regions switching. Shows the first four places / three geographic entries with controls to show all. Existing optional insights, layout preferences, shared period state and synthetic replay remain available. Demo data and calculation explanations now live in the Recap options menu.
- Visits now groups stops by arrival/departure day and presents individual stops with paired explicit Arrival/Departure labels, duration, current/pending state and direct detail navigation. Full dates remain on cross-day departures; uncertain/current statuses remain qualified. No capture, aggregation, model, archive, bundle-ID or schema changes were made in this refresh.
- PASS: 52 shared-core XCTest cases, zero failures. Direct Swift typechecking against the iOS simulator SDK passes. CLI asset compilation remains blocked by restricted CoreSimulator access; the normal Xcode UI successfully built and ran the current source in iPhone 17 Pro / iOS 26.5 Simulator.
- PASS in Simulator: populated and empty Recap layouts; light/dark appearances; two text-size increments; travel toggle; time-details expansion; travel-interval expansion; city/region switching; layout hide/reset; visit rows and arrival/departure presentation. Existing simulator-only sample history was used; no synthetic history was added to the phone or source.
- Independent finish review identified metric compression at larger text, disclosure target height, an obscured ongoing-estimate qualification and hidden percentage basis. All four fixes were reviewed as resolved (ongoing qualifier verified in source, no active ongoing screenshot). Final captures live under .impeccable/review locally; lower insights were framed by temporarily hiding Summary using the existing simulator layout editor. Largest accessibility categories, VoiceOver, and hardware scroll/gesture polish were not exhaustively verified; simulator drag scrolling was unreliable through the automation surface.
- PASS: final normal-scheme Debug build installed and Xcode reports Running LocationRecap on the connected physical iPhone. This updates the existing development identifier; TestFlight distribution was not changed. No deletion, container replacement or migration was performed. Personal device history was not exported for this UI task.

## Combined geography levels · 2026-12-05

- Geography Breakdown now switches between Cities, Regions, Countries and Continents using one segmented selector. Country/continent cards were removed from the insight list and layout editor; all four levels share the existing geography-covered denominator and aggregation.
- Legacy layout tokens countries/continents decode to one geography card at the earliest geographic position, deduplicating repeated levels while retaining other card order and explicitly hidden layouts. No location history or capture changes. Full country/continent labels are preserved rather than split as city context.
- PASS: 52 core tests, including updated legacy-layout migration assertions; Swift SDK typecheck. Xcode simulator build/run passed. On iPhone 17 Pro simulator, all four labels fit, Countries displayed Canada and Continents displayed North America in the same section. Layout editor no longer offers separate country/continent cards. Simulator default layout restored afterward.
- PASS: final signed Debug build installed; Xcode reports Running LocationRecap on the connected iPhone. TestFlight remains unchanged.

## Map-first Recap and expanded map · 2026-12-05

- Added a compact 240-point saved-places map as the first default Recap insight beneath the period/travel controls. Preview is a single accessible expand button; its native map does not pan/zoom or intercept scrolling. Tap presents the existing interactive map full-screen, including percentages, cluster drill-down, place details, chooser and recentering. Done returns to Recap. Removed standalone Map tab; navigation is Recap / Visits / Capture.
- Introduced layout preference recap.layout.v2, upgraded once from the previous preference with Map first and other card order retained. The map can subsequently be moved/hidden; hidden/all-hidden layouts remain representable. No history schema, capture or aggregation changes.
- PASS: 53 XCTest cases, zero failures, including map layout upgrade/order/deduplication and later removal persistence. Swift SDK typecheck and Xcode simulator build pass.
- PASS on iPhone 17 Pro / iOS 26.5 simulator: compact map displays synthetic Library/E7 locations; expansion opens without tab bar; place selection shows 10m / 55.56% / 1 visit after enabling travel, with 2m / 11.11% travel. Done returns to Recap with the same travel toggle and updated preview labels/main total. Historical empty period shows a useful no-place-time state; returning restores pins. Light appearance and dark with two preferred-text-size increments inspected; native screenshots in .impeccable/review. Gesture reliability/VoiceOver/largest accessibility categories are not exhaustively verified.
- Finish review disposition: ship within the scoped three-capture review; no material regression found. PASS: final signed Debug update installed and Xcode reports Running LocationRecap on the connected physical iPhone. TestFlight was not updated; no app/container deletion or history replacement was performed.

## Recorded travel paths and interactive minimap · 2026-12-09

- Added Show travel path to the expanded map, initially off, persisted under map.showTravelPath and shared with the Recap minimap. Independent of Include travel time; no capture, accounting, history schema or saved-place changes.
- Native MapKit polylines connect existing valid location readings only within bounded travel intervals clipped to the selected period. Accuracy over 250 m, invalid coordinates, session changes, gaps over 15 minutes and jumps over 100 m/s split traces; no directions queries, road snapping or invented visit-to-visit segments. Trips without adequate readings remain undrawn. Filtering/sorting occurs once per request, followed by a chronological sweep of intervals/readings.
- Minimap now enables native pan/zoom. A single-tap recognizer opens the existing expanded view, deferring to pan, pinch and multiple-tap gestures. Header/footer expansion buttons and a native accessibility action provide alternate expansion paths. Path bounds participate in overview framing and recentering; ordinary map gestures do not reset the camera.
- PASS: 55 core XCTest cases, including chronological ordering, travel-only filtering, period clipping, missing endpoint visits, poor/invalid fixes, session changes and long gaps. Final store-backed Swift source typechecks against the iOS simulator SDK; git diff --check passes.
- PASS: Xcode simulator build/run and isolated synthetic visual inputs (never persisted): default-off switch, enabled expanded path, same path on returning to Recap, and disabled path removal. Dark minimap/expanded and light disabled-state captures saved under .impeccable/review/phone-path-*.png. Temporary fixture removed before the physical build; no user history or container replacement.
- Independent native finish review passed the scoped static presentation with no additional visual fix required. Native HTML/CSS detector skipped. Gesture automation is inconclusive: attempted drags behave as taps even on the expanded native map. Physical pan/pinch/single-tap behavior and VoiceOver/largest Dynamic Type remain unverified; do not treat static screenshot review as gesture validation.
- PASS: final store-backed signed Debug update installed; Xcode reports Running LocationRecap on Senthil’s iPhone. Owner confirms paths visible on hardware. TestFlight unchanged. Owner requests no further simulator testing.
- Hardware feedback: outbound/return traces overlap indistinguishably; sparse straight-line interpolation appears to cross buildings and grass. Current traces must not be presented as precise routes. Trip differentiation and a more conservative uncertainty presentation require follow-up; historic missing geometry cannot be recovered from these readings alone.

## Trip differentiation and adaptive future route capture · 2026-12-09

- Replaced same-color traces with per-trip colors, screen-scaled direction chevrons and an expanded-map All trips selector showing origin/destination/time. Selecting a trip draws it above faded alternatives and frames its supported trace; place/cluster selection clears trip focus. Invalidated trip IDs clear automatically after arrival/departure reconciliation. Both map sizes use the same renderer; the existing default-off display switch remains independent of capture and accounting.
- New route capture requests best accuracy / 5 m movement during movement (10 m Low Power Mode), backs off after 120 seconds of stationary evidence to nearest-10-m / 25 m with automatic pauses, and returns to acquisition on movement/resume/area exit. Policy uses Core Location speed/displacement; no motion permission, social upload or directions provider added. Distinct poor-signal backoff and an execution-dependent watchdog bound high-accuracy attempts without usable readings; poor signal is never converted into stationary geography evidence.
- Route retention accepts fresh valid readings with reported accuracy <=35 m, keeps movement >=5 m with >=1-second spacing or a quiet point after 10 seconds, and rejects impossible jumps. Display requires same-session pairs <=20 seconds and <=200 m apart. This intentionally removes old speculative chords; no roads/rails are inferred or snapped. GPS error can still place a point off a road, so this is not a guarantee of exact geometry.
- Dense routes append in protected daily Routes/route-<UTC-day>.jsonl batches, normally every 15 seconds, with background/disable/other-save flushes. The normal history.json omits route arrays, avoiding lifetime route re-encoding per save. Startup loads/deduplicates local route files; incomplete individual records do not prevent later batches loading. Abrupt termination can lose the unflushed batch. Entire route history is currently loaded into memory at startup; very large histories may eventually require indexed/windowed loading.
- Existing visit capture, assignment, arrival/departure reconciliation and accounting remain intact; geography retains its existing ~one-minute resolution/geocoding cadence with improved input accuracy. Added Route points count to Capture diagnostics and updated bundled/generated privacy wording for dense adaptive capture. Existing local history retained; no migration deletes or phone container replacement.
- PASS: 61 core XCTest cases, zero failures. New cases cover dense vs sparse trace boundaries, outbound/return metadata, movement/stationary/poor-signal backoff and recovery, out-of-order readings, retention filtering, daily file append/reload and interrupted-record recovery. Final physical-iOS SDK Swift typecheck passes; diff whitespace check passes.
- Source-level independent review passes after correcting trip/place focus conflict and poor-signal battery edge. No current-render or runtime battery verdict. No further Simulator work per owner request. Actual background route coverage, pause/resume, arrows/colors/selector on hardware and battery impact require the next physical trial; watchdog timing also depends on iOS allowing app execution.
- PASS: final signed Debug update installed and Xcode reports Running LocationRecap on Senthil’s iPhone. The physical-iPhone executable timestamp is newer than all final Swift edits. TestFlight was not changed; no app deletion or history/container replacement was performed.

## Compact-map cleanup and first-install permissions · 2026-12-09

- Removed Share of visit time / Share of visit and travel time and Expand map footer from the compact map. Map tap, header expand icon and native accessibility action remain. Expanded-map accounting details and other breakdown subtitles are unchanged.
- Fresh installs now start capture setup from ContentView's first appearance; no visit to Capture is required. Native When In Use request is followed by serialized temporary Precise Location (if reduced), then Always access. Pending steps use UserDefaults so an interrupted first launch can resume. Application-active and authorization callbacks advance setup; an in-flight guard prevents overlapping precision/background requests.
- Existing installations are marked as handled without automatically enabling disabled capture or requesting permissions again. Denied/restricted permissions clear pending requests; Capture still offers explicit retry/Settings. Allow Once cannot be upgraded by the app; iOS controls prompt availability and actual grants. The app requests no unrelated permissions.
- Added matching AccurateTravelPaths temporary precision purpose dictionary, refreshed all build configurations' location usage strings and bundled/generated privacy text. Background location capability retained.
- PASS: final physical-iOS SDK Swift typecheck, Info.plist/project plist lint and git diff whitespace check. No core model changes in this step; previous 61 core tests remain applicable. Independent source review passes after fixing interrupted-setup persistence and Allow Once/precision ordering. Runtime permission-sheet timing on a fresh installation is unverified: no phone permission reset or app deletion, and no Simulator run per owner request. TestFlight rollout remains a separate upload.
- PASS: signed Debug update installed; Xcode reports Running LocationRecap on Senthil’s iPhone. Executable is newer than all final Swift edits; built Info.plist contains both location permission strings and AccurateTravelPaths temporary-precision dictionary. TestFlight unchanged. Existing phone permissions/history were not reset.
