# Location Recap technical project handoff for resume writing

Prepared December 1, 2026. Repository: `location-wrapped`. Project name: **Location Recap**; Xcode target: `LocationRecap`.

## Purpose and claim boundaries

This is a knowledge bank for an AI helping write software engineering internship resumes, STAR interview stories, and XYZ accomplishment bullets. Use the technical facts, product decisions, and evidence below to select a few strong accomplishments for a specific job description. This is not a final resume.

The project is an independently initiated, AI-assisted native iPhone application, developed through iterative product requirements, implementation, real-device testing, and debugging. The owner supplied the product direction, used the app on real trips, identified incorrect behavior, and drove revisions. Confirm which implementation details the owner can personally explain before attributing detailed algorithm or code authorship in an interview story. Do not invent a team, employer, leadership scope, or unaided authorship.

Implementation facts below were checked against the current source. Historical build, device, migration, and test results come from `VERIFICATION.md` and the release records. External TestFlight approval comes from the owner's November 27 screenshot. These evidence types have different scope: a passing unit test does not prove continuous background capture, and Apple beta approval does not establish location accuracy or product adoption.

## Project overview and release status

**Short description:** Location Recap turns iPhone location events into a personal time-use dashboard showing time at saved places, inferred travel between stops, and an independently calculated breakdown by city, region, country, and continent.

**Problem:** Raw location coordinates and delayed arrival/departure callbacks are difficult to interpret as a personal history. A useful recap needs understandable place names, consistent time totals, historical navigation, and honest handling of incomplete or conflicting evidence. A commute also exposes why time in a city is a different question from time at a saved place: a person can remain in a city while traveling between locations.

**Product approach:** Capture and retain location evidence locally, derive interval-based insights on the device, let users confirm meaningful places, and present both chronological visits and spatial map views. No app account or developer-operated server is required.

**Status supported by evidence:**

- Development and physical-iPhone trials began in November 2026, with ongoing changes through the first beta release.
- Version **0.1.0, build 1** was archived, validated, and uploaded through Xcode to App Store Connect on November 24, 2026.
- The owner's November 27 screenshot shows the build **Approved** in the external **Friends beta** TestFlight group.
- This is an approved external beta, not a public App Store launch. The screenshot shows zero testers in that group; no external adoption metric is established.
- Local Debug and TestFlight installations use different bundle identifiers and separate storage. The production/TestFlight app therefore starts with fresh history; normal updates within the same installation retain local data, subject to compatible migrations.

**Suitable one-line framing:** “Built and beta-released a native iOS location analytics app that converts delayed location events into visit, travel, and geographic time breakdowns with interactive maps.”

## Technology stack

| Layer | Technologies actually used | Role in this project |
| --- | --- | --- |
| Language | Swift; app build setting uses Swift 5 language mode | Native app, models, reconciliation, spatial matching, aggregation, and tests. Do not label it a Swift 6 migration. |
| UI | SwiftUI | Four-tab app, navigation stacks, lists, forms, sheets, bindings, toggles, date controls, layout editing, and live insight presentation. |
| UI state and reactive updates | `ObservableObject`, `@Published`, `@StateObject`, `@EnvironmentObject`, `@State`, `@Binding`, `@AppStorage`, NotificationCenter publishers | Shared application state, screen state, persisted layout preferences, lifecycle refresh, and Low Power Mode notifications. Uses SwiftUI/Combine observation facilities rather than the newer Observation macro. |
| Concurrency | Swift concurrency: `async`/`await`, `Task`, `@MainActor` | Asynchronous geography lookups and nearby-place search, cancellation handling, and main-actor state ownership. |
| Location services | Core Location: `CLLocationManager`, `CLVisit`, `CLLocation`, `CLCircularRegion`, authorization/accuracy APIs | Visit callbacks, independent background geography sampling, significant-change monitoring, and monitored-area presence estimates. |
| Maps and search | MapKit: SwiftUI map components, `MKMapView`, `MKAnnotation`, `MKAnnotationView`, `MKClusterAnnotation`, `MKMapViewDelegate`, `MKLocalSearch`, `MKLocalPointsOfInterestRequest` | Visit detail maps, saved-place percentage annotations, clustering, camera fitting, and candidate place-name suggestions. |
| Reverse geocoding | `MKReverseGeocodingRequest` on iOS 26 and newer; `CLGeocoder` fallback | Resolve coordinates to city, administrative region, country, and country code. Availability checks preserve support for older iOS versions. |
| Native interoperability | UIKit through `UIViewRepresentable` and a Coordinator; `UILabel`, `UIView`, `UIAccessibility` | Custom MapKit annotation layout and clustering behavior inside a SwiftUI app; accessibility and Reduce Motion support. |
| Core utilities | Foundation: `Date`, `DateInterval`, `Calendar`, `TimeZone`, `UUID`, `FileManager`, `Codable`, `JSONEncoder`/`JSONDecoder` | Calendar-aware interval calculations, stable identity, serialization, filesystem persistence, and string normalization. |
| Local persistence | Codable JSON in Application Support; atomic writes; iOS file protection; UserDefaults via `@AppStorage` | Location history and repair backups are JSON files; dashboard layout is an app preference. **No SQLite, Core Data, SwiftData, or cloud database.** |
| Tests and modularity | Swift Package Manager, `RecapCore` library target, XCTest, injectable `VisitGeocoder` protocol and stub | Test the same Foundation-only core source used by the app without requiring location permissions or live Apple services. No third-party package dependencies are declared. |
| Build and release | Xcode project, shared schemes, Debug/Release/Preflight configurations, `xcodebuild`, Apple signing/provisioning, App Store Connect, TestFlight | Physical-device builds, unsigned optimized preflight archives, signed distribution, and external beta approval. |
| Supporting automation | Python 3, Bash, Swift scripting; Python `plistlib`, JSON and filesystem inspection | Archive validation, archive orchestration, generated support/privacy HTML, and app-icon generation. These are development/release utilities, not an app backend. |
| Assets and release materials | SVG icon source, PNG asset catalog, JSON policy, Apple privacy manifest, static HTML/CSS pages | Original branding, offline privacy policy, required-reason API declaration, and prepared support materials. |
| Version control | Git; existing GitHub workflow discussed in project history | Source/version management. Automated TestFlight delivery from Git pushes is **not configured**. |

**Platform:** iPhone application with an **iOS 17.0 minimum deployment target**. Recorded builds used Xcode 26.6 and the iOS 26.5 SDK. The test package declares macOS 13 or newer so core tests can run on the development Mac; this is not a separate macOS product.

## Architecture and data flow

### Separation of responsibilities

The app uses a small layered design: SwiftUI screens, an observable store that owns platform services and persistence, and a Foundation-only core for deterministic domain logic. It has MVVM-like state separation, but the code does not implement a separate view model for every screen; avoid claiming a formal, comprehensive MVVM architecture.

```text
Apple visit callbacks ──> raw Observation history ──> reconciliation ──> Visit records
                                                                          │
Saved places + assignment rules + tags ────────────────────────────────────┤
                                                                          v
                                                    visit/travel/tag aggregation
                                                                          │
                                                               Recap + Visits + Map

Independent location samples + monitored-area callbacks
                           │
                           v
              geography resolution + evidence timeline
                           │
                           v
                 city/region/country/continent insights

Store persists evidence and user decisions locally as a Codable JSON archive.
```

These pipelines are related but answer different questions. Visit durations come from arrival/departure events and provisional ongoing estimates. Geography uses sampled locations and monitored-area evidence, with explicitly bounded legacy backfill. It does not simply copy saved-place durations or assign a whole route to the city of its endpoints.

### Domain model

| Model | Meaning and relevant fields |
| --- | --- |
| `Observation` | Original Apple visit callback: receipt time, coordinates, accuracy, optional arrival/departure, source. Kept separately from derived records for diagnosis and repair. |
| `Visit` | A stop in time: stable UUID, coordinates/accuracy, optional arrival and departure, resolved geography, manual assignment fields, and optional miscellaneous flag. |
| `SavedPlace` | A reusable real-world place: UUID, name, coordinate, matching radius, optional Apple place identifier, optional tags. Several visits can refer to one place. |
| `GeographySample` | Independent timestamped reading with receipt time, accuracy, session ID, coordinates, and optional resolved geography. |
| `StationaryStay` | Monitored-area interval with start, last confirmation, optional end, anchor sample, session identity, and optional radius. |
| `Archive` | Serialized history containing visits, raw observations, places, samples, stationary evidence, enabled state, diagnostic messages, repair versions, and preserved superseded records. |
| `Totals` / `GeographyTotals` | Derived, period-specific time totals. Saved-place map attribution uses UUID-keyed totals; tags and geography have their own breakdowns. |

### Interval accounting

- Day, week, month, and year windows use calendar operations in the device's current time zone. ISO weeks start Monday; current periods are clipped to now.
- Visit aggregation clips intervals to the selected window, sorts unique interval boundaries, and processes each segment once. Overlapping callbacks do not simply add duplicate duration.
- Conflicting labels become an explicit unknown/conflict category instead of arbitrarily choosing a place or counting the same elapsed time twice.
- Inferred travel uses bounded departure-to-next-arrival gaps, subtracts occupied stop intervals, and merges adjacent eligible segments. A stale open visit is bounded by subsequent arrivals for this calculation.
- With travel enabled: `accounted = tracked visit time + inferred travel`. With travel disabled: `accounted = tracked visit time`.
- Genuine missing time is calculated independently of the toggle: `max(0, elapsed − tracked visit time − inferred travel)`. Hiding travel does not relabel known travel as missing evidence.
- Geography has its own covered/missing totals; geography and visit totals are alternative views of the same elapsed time, not categories to add together.
- These are interval boundary/segmentation algorithms implemented with arrays, sets, and dictionaries. No large-scale performance benchmark or optimized asymptotic complexity claim has been established.

### Local durability and schema evolution

History is stored at `Application Support/LocationRecap/history.json`. Writes are atomic and use `completeFileProtectionUntilFirstUserAuthentication`, allowing background access after the first unlock following a restart. Read failure pauses capture to protect the existing file rather than silently replacing it.

New fields such as tags and miscellaneous classification are optional for backward-compatible decoding. One-time repair versions guard reconciliation, saved-place consolidation, and geography backfill. Original files are backed up before repairs; superseded visits/places remain archived. Process restarts close abandoned stationary estimates at their last confirmation instead of assuming continuous presence.

Geographic continent labels are derived from Foundation locale/region metadata and country codes, including a North/South America split; there is no separate continent lookup service.

This is local file persistence, not a custom encrypted database, server event bus, or full event-sourcing framework. Retaining raw callbacks does provide a useful audit/replay trail for debugging derived state.

## Product design and user experience

### Four primary screens

1. **Recap:** Main accounted-for-time summary; day/week/month/year selection with specific-period navigation; Visits Breakdown; Geography Breakdown; optional country, continent, and tag cards. A default-off Include travel time toggle changes the visit denominator and includes a Travel row. Edit layout lets users reorder, hide, add, and reset insight cards; period and travel controls remain above the insights.
2. **Visits:** Reverse-chronological stops with explicit Arrival and Departure labels. Unnamed/ambiguous visits have a warm alert treatment and a pending count on the tab. The latest supported stop has a distinct gray background and status. Missing departure updates remain visible as unresolved evidence.
3. **Map:** A dedicated interactive map sharing Recap's period, data selection, and travel setting. Saved places show time percentages, nearby pins cluster, groups drill down, coincident places remain selectable through member lists, and details show duration, percentage, and visit count. Overview controls restore the camera smoothly.
4. **Capture:** Capture enable/disable, permission and precision status, geography diagnostics/retry, saved-place management, matching radii, tag management, and an offline privacy policy/about view.

### Key interaction and domain decisions

- **Visit versus saved place:** A visit is one stay in time; a saved place is the reusable entity to which future detected visits may match. Renaming or changing a saved place must not rewrite arrival/departure evidence.
- **Suggested place names:** Nearby Apple Maps results are candidates, not automatic truth. Users can select a suggestion, choose an existing saved place, or enter a custom name. Search handles loading, unavailable results, and retry; up to ten nearby suggestions are shown.
- **Duplicate prevention:** Suggestions reuse an existing place by Apple identity or normalized name. A duplicate custom name offers an existing-location path rather than silently creating another place. This keeps one place's historical totals together.
- **Matching radius:** A saved-place circle controls assignment of Apple-detected visits; it is not the geofence that starts or stops a visit. Assigned visits load the existing radius and offer Save changes. New places use Save and assign. Saving a smaller radius preserves the current visit's explicit assignment.
- **Uncertainty-aware assignment:** A visit is confidently auto-assigned only if its accuracy disk is fully inside a single matching circle. Partial overlaps or multiple candidates are ambiguous and can be manually resolved.
- **Miscellaneous:** A reviewed category for incidental stops that do not deserve a permanent saved place. It clears the pending-name alert for that visit, combines duration in the recap, and creates no saved circle or future auto-match rule.
- **Saved-place tags:** Multiple labels such as Campus or Restaurant group places without losing the individual place breakdown. Tags apply to matched historical and future visits. Tag details show contributing places. There are no visit-specific tags. Because a place can have multiple tags, tag percentages may sum above 100%.
- **Ongoing time:** SwiftUI `TimelineView` refreshes displayed estimates every minute. Estimates are computed in memory and reconcile with a later Apple departure; this is not second-by-second background GPS polling.
- **Readable details:** Text percentages use a locale-aware formatter with two decimal places; map annotations keep whole percentages. Durations below one hour show minutes without a leading zero hours.
- **Native behavior and accessibility:** Semantic colors, Dynamic Type-aware map labels, accessibility labels/hints, and Reduce Motion-aware camera transitions. No claim of a comprehensive accessibility certification or audit.
- **Reviewability without personal data:** Sample day and Travel replay modes provide synthetic examples without writing to personal history. A separate crowded-map debug fixture was used for simulator verification and is excluded from Release.

### Product reasoning that can support interview stories

The design evolved through actual use rather than a static mockup: overnight stays exposed delayed accounting; train commutes exposed differences between visit and geography coverage; repeated station suggestions exposed duplicate entities; and campus/grouping requirements led to saved-place tags. Scope was deliberately constrained where evidence was insufficient: the app does not manufacture exact departure times, infer routes from matching city endpoints, or pretend a saved-place radius controls Apple's stop detector.

## Engineering challenges and solutions

### 1. Reconcile delayed callbacks with revised coordinates

**Situation:** An arrival near a train station and a later completed office callback could share an arrival timestamp while Apple revised the coordinate. Coordinate-based identity produced a stale open record plus a completed record, confusing chronology and totals.

**Action:** Match updates by known arrival timestamp, preserve stable visit identity and user assignment, accept refined coordinates/accuracy, invalidate stale geography when the point changes, and prevent a delayed arrival-only callback from erasing an existing departure. Canonicalization and an idempotent repair reconcile older duplicates while retaining originals and replaying completed raw observations.

**Verified result:** One inspected real-device archive changed from 13 active visits to 12 active visits plus one archived duplicate, preserving 10 saved places and all 35 raw observations. Regression tests include a 274 m coordinate correction. This does not recover an exact station-to-office boundary Apple never supplied.

**Resume angle:** Reconciliation of asynchronous updates; stable identity; backward-compatible data repair; preservation of user decisions.

### 2. Recover stationary geography without constant movement polling

**Situation:** Movement-triggered readings made geography totals look like travel-only time, omitting hours spent stationary at home or work. Waiting for a pause callback alone did not reliably establish stationary intervals.

**Action:** Keep the geography stream independent of visits and establish one dynamically monitored area from a fresh accurate anchor. A confirmed inside state starts a bounded estimate, which continues during quiet periods until exit, replacement, unknown state, failure, or disable. Active session identity prevents restarting the process from extending abandoned estimates. Resolved sample segments take precedence over area estimates; migration backfill fills only older uncovered intervals through a fixed cutoff.

**Configuration:** Normal sampling requests 100 m accuracy with a 250 m movement filter; Low Power Mode uses 1 km accuracy/filter. Automatic pauses and significant-change monitoring support resumption. Ordinary retained samples are spaced roughly one minute apart, with exceptions for new anchors. Fresh anchors require accuracy within 250 m; monitored radius is 200–500 m. Closely spaced same-session samples are interpolated only across gaps of at most 15 minutes, with midpoint label transitions. Same-city endpoints across a long gap do not establish the route.

**Verified result:** A physical-device test received an actual inside-state callback and opened a 200 m interval. Replaying that archive advanced estimated stationary geography by exactly 60 seconds when the window advanced one minute without a new reading. Battery savings and overnight capture completeness were not quantified.

**Resume angle:** Event-driven mobile systems, battery-conscious configuration, evidence precedence, restart-safe state handling, correctness under sparse observations.

### 3. Stop showing a departed location as the current stop

**Situation:** Apple could leave a cafe visit open after the person had returned home. A naive live counter would continue adding cafe time until a departure update arrived.

**Action:** Use independent, high-accuracy samples to disprove presence. Require a sample accuracy of at most 100 m and an uncertainty disk clearly outside `max(150 m, visit accuracy + 100 m)`. Stop current-stop highlighting and cap provisional duration at the last supporting reading before the first clear away reading, or arrival if none exists. Leave the raw departure field unresolved. Later return samples do not revive the stale stay; an eventual Apple departure overrides the estimate.

**Verified result:** Replaying a private device snapshot removed stale current-stop status and froze its estimate without changing the stored history. Tests cover overnight windows, invalid/noisy/future/undelivered fixes, no supporting reading, no resurrection on return, and delayed authoritative departure reconciliation.

**Resume angle:** Sensor uncertainty, confidence-based state transitions, separation of inferred presentation from source evidence.

### 4. Prevent duplicate saved places and preserve historical attribution

**Situation:** Repeated suggestions and renaming created multiple station/place entries, splitting what the user considered a single destination.

**Action:** Reuse Apple place identifiers and normalized names; normalization handles case, diacritics, character width, and whitespace. Reject duplicate custom creation. Consolidate older duplicates by choosing a canonical record, redirecting manual assignment IDs, merging tags, and retaining archived originals. Radius edits update the existing entity instead of creating another one.

**Verified result:** A device migration consolidated 11 saved circles into 8 active places plus 3 archived originals. All 12 active visit IDs/timestamps and 35 raw observations were unchanged, and assignment names were preserved. Repair tests verify idempotence and time preservation.

**Resume angle:** Entity resolution, referential integrity, migration safety, consistent identity across UI and analytics.

### 5. Build consistent travel, map, and tag analytics

**Situation:** Percentage totals became confusing when travel was displayed separately, missing time changed with presentation settings, or maps and text used different attribution paths. Overlapping tags add another denominator issue.

**Action:** Centralize period-clipped interval aggregation, separate inferred travel from genuine missing evidence, expose saved-place UUID totals for map pins, and reuse the same accounted-for denominator across map and detail views. Aggregate tags from unambiguously assigned saved places, once per normalized tag per time segment. Keep overlapping tag semantics explicit.

**Verified result:** Tests cover travel-toggle invariants, duplicate/overlap subtraction, midnight clipping, tag overlap, retrospective tag edits, ambiguity exclusions, and map/detail denominator agreement. Synthetic UI verification showed Campus 16 m / 100.00% and Studying 6 m / 37.50%; Campus detail split Library 10 m / 62.50% and E7 6 m / 37.50%.

**Resume angle:** Time-series aggregation, shared domain logic, analytics consistency, many-to-many categorization.

### 6. Fix MapKit framing and cluster navigation in SwiftUI

**Situation:** A map with several places could initially display one 2% annotation at continental scale. Fitting ran before SwiftUI had supplied final nonzero map dimensions. Cluster taps also failed to separate nearby places sufficiently.

**Action:** Bridge a custom `MKMapView` through `UIViewRepresentable`; use a native layout callback to refit after actual bounds settle, track geometry/size changes, and avoid resetting ordinary user pan/zoom. Refresh annotation identities, prevent cluster views from reclustering, fit selected group bounds, and provide member lists for overlapping coordinates. Animate later overview/focus transitions with native MapKit APIs and respect Reduce Motion.

**Verified result:** A five-place simulator fixture cold-launched with both 60% and 40% groups framed at Southern Ontario scale. Cluster drill-down separated an office from a nearby pair, and coincident places remained selectable through a list. Shared period and travel state were verified across Recap and Map.

**Resume angle:** Native framework interoperability, lifecycle/layout debugging, spatial UX, accessibility-aware animation.

### 7. Prepare and ship an externally approved iOS beta

**Situation:** A locally installed development app needed a reproducible, privacy-conscious path to other people's phones without shipping the owner's personal history.

**Action:** Separate Debug and Release identities, add an unsigned optimized Preflight scheme, implement an archive script and Python package validator, bundle a privacy manifest/offline policy, generate support/privacy materials, include an original icon and dSYM checks, and prepare reviewer/demo instructions. Archive, validate, and upload through Xcode/App Store Connect with the enrolled developer account.

**Verified result:** All 17 packaging checks passed for the fresh build; Apple validation and upload completed November 24; external TestFlight approval is visible in the owner's November 27 screenshot. No personal history is bundled. Prepared static support pages have not been publicly hosted, and Git-triggered distribution automation is not configured.

**Resume angle:** End-to-end mobile release ownership, validation tooling, privacy-aware packaging, beta distribution.

## Testing and validation

The shared `RecapCore` package compiles the same core source used by the iOS target. Tests use XCTest with deterministic dates, synthetic visits/samples, JSON round trips, and a stub geocoder. The suite grew from **8 initial tests to 52 tests** as features and real-world regressions were added. The verification log records a 52-test passing run on November 22. A fresh run while preparing this handoff on December 1, 2026 also passed all 52 tests with zero failures.

Coverage includes:

- Duplicate and delayed callbacks; coordinate refinement; stable identity and assignment retention.
- Interval union, overlap/conflict attribution, bounded travel, missing-time invariants, ongoing estimates, and midnight clipping.
- Historical periods, ISO week boundaries, leap years, and a 25-hour daylight-saving day.
- Geography session boundaries, accuracy filtering, unresolved/offline geography, historical cutover, monitored-area continuity, exit, unknown state, and restart conservatism.
- Legacy JSON decoding, repair idempotence, retention of original records, radius persistence, duplicate place consolidation, and normalized suggestions.
- Per-visit miscellaneous classification and saved-place tag persistence, retrospective application, overlap, removal, and exclusions.
- Layout serialization and map attribution/denominator agreement.

Simulator checks exercised maps, clustering, shared tab state, dark/light policy rendering, tag editing/detail navigation, and miscellaneous assignment. Physical-device checks exercised signed installs, actual location callbacks, monitored-area confirmation, and before/after history preservation. These are documented manual checks, not a claimed automated UI/E2E suite.

The Python archive validator checks **17 packaged-app properties**, including release identity/version, minimum OS, location permission text, background mode, icon/assets, privacy declarations, policy resource, dSYM presence, and exclusion of the debug fixture. These are packaging checks, not 17 extra unit tests or a substitute for Apple's validation.

## Resume evidence and story bank

### Safe quantified evidence

| Evidence | Appropriate phrasing and scope |
| --- | --- |
| 52 XCTest cases | “Validated shared domain logic with 52 XCTest cases covering reconciliation, interval accounting, migrations, and geographic estimates.” The December 1 run passed with zero failures. No coverage percentage is available. |
| Four app tabs | “Delivered a four-tab native iOS experience spanning analytics, visit review, interactive maps, and capture controls.” A scope fact, not an impact metric. |
| Four period grains | Day/week/month/year, with historical selection and calendar/DST tests. |
| 17 package checks | “Built archive validation tooling checking 17 release-packaging properties.” Do not call this a CI pipeline. |
| 13 to 12 active visits plus one archived duplicate | One inspected device migration, with raw evidence and saved places preserved. Do not extrapolate a global accuracy improvement. |
| 11 to 8 active saved places plus three archived originals | One verified consolidation, preserving visit timestamps and assignments. Not a measured retention or engagement improvement. |
| 60-second stationary replay growth | A deterministic validation of ongoing estimate continuity, not a GPS accuracy measurement. |
| External TestFlight approval | Shipped an approved beta build. No verified user count, downloads, public App Store release, or business outcome. |

### STAR story prompts

1. **Delayed-event reconciliation:** Start with the station/office duplication, explain why coordinates are not stable identity, describe arrival-keyed updates and archived repairs, and conclude with preserved records and regression tests.
2. **Stationary geography:** Explain why a movement-only approach undercounts a workday, describe monitored-area confirmation and session-safe estimates, and distinguish verified continuity from unmeasured battery impact.
3. **Spatial UI bug:** Explain why fitting a map before final layout hides valid data, describe the SwiftUI/UIKit bridge and refit guards, and show the five-place synthetic verification.
4. **Data integrity under iteration:** Describe backups, optional fields, repair versions, redirected IDs, and before/after device snapshots. Discuss why preserving user decisions and original evidence mattered.
5. **Product model evolution:** Explain visit versus place versus tag, why inferred travel and geography require separate semantics, and how a consistent denominator avoids misleading percentages.
6. **Beta release:** Explain platform configuration, archive validation, privacy resources, signing/upload, and external approval. Keep prepared hosting/automation separate from completed release work.

### Illustrative bullet directions for the resume AI

These examples are starting points; tailor length and terminology to the role and confirm the owner's personal contribution rather than copying all of them.

- Built and beta-released a SwiftUI iOS location analytics app using Core Location and MapKit, with historical time breakdowns, reusable saved places, tags, and interactive percentage maps.
- Implemented interval-based visit and travel accounting with delayed-event reconciliation and overlap handling, validated through 52 XCTest cases spanning calendar boundaries and backward-compatible data repair.
- Developed an independent geography timeline combining background location samples and monitored-area evidence to account for stationary time while preserving explicit gaps and restart boundaries.
- Integrated a custom MapKit view into SwiftUI to support clustered percentage annotations, group drill-down, and layout-aware camera fitting across shared date filters.
- Created iOS release tooling with 17 archive checks and privacy-aware packaging, supporting a signed build approved for external TestFlight testing.

For XYZ formatting, use an actual measured or categorical result: “preserved all inspected visit timestamps while consolidating duplicate saved places” or “reached external beta approval.” Do not fill an absent business-impact metric with an invented percentage.

## Claims to avoid and questions to ask

### Avoid unsupported claims

- “Tracks every location continuously,” “always runs after force-quit,” “exact real-time arrival/departure,” or “100% accurate city tracking.” iOS controls delivery, and estimates/gaps remain.
- Measured battery reduction, latency reduction, GPS precision improvement, conversion/retention gains, active users, scale, revenue, or uptime. None is established.
- Route reconstruction, turn-by-turn navigation, transport-mode classification, machine learning, custom GPS detection, or extraction of Apple's private historical location data.
- Backend, REST service, cloud sync, Firebase, AWS, SQL, Core Data, SwiftData, microservices, or custom server analytics. These are not in this implementation.
- Formal event sourcing, a fully layered MVVM framework, guaranteed linearithmic aggregation, or production-scale optimization without qualification.
- Automated CI/CD or automatic deployment on every Git push. Local scripts exist; Xcode Cloud/Fastlane automation was discussed, not configured.
- Public App Store launch, hosted support website, a populated external beta cohort, or completed broad battery/background reliability validation.
- “All personal data stays offline.” History is local to the developer's app, but Apple services receive coordinates/map requests, and TestFlight has its own usage/crash reporting.
- Learning or authorship claims the owner cannot substantiate. The work was AI-assisted; the owner should be able to explain any technical claim they use.

### Useful follow-up questions for the resume writer

1. Which parts can the owner confidently explain and demonstrate: SwiftUI state, reconciliation, interval arithmetic, MapKit bridging, testing, or release tooling?
2. What is the repository/demo link and the desired project date range on the resume?
3. Have any external testers actually installed the app since approval? If so, what evidence supports a count or feedback outcome?
4. Have subsequent battery, overnight, offline, or commute trials produced reproducible results worth quantifying?
5. Which role is targeted: iOS/mobile, general SWE, data-oriented application work, or testing/reliability? Choose the two or three strongest relevant accomplishments.

## Source map

| Repository source | Facts supported |
| --- | --- |
| `LocationRecap/Core/Models.swift` | Domain types; matching and distance calculations; reconciliation; periods; visit/travel aggregation; geography timeline; repairs; place naming/radius logic; tags; pending counts; layout model; synthetic replay. |
| `LocationRecap/App/Store.swift` | Main-actor observable store; local persistence/backups; authorization; separate location managers; monitored-area lifecycle; sampling; geocoding/cache/pacing; nearby-place search. |
| `LocationRecap/App/LocationRecapApp.swift` | App lifecycle, four tabs, shared selection state, Recap, period/layout controls, Visits/details, saved-place editing, miscellaneous assignment, tags, and percentage/duration formatting. |
| `LocationRecap/App/PlacesMap.swift` | Map screen, shared aggregation, percentage items, UIKit/MapKit bridge, annotations/clusters, camera fitting, and Reduce Motion behavior. |
| `LocationRecap/App/PrivacyPolicyView.swift` | Offline policy rendering. |
| `LocationRecap/Resources/PrivacyPolicy.json`, `PrivacyInfo.xcprivacy` | Policy content and manifest declarations. |
| `Package.swift`, `Tests/RecapCoreTests/RecapCoreTests.swift` | Shared core target, no external package dependencies, XCTest cases and assertions. |
| `LocationRecap.xcodeproj/project.pbxproj`, shared schemes, `App/Info.plist` | Deployment/language settings, build configurations, identities, background capability, and signing setup. |
| `scripts/archive-testflight.sh`, `scripts/validate-release.py` | Local archive orchestration and actual package checks. |
| `scripts/render-release-pages.py`, `scripts/render-app-icon.swift`, `Design/AppIcon.svg` | Support-page and icon tooling/assets. |
| `VERIFICATION.md` | Dated test, simulator, device, migration-preservation, and release observations with limitations. |
| `release/START_HERE.md`, `release/VALIDATION.md` | Release preparation and November 24 upload evidence. Some status paragraphs are historical; external approval was confirmed later by the owner's November 27 screenshot. |

Personal coordinates, device exports, signing credentials, and contact information are deliberately excluded from this handoff. Synthetic names/examples and aggregate migration counts are sufficient to explain the engineering work.

## Verification performed for this handoff

On December 1, 2026, the source files listed above, package/build configuration, release scripts, and verification records were reviewed. A fresh run completed **52 XCTest cases with zero failures** using temporary writable caches:

```sh
CLANG_MODULE_CACHE_PATH=/private/tmp/location-recap-resume-clang-cache \
SWIFTPM_MODULECACHE_OVERRIDE=/private/tmp/location-recap-resume-swift-cache \
swift test --disable-sandbox \
  --cache-path /private/tmp/location-recap-resume-spm-cache \
  --scratch-path /private/tmp/location-recap-resume-tests
```

No application behavior or personal history was changed to create this document. No new device/battery trial, beta invitation, deployment, or release was performed.
