import XCTest
@testable import RecapCore
final class RecapCoreTests: XCTestCase {
    let start = ISO8601DateFormatter().date(from: "2026-11-01T00:00:00Z")!
    func testCustomPlaceUsesConfirmedCentreWithoutMovingDetectedVisit() throws {
        let visit = Visit(latitude: 43, longitude: -80, accuracy: 20, arrival: start, departure: start.addingTimeInterval(3600), geography: Geography(city: "Waterloo", region: "ON", country: "Canada"))
        var visits = [visit], places: [SavedPlace] = []
        let circle = PlaceCircle(latitude: 43.001, longitude: -80.002, radius: 75)
        guard case .saved(let id) = PlaceNaming.saveCustom(name: "Home", visitID: visit.id, radius: 150, circle: circle, visits: &visits, places: &places) else { return XCTFail("Expected saved Home") }
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(PlaceCircle(places[0]), circle)
        XCTAssertEqual(visits[0].manualPlaceID, id)
        XCTAssertEqual(visits[0].latitude, visit.latitude)
        XCTAssertEqual(visits[0].longitude, visit.longitude)
        XCTAssertEqual(visits[0].arrival, visit.arrival)
        XCTAssertEqual(visits[0].departure, visit.departure)
        XCTAssertEqual(visits[0].geography, visit.geography)
    }
    func testEditingCentrePreservesPlaceIdentityMetadataAndPreviouslyMatchedVisits() {
        let place = SavedPlace(name: "Home", latitude: 43, longitude: -80, radius: 150, applePlaceID: "apple-home", tags: ["Family"], isHome: true)
        let automatic = Visit(latitude: 43, longitude: -80, accuracy: 5, arrival: start)
        var explicit = automatic; explicit.id = UUID(); explicit.manualPlaceID = place.id
        var unrelated = automatic; unrelated.id = UUID(); unrelated.latitude = 44
        var visits = [automatic, explicit, unrelated], places = [place]
        let circle = PlaceCircle(latitude: 43.01, longitude: -80.01, radius: 50)
        XCTAssertTrue(PlaceNaming.saveCircle(circle, placeID: place.id, visits: &visits, places: &places))
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(places[0].id, place.id)
        XCTAssertEqual(places[0].name, place.name)
        XCTAssertEqual(places[0].tags, place.tags)
        XCTAssertEqual(places[0].applePlaceID, place.applePlaceID)
        XCTAssertEqual(places[0].isHome, true)
        XCTAssertEqual(PlaceCircle(places[0]), circle)
        XCTAssertEqual(Matching.place(visits[0], in: places), .assigned(place.id))
        XCTAssertEqual(Matching.place(visits[1], in: places), .assigned(place.id))
        XCTAssertNil(visits[2].manualPlaceID)
        XCTAssertEqual(visits[0].latitude, automatic.latitude)
        XCTAssertEqual(visits[0].longitude, automatic.longitude)
        let future = Visit(latitude: circle.latitude, longitude: circle.longitude, accuracy: 5, arrival: start.addingTimeInterval(86400))
        XCTAssertEqual(Matching.place(future, in: places), .assigned(place.id))
        XCTAssertEqual(PlaceCircle(places[0]), circle)
    }
    func testInvalidCircleEditIsAtomic() throws {
        let place = SavedPlace(name: "Place", latitude: 43, longitude: -80, radius: 150)
        var visits = [Visit(latitude: 43, longitude: -80, accuracy: 5, arrival: start)], places = [place]
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let beforeVisits = try encoder.encode(visits), beforePlaces = try encoder.encode(places)
        for circle in [PlaceCircle(latitude: .nan, longitude: 0, radius: 150), PlaceCircle(latitude: 91, longitude: 0, radius: 150), PlaceCircle(latitude: 0, longitude: .infinity, radius: 150), PlaceCircle(latitude: 0, longitude: 181, radius: 150), PlaceCircle(latitude: 0, longitude: 0, radius: 24)] {
            XCTAssertFalse(PlaceNaming.saveCircle(circle, placeID: place.id, visits: &visits, places: &places))
        }
        XCTAssertEqual(try encoder.encode(visits), beforeVisits)
        XCTAssertEqual(try encoder.encode(places), beforePlaces)
    }
    func testNewSuggestedPlaceUsesConfirmedCentreButReuseKeepsSavedCircle() {
        var visits = [Visit(latitude: 43, longitude: -80, accuracy: 5, arrival: start)], places: [SavedPlace] = []
        let suggestion = PlaceSuggestion(name: "Station", address: "Station", latitude: 43.001, longitude: -80.001, distance: 100, applePlaceID: "station")
        let chosen = PlaceCircle(latitude: 43.002, longitude: -80.002, radius: 125)
        XCTAssertTrue(PlaceSuggestions.confirm(suggestion, visitID: visits[0].id, radius: 150, circle: chosen, visits: &visits, places: &places))
        let id = places[0].id
        XCTAssertEqual(PlaceCircle(places[0]), chosen)
        let another = Visit(latitude: 43.1, longitude: -80.1, accuracy: 5, arrival: start.addingTimeInterval(86400))
        visits.append(another)
        XCTAssertTrue(PlaceSuggestions.confirm(suggestion, visitID: another.id, radius: 500, circle: PlaceCircle(latitude: 44, longitude: -79, radius: 500), visits: &visits, places: &places))
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(places[0].id, id)
        XCTAssertEqual(PlaceCircle(places[0]), chosen)
        XCTAssertEqual(visits.last?.manualPlaceID, id)
    }
    func testHomeConfirmationUsesChosenCircleAndLaterAssignmentsKeepItStable() {
        let visit = Visit(latitude: 43, longitude: -80, accuracy: 5, arrival: start)
        var archive = Archive(visits: [visit])
        let chosen = PlaceCircle(latitude: 43.001, longitude: -80.001, radius: 100)
        XCTAssertTrue(HomePlace.assign(visitID: visit.id, circle: chosen, in: &archive))
        let id = archive.places[0].id
        XCTAssertEqual(PlaceCircle(archive.places[0]), chosen)
        var later = visit; later.id = UUID(); later.latitude = 43.002
        archive.visits.append(later)
        XCTAssertTrue(HomePlace.assign(visitID: later.id, circle: PlaceCircle(latitude: 44, longitude: -79, radius: 900), in: &archive))
        XCTAssertEqual(archive.places.count, 1)
        XCTAssertEqual(archive.places[0].id, id)
        XCTAssertEqual(PlaceCircle(archive.places[0]), chosen)
        XCTAssertEqual(archive.visits.last?.manualPlaceID, id)
    }
    func testHomeMigrationPreservesPlaceAndVisitIdentity() throws {
        var a = Archive()
        let home = SavedPlace(name: " HOME ", latitude: 43, longitude: -80, radius: 250, tags: ["Family"])
        let v = Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, manualPlaceID: home.id)
        a.places = [home]; a.visits = [v]
        HomePlace.migrate(&a)
        XCTAssertEqual(HomePlace.current(in: a.places)?.id, home.id)
        XCTAssertEqual(a.places[0].radius, 250)
        XCTAssertEqual(a.places[0].tags, ["Family"])
        XCTAssertEqual(a.visits[0].manualPlaceID, home.id)
        let decoded = try JSONDecoder().decode(Archive.self, from: JSONEncoder().encode(a))
        XCTAssertTrue(decoded.places[0].isHome == true)
    }
    func testUnsetHomeDoesNotCreateFakePlaceAndAssignCreatesOnce() {
        var a = Archive(); HomePlace.migrate(&a)
        XCTAssertTrue(a.places.isEmpty)
        let v = Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start)
        a.visits = [v]
        XCTAssertTrue(HomePlace.assign(visitID: v.id, in: &a))
        let id = a.places[0].id
        XCTAssertTrue(HomePlace.assign(visitID: v.id, in: &a))
        XCTAssertEqual(a.places.count, 1)
        XCTAssertEqual(a.visits[0].manualPlaceID, id)
        XCTAssertTrue(a.places[0].isHome == true)
    }
    func testHomeUsesExistingPlaceWithoutLosingCircleOrTags() {
        var a = Archive()
        let p = SavedPlace(name: "My apartment", latitude: 43, longitude: -80, radius: 300, tags: ["Personal"])
        a.places = [p]
        let v = Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, manualPlaceID: p.id)
        a.visits = [v]
        XCTAssertTrue(HomePlace.assign(visitID: v.id, in: &a))
        XCTAssertEqual(a.places.count, 1)
        XCTAssertEqual(a.places[0].id, p.id)
        XCTAssertEqual(a.places[0].name, p.name)
        XCTAssertEqual(a.places[0].tags, p.tags)
    }
    func testHomeSuggestionNeedsThreeNightsAndRejectsDaytimeOnly() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let nights = (0..<3).map { day in Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(Double(day) * 86400), departure: start.addingTimeInterval(Double(day) * 86400 + 7 * 3600)) }
        let now = start.addingTimeInterval(4 * 86400)
        XCTAssertNil(HomePlace.suggestion(visits: Array(nights.prefix(2)), places: [], now: now, calendar: cal))
        XCTAssertNotNil(HomePlace.suggestion(visits: nights, places: [], now: now, calendar: cal))
        let work = nights.map { v -> Visit in var v = v; v.arrival = v.arrival?.addingTimeInterval(9 * 3600); v.departure = v.departure?.addingTimeInterval(9 * 3600); return v }
        XCTAssertNil(HomePlace.suggestion(visits: work, places: [], now: now, calendar: cal))
        XCTAssertNil(HomePlace.suggestion(visits: nights, places: [SavedPlace(name: "Home", latitude: 43, longitude: -80, radius: 150, isHome: true)], now: now, calendar: cal))
    }
    func testHomeSuggestionRejectsCompetingLocationsAndRepeatedCallbacks() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let nights = (0..<3).map { day in Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(Double(day) * 86400), departure: start.addingTimeInterval(Double(day) * 86400 + 7 * 3600)) }
        let rival = nights.map { v -> Visit in var v = v; v.latitude = 44; return v }
        let now = start.addingTimeInterval(4 * 86400)
        XCTAssertNil(HomePlace.suggestion(visits: nights + rival, places: [], now: now, calendar: cal))
        XCTAssertNil(HomePlace.suggestion(visits: Array(repeating: nights[0], count: 4), places: [], now: now, calendar: cal))
    }
    func testVisitNotificationsDoNotRepeatForDepartureOrHistory() {
        let v = Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start)
        XCTAssertEqual(VisitAlerts.newVisitIDs(before: [], after: [v], notified: []), [v.id])
        var completed = v; completed.departure = start.addingTimeInterval(3600)
        XCTAssertTrue(VisitAlerts.newVisitIDs(before: [v], after: [completed], notified: []).isEmpty)
        XCTAssertTrue(VisitAlerts.newVisitIDs(before: [], after: [v], notified: [v.id]).isEmpty)
        let unknown = Visit(latitude: 43, longitude: -80, accuracy: 10)
        XCTAssertTrue(VisitAlerts.newVisitIDs(before: [], after: [unknown], notified: []).isEmpty)
    }
    func testNotificationsOnlyForPendingVisitsNotSavedPlacesOrResolvedChoices() {
        let home = SavedPlace(name: "Home", latitude: 43, longitude: -80, radius: 150, isHome: true)
        let store = SavedPlace(name: "Store", latitude: 44, longitude: -80, radius: 150)
        let returningHome = Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start)
        let returningStore = Visit(latitude: 44, longitude: -80, accuracy: 10, arrival: start)
        let pending = Visit(latitude: 45, longitude: -80, accuracy: 10, arrival: start)
        var miscellaneous = pending; miscellaneous.id = UUID(); miscellaneous.isMiscellaneous = true
        var dismissed = pending; dismissed.id = UUID(); dismissed.manualUnassigned = true
        let result = VisitAlerts.newVisitIDs(before: [], after: [returningHome, returningStore, pending, miscellaneous, dismissed], notified: [], places: [home, store])
        XCTAssertEqual(result, [pending.id])
        var explicitlyAssigned = pending; explicitlyAssigned.manualPlaceID = store.id
        XCTAssertTrue(VisitAlerts.newVisitIDs(before: [], after: [explicitlyAssigned], notified: [], places: [home, store]).isEmpty)
        let overlapping = SavedPlace(name: "Neighbor", latitude: 43, longitude: -80, radius: 150)
        XCTAssertEqual(VisitAlerts.newVisitIDs(before: [], after: [returningHome], notified: [], places: [home, overlapping]), [returningHome.id])
    }
    func testCustomHomeGetsRoleAndReusesExistingHomeRole() {
        var visits = [Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start)]
        var places: [SavedPlace] = []
        _ = PlaceNaming.saveCustom(name: "Home", visitID: visits[0].id, radius: 150, visits: &visits, places: &places)
        XCTAssertTrue(places[0].isHome == true)
        places[0].name = "Apartment"
        let result = PlaceNaming.saveCustom(name: "home", visitID: visits[0].id, radius: 150, visits: &visits, places: &places)
        if case .duplicate(let id) = result { XCTAssertEqual(id, places[0].id) } else { XCTFail("Home role should be reused") }
        XCTAssertEqual(places.count, 1)
    }
    func testReplayWaitsForFullscreenTransitionAndStableDrawableSize() {
        var gate = PathReplayLayoutGate()
        gate.restart(at: 10)
        gate.observe(width: 393, height: 429, at: 10)
        XCTAssertFalse(gate.ready(at: 10.4))
        gate.observe(width: 393, height: 700, at: 10.45)
        XCTAssertFalse(gate.ready(at: 10.56))
        XCTAssertTrue(gate.ready(at: 10.61))
        gate.observe(width: 393, height: 800, at: 11)
        XCTAssertFalse(gate.ready(at: 11.1))
        XCTAssertTrue(gate.ready(at: 11.2))
        gate.restart(at: 12)
        XCTAssertFalse(gate.ready(at: 12.3))
        XCTAssertTrue(gate.ready(at: 12.6))
    }
    func testReplayLayoutGateRejectsEmptyOrInvalidViewport() {
        var gate = PathReplayLayoutGate()
        XCTAssertFalse(gate.ready(at: 10))
        gate.observe(width: .nan, height: 500, at: 10)
        XCTAssertFalse(gate.ready(at: 11))
        gate.observe(width: 393, height: 0, at: 11)
        XCTAssertFalse(gate.ready(at: 12))
    }
    func testExplicitFreeCameraTogglePreservesPlaybackProgressAndZoom() {
        var camera = PathReplayCameraControl()
        var clock = PathReplayClock()
        _ = clock.tick(at: 10, speed: 1)
        XCTAssertEqual(clock.tick(at: 12, speed: 1), 2)
        camera.toggleFollowing(observedDistance: 800, cinematicDistance: 800)
        XCTAssertFalse(camera.follows)
        // A new segment does not reset this independent camera state.
        clock.nextPhase()
        XCTAssertFalse(camera.follows)
        _ = clock.tick(at: 15, speed: 1)
        XCTAssertEqual(clock.tick(at: 17, speed: 1), 5)
        camera.toggleFollowing(observedDistance: 4000, cinematicDistance: 1000)
        XCTAssertTrue(camera.follows)
        XCTAssertEqual(camera.zoomScale, 4)
        XCTAssertEqual(clock.elapsed, 5)
    }
    func testReplayCameraZoomAndBrowsingDoNotChangePlaybackClock() {
        var camera = PathReplayCameraControl()
        var clock = PathReplayClock()
        _ = clock.tick(at: 10, speed: 2)
        _ = clock.tick(at: 12, speed: 2)
        camera.adjustZoom(observedDistance: 2500, cinematicDistance: 500)
        XCTAssertTrue(camera.follows)
        XCTAssertEqual(camera.zoomScale, 5)
        camera.browse()
        XCTAssertFalse(camera.follows)
        XCTAssertEqual(clock.tick(at: 13, speed: 2), 6)
        camera.follow(observedDistance: 4000, cinematicDistance: 1000)
        XCTAssertTrue(camera.follows)
        XCTAssertEqual(camera.zoomScale, 4)
        XCTAssertEqual(clock.tick(at: 14, speed: 2), 8)
    }
    func testReplayCameraRejectsInvalidZoomAndBoundsScale() {
        var camera = PathReplayCameraControl()
        camera.adjustZoom(observedDistance: .nan, cinematicDistance: 500)
        camera.adjustZoom(observedDistance: 200, cinematicDistance: 0)
        XCTAssertEqual(camera.zoomScale, 1)
        camera.adjustZoom(observedDistance: 1, cinematicDistance: 1000)
        XCTAssertEqual(camera.zoomScale, 0.05)
        camera.adjustZoom(observedDistance: 2_000_000, cinematicDistance: 1)
        XCTAssertEqual(camera.zoomScale, 1000)
        camera.browse()
        camera.follow(observedDistance: .infinity, cinematicDistance: 500)
        XCTAssertTrue(camera.follows)
        XCTAssertEqual(camera.zoomScale, 1000)
    }
    func testReplayClockPreservesProgressWhilePausedAndChangesSpeedInPlace() {
        var clock = PathReplayClock()
        XCTAssertEqual(clock.tick(at: 100, speed: 1), 0)
        XCTAssertEqual(clock.tick(at: 102, speed: 1), 2)
        clock.pause()
        XCTAssertEqual(clock.tick(at: 1000, speed: 1), 2, "Resume cannot count paused wall time")
        XCTAssertEqual(clock.tick(at: 1001, speed: 3), 5)
        XCTAssertEqual(clock.tick(at: 1002, speed: 5), 10)
        XCTAssertEqual(clock.tick(at: 1003, speed: 99), 15)
        XCTAssertEqual(clock.tick(at: 1004, speed: 0), 16)
        XCTAssertEqual(clock.tick(at: 1003, speed: 5), 16)
        XCTAssertEqual(clock.tick(at: 1005, speed: 1), 17)
        clock.nextPhase()
        XCTAssertEqual(clock.elapsed, 0)
        XCTAssertEqual(clock.tick(at: 1006, speed: 1), 1)
        clock.pause()
        XCTAssertEqual(clock.tick(at: 2000, speed: 5), 1)
    }
    func testReplayZoomRunsWithDepartureAndArrivalAndAcceleratesItsRate() {
        func zoom(_ p: Double) -> Double { PathReplayGeometry.cameraDistance(progress: p, close: 500, departure: 2000, arrival: 3000) }
        XCTAssertEqual(zoom(0), 2000, accuracy: 0.000001)
        XCTAssertEqual(zoom(0.3), 500, accuracy: 0.000001)
        XCTAssertEqual(zoom(0.5), 500, accuracy: 0.000001)
        XCTAssertEqual(zoom(0.7), 500, accuracy: 0.000001)
        XCTAssertEqual(zoom(1), 3000, accuracy: 0.000001)
        XCTAssertEqual(zoom(-1), zoom(0))
        XCTAssertEqual(zoom(2), zoom(1))
        let earlyDeparture = log(zoom(0.01)) - log(zoom(0.02))
        let lateDeparture = log(zoom(0.25)) - log(zoom(0.26))
        XCTAssertGreaterThan(lateDeparture, earlyDeparture * 10)
        let earlyArrival = log(zoom(0.72)) - log(zoom(0.71))
        let lateArrival = log(zoom(0.96)) - log(zoom(0.95))
        XCTAssertGreaterThan(lateArrival, earlyArrival * 10)
        XCTAssertLessThan(zoom(0.2), zoom(0.1))
        XCTAssertGreaterThan(zoom(0.9), zoom(0.8))
    }
    func testReplayZoomSettlesWithoutVelocityJumpsAtBoundaries() {
        func value(_ p: Double) -> Double { log(PathReplayGeometry.cameraDistance(progress: p, close: 500, departure: 2000, arrival: 3000)) }
        let h = 0.00001
        XCTAssertLessThan(abs(value(0.3) - value(0.3 - h)) / h, 0.02)
        XCTAssertLessThan(abs(value(1) - value(1 - h)) / h, 0.02)
        for boundary in [0.255, 0.955] {
            let left = (value(boundary) - value(boundary - h)) / h
            let right = (value(boundary + h) - value(boundary)) / h
            XCTAssertEqual(left, right, accuracy: 0.02)
        }
        let outgoing = (0...30).map { value(Double($0) / 100) }
        let incoming = (70...100).map { value(Double($0) / 100) }
        XCTAssertEqual(outgoing, outgoing.sorted(by: >))
        XCTAssertEqual(incoming, incoming.sorted())
    }
    func testReplayEasingAcceleratesAndDeceleratesAtStops() {
        XCTAssertEqual(PathReplayGeometry.eased(-1), 0)
        XCTAssertEqual(PathReplayGeometry.eased(2), 1)
        XCTAssertEqual(PathReplayGeometry.eased(0.5), 0.5, accuracy: 0.0001)
        let startStep = PathReplayGeometry.eased(0.01) - PathReplayGeometry.eased(0)
        let middleStep = PathReplayGeometry.eased(0.51) - PathReplayGeometry.eased(0.5)
        let endStep = PathReplayGeometry.eased(1) - PathReplayGeometry.eased(0.99)
        XCTAssertLessThan(startStep, middleStep / 20)
        XCTAssertEqual(startStep, endStep, accuracy: 0.000001)
        let steps = (0...100).map { PathReplayGeometry.eased(Double($0) / 100) }
        XCTAssertEqual(steps, steps.sorted())
    }
    func testReplayInterpolatesByDistanceAndPreservesRecordedEndpoints() throws {
        let session = UUID()
        func point(_ longitude: Double) -> GeographySample {
            GeographySample(timestamp: start, received: start, latitude: 0, longitude: longitude, accuracy: 10, session: session)
        }
        let geometry = PathReplayGeometry(samples: [point(0), point(0.001), point(0.01)])
        XCTAssertEqual(try XCTUnwrap(geometry.position(progress: 0.5)).longitude, 0.005, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(geometry.position(progress: -1)).longitude, 0)
        XCTAssertEqual(try XCTUnwrap(geometry.position(progress: 2)).longitude, 0.01, accuracy: 0.000000001)
        XCTAssertEqual(try XCTUnwrap(geometry.position(progress: 0.5)).bearing, 90, accuracy: 0.000001)
        XCTAssertGreaterThanOrEqual(geometry.duration, 6)
        XCTAssertLessThanOrEqual(geometry.duration, 30)
    }
    func testReplayHandlesDateLineAndDegenerateSegments() throws {
        let session = UUID()
        func point(_ longitude: Double) -> GeographySample {
            GeographySample(timestamp: start, received: start, latitude: 0, longitude: longitude, accuracy: 10, session: session)
        }
        let geometry = PathReplayGeometry(samples: [point(179.9995), point(-179.9995)])
        XCTAssertGreaterThan(abs(try XCTUnwrap(geometry.position(progress: 0.5)).longitude), 179.999)
        XCTAssertLessThan(geometry.distance, 120)
        XCTAssertNil(PathReplayGeometry(samples: []).position(progress: 0.5))
        XCTAssertNil(PathReplayGeometry(samples: [point(0)]).position(progress: 0.5))
        XCTAssertNil(PathReplayGeometry(samples: [point(0), point(0)]).position(progress: 0.5))
        let repeated = PathReplayGeometry(samples: [point(0), point(0), point(0.001), point(0.001)])
        XCTAssertEqual(try XCTUnwrap(repeated.position(progress: 1)).longitude, 0.001, accuracy: 0.000001)
    }
    func testTripCarouselCyclesThroughAllTripsAndWraps() {
        let ids = ["outbound", "return"]
        XCTAssertEqual(TravelPath.cycledSelection(nil, ids: ids, step: 1), "outbound")
        XCTAssertEqual(TravelPath.cycledSelection("outbound", ids: ids, step: 1), "return")
        XCTAssertNil(TravelPath.cycledSelection("return", ids: ids, step: 1))
        XCTAssertEqual(TravelPath.cycledSelection(nil, ids: ids, step: -1), "return")
        XCTAssertNil(TravelPath.cycledSelection("outbound", ids: ids, step: -1))
        XCTAssertNil(TravelPath.cycledSelection(nil, ids: [], step: 1))
        XCTAssertNil(TravelPath.cycledSelection("removed", ids: [], step: -1))
        XCTAssertEqual(TravelPath.cycledSelection("removed", ids: ids, step: 1), "outbound")
    }
    func testRouteTapDistanceUsesSegmentRatherThanInfiniteLine() {
        XCTAssertEqual(TravelPath.screenDistance(x: 50, y: 12, ax: 0, ay: 0, bx: 100, by: 0), 12, accuracy: 0.001)
        XCTAssertEqual(TravelPath.screenDistance(x: -3, y: 4, ax: 0, ay: 0, bx: 100, by: 0), 5, accuracy: 0.001)
        XCTAssertEqual(TravelPath.screenDistance(x: 103, y: 4, ax: 0, ay: 0, bx: 100, by: 0), 5, accuracy: 0.001)
        XCTAssertEqual(TravelPath.screenDistance(x: 3, y: 4, ax: 0, ay: 0, bx: 0, by: 0), 5, accuracy: 0.001)
        XCTAssertEqual(TravelPath.screenDistance(x: 20, y: 20, ax: 0, ay: 0, bx: 40, by: 40), 0, accuracy: 0.001)
    }
    func testRouteCaptureBacksOffAndResumesOnMovement() {
        var policy = RouteCapturePolicy()
        let session = UUID()
        func fix(_ second: Double, latitude: Double = 43, accuracy: Double = 10) -> GeographySample {
            GeographySample(timestamp: start.addingTimeInterval(second), received: start.addingTimeInterval(second), latitude: latitude, longitude: -80, accuracy: accuracy, session: session)
        }
        XCTAssertTrue(policy.moving)
        policy.observe(fix(0), speed: 0)
        policy.observe(fix(119), speed: 0)
        XCTAssertTrue(policy.moving)
        policy.observe(fix(120), speed: 0)
        XCTAssertFalse(policy.moving)
        policy.observe(fix(121), speed: 1.2)
        XCTAssertTrue(policy.moving)
        policy.observe(fix(130), speed: 0)
        policy.observe(fix(251), speed: 0)
        XCTAssertFalse(policy.moving)
        policy.observe(fix(252, latitude: 43.002), speed: -1)
        XCTAssertTrue(policy.moving)
        policy.reset()
        policy.observe(fix(0, accuracy: 80), speed: 0)
        policy.observe(fix(120, accuracy: 80), speed: 0)
        XCTAssertFalse(policy.moving, "Indoor readings can establish a stationary backoff without being drawn")
        policy.observe(fix(121, accuracy: 1000), speed: 10)
        XCTAssertFalse(policy.moving)
    }
    func testPoorSignalBackoffIsSeparateFromStationaryAndRecovers() {
        var policy = RouteCapturePolicy()
        let session = UUID()
        func fix(_ second: Double, accuracy: Double) -> GeographySample {
            GeographySample(timestamp: start.addingTimeInterval(second), received: start.addingTimeInterval(second), latitude: 43, longitude: -80, accuracy: accuracy, session: session)
        }
        policy.observe(fix(0, accuracy: 500), speed: -1)
        policy.observe(fix(119, accuracy: 500), speed: -1)
        XCTAssertTrue(policy.moving)
        policy.observe(fix(120, accuracy: 500), speed: -1)
        XCTAssertFalse(policy.moving)
        XCTAssertTrue(policy.poorSignal)
        policy.observe(fix(100, accuracy: 10), speed: 2)
        XCTAssertTrue(policy.poorSignal, "Out-of-order fixes must not revive capture")
        policy.observe(fix(121, accuracy: 80), speed: 2)
        XCTAssertTrue(policy.poorSignal)
        policy.observe(fix(122, accuracy: 10), speed: 2)
        XCTAssertTrue(policy.moving)
        XCTAssertFalse(policy.poorSignal)
        policy.signalUnavailable()
        XCTAssertTrue(policy.poorSignal)
        policy.reset()
        XCTAssertTrue(policy.moving)
        XCTAssertFalse(policy.poorSignal)
    }
    func testRouteRetentionRejectsNoiseDuplicateFixesAndImpossibleJumps() {
        let session = UUID()
        let first = GeographySample(timestamp: start, received: start, latitude: 43, longitude: -80, accuracy: 10, session: session)
        var next = first
        XCTAssertTrue(RouteCapturePolicy.shouldKeep(first, after: nil))
        XCTAssertFalse(RouteCapturePolicy.shouldKeep(next, after: first))
        next.timestamp = start.addingTimeInterval(2)
        XCTAssertFalse(RouteCapturePolicy.shouldKeep(next, after: first))
        next.latitude += 0.0001
        XCTAssertTrue(RouteCapturePolicy.shouldKeep(next, after: first))
        next.longitude = 80
        XCTAssertFalse(RouteCapturePolicy.shouldKeep(next, after: first))
        next = first; next.timestamp = start.addingTimeInterval(10)
        XCTAssertTrue(RouteCapturePolicy.shouldKeep(next, after: first))
        next.accuracy = 100
        XCTAssertFalse(RouteCapturePolicy.shouldKeep(next, after: nil))
        next.accuracy = 10; next.latitude = .nan
        XCTAssertFalse(RouteCapturePolicy.shouldKeep(next, after: nil))
    }
    func testPreciseRoutesKeepDenseTraceAndBreakSparseChords() {
        let session = UUID()
        let visits = [Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, departure: start.addingTimeInterval(10)),
                      Visit(latitude: 43.1, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(600))]
        let times = [10.0, 15, 20, 60, 65]
        var samples = times.map { time in GeographySample(timestamp: start.addingTimeInterval(time), received: start.addingTimeInterval(time), latitude: 43 + time / 100_000, longitude: -80, accuracy: 10, session: session) }
        let window = DateInterval(start: start, duration: 600)
        XCTAssertEqual(TravelPath.segments(visits: visits, samples: samples, window: window, precise: true).map(\.count), [3, 2])
        samples[3].accuracy = 80
        XCTAssertEqual(TravelPath.segments(visits: visits, samples: samples, window: window, precise: true).map(\.count), [3])
        samples[3].accuracy = 10; samples[3].latitude = 43.004
        // Plausible vehicle speed alone cannot justify a 400 m straight chord.
        samples[4].latitude = 43.008
        XCTAssertEqual(TravelPath.segments(visits: visits, samples: samples, window: window, precise: true).map(\.count), [3])
    }
    func testTripsDistinguishOutboundAndReturnEvenWithoutReliableReadings() {
        let home = SavedPlace(name: "Home", latitude: 43, longitude: -80, radius: 150)
        let work = SavedPlace(name: "Work", latitude: 43.1, longitude: -80, radius: 150)
        let visits = [Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, departure: start.addingTimeInterval(600), manualPlaceID: home.id),
                      Visit(latitude: 43.1, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(1200), departure: start.addingTimeInterval(3600), manualPlaceID: work.id),
                      Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(4200), manualPlaceID: home.id)]
        let trips = TravelPath.trips(visits: visits, places: [home, work], samples: [], window: DateInterval(start: start, duration: 7200))
        XCTAssertEqual(trips.map(\.title), ["Home → Work", "Work → Home"])
        XCTAssertEqual(trips.map(\.ordinal), [0, 1])
        XCTAssertEqual(Set(trips.map(\.id)).count, 2)
        XCTAssertTrue(trips.allSatisfy { $0.segments.isEmpty })
        XCTAssertEqual(trips.map { $0.interval.duration }, [600, 600])
    }
    func testRouteFilesAppendReloadAndRecoverInterruptedRecord() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = UUID()
        let first = GeographySample(timestamp: start, received: start, latitude: 43, longitude: -80, accuracy: 10, session: session)
        var second = first; second.id = UUID(); second.timestamp = start.addingTimeInterval(5)
        try LocalRouteFiles.append([first], at: directory)
        let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd(); try handle.write(contentsOf: Data("{incomplete".utf8)); try handle.close()
        try LocalRouteFiles.append([second], at: directory)
        let loaded = try LocalRouteFiles.load(at: directory)
        XCTAssertEqual(loaded.map(\.id), [first.id, second.id])
        var nextDay = first; nextDay.id = UUID(); nextDay.timestamp = start.addingTimeInterval(86400)
        try LocalRouteFiles.append([nextDay], at: directory)
        XCTAssertEqual(try LocalRouteFiles.load(at: directory).count, 3)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).count, 2)
    }
    func testTravelPathUsesOnlyBoundedTravelAndClipsPeriod() {
        let session = UUID()
        let visits = [Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, departure: start.addingTimeInterval(600)),
                      Visit(latitude: 43.01, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(1800))]
        let samples = [300, 600, 900, 1200, 1500, 1800, 2100].map { second in
            GeographySample(timestamp: start.addingTimeInterval(Double(second)), received: start.addingTimeInterval(Double(second)), latitude: 43 + Double(second) / 1_000_000, longitude: -80, accuracy: 20, session: session)
        }
        let paths = TravelPath.segments(visits: visits, samples: samples.reversed(), window: DateInterval(start: start.addingTimeInterval(900), end: start.addingTimeInterval(1500)))
        XCTAssertEqual(paths.map { $0.map(\.timestamp) }, [[900, 1200, 1500].map { start.addingTimeInterval(Double($0)) }])
        XCTAssertTrue(TravelPath.segments(visits: [visits[0]], samples: samples, window: DateInterval(start: start, duration: 3600)).isEmpty)
    }
    func testTravelPathDoesNotBridgeGapsRestartsOrBadFixes() {
        let session = UUID()
        let visits = [Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, departure: start.addingTimeInterval(60)),
                      Visit(latitude: 43.1, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(7200))]
        func sample(_ second: Double, session: UUID, accuracy: Double = 20) -> GeographySample {
            GeographySample(timestamp: start.addingTimeInterval(second), received: start.addingTimeInterval(second), latitude: 43 + second / 1_000_000, longitude: -80, accuracy: accuracy, session: session)
        }
        let other = UUID()
        let samples = [sample(60, session: session), sample(120, session: session), sample(180, session: session, accuracy: 1000), sample(240, session: session), sample(300, session: session), sample(1800, session: session), sample(1860, session: session), sample(1920, session: other), sample(1980, session: other)]
        let paths = TravelPath.segments(visits: visits, samples: samples, window: DateInterval(start: start, duration: 7200))
        XCTAssertEqual(paths.map(\.count), [2, 2, 2, 2])
        var invalid = sample(2040, session: other); invalid.latitude = .nan
        var jump = sample(2100, session: other); jump.longitude = 100
        XCTAssertEqual(TravelPath.segments(visits: visits, samples: samples + [invalid, jump], window: DateInterval(start: start, duration: 7200)).map(\.count), [2, 2, 2, 2])
    }
    func testMapPlaceTotalsShareVisitDenominatorAndIncludeOngoing() {
        let home = SavedPlace(name: "Home", latitude: 0, longitude: 0, radius: 150)
        let work = SavedPlace(name: "Work", latitude: 1, longitude: 1, radius: 150)
        let first = Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start.addingTimeInterval(-3600), departure: start.addingTimeInterval(3600), manualPlaceID: home.id)
        let second = Visit(latitude: 1, longitude: 1, accuracy: 10, arrival: start.addingTimeInterval(7200), manualPlaceID: work.id)
        let now = start.addingTimeInterval(10800)
        let window = DateInterval(start: start, end: now)
        let off = Aggregation.totals(visits: [first, first, second], places: [home, work], window: window, ongoingUntil: now)
        let on = Aggregation.totals(visits: [first, first, second], places: [home, work], window: window, includeTravel: true, ongoingUntil: now)
        XCTAssertEqual(off.savedPlaceSeconds, [home.id: 3600, work.id: 3600])
        XCTAssertEqual(off.savedPlaceSeconds, on.savedPlaceSeconds)
        XCTAssertEqual(off.savedPlaceVisitIDs[home.id], [first.id])
        XCTAssertEqual(off.savedPlaceVisitIDs[work.id], [second.id])
        XCTAssertEqual(off.savedPlaceSeconds[home.id]! / off.accounted, 0.5)
        XCTAssertEqual(on.savedPlaceSeconds[home.id]! / on.accounted, 1.0 / 3, accuracy: 0.00001)
        XCTAssertEqual(on.savedPlaceSeconds.values.reduce(0, +) + on.travel, on.accounted)
        XCTAssertEqual(on.ongoingPlaces, ["Work"])
    }
    func testMapDoesNotAttributeAmbiguousOrConflictingTimeToPins() {
        let home = SavedPlace(name: "Home", latitude: 0, longitude: 0, radius: 150)
        let other = SavedPlace(name: "Other", latitude: 0, longitude: 0, radius: 150)
        var visit = Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start, departure: start.addingTimeInterval(3600))
        let window = DateInterval(start: start, duration: 3600)
        let ambiguous = Aggregation.totals(visits: [visit], places: [home, other], window: window)
        XCTAssertEqual(ambiguous.tracked, 3600)
        XCTAssertTrue(ambiguous.savedPlaceSeconds.isEmpty)
        visit.manualPlaceID = home.id
        var conflict = visit; conflict.id = UUID(); conflict.manualPlaceID = other.id
        let conflicting = Aggregation.totals(visits: [visit, conflict], places: [home, other], window: window)
        XCTAssertTrue(conflicting.savedPlaceSeconds.isEmpty)
        XCTAssertEqual(conflicting.tracked, 3600)
    }
    func testExampleDayAndDuplicateUnion() {
        let (visits, places) = Replay.day(start: start)
        let t = Aggregation.totals(visits: visits + visits, places: places, window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(t.tracked, 28800)
        XCTAssertEqual(t.missing, 57600)
        XCTAssertEqual(t.cities.values.first, 28800)
        XCTAssertEqual(t.places["Gym"]! / t.tracked, 0.25)
    }
    func testReconcileOpenThenDepartureAndDuplicate() {
        var visits: [Visit] = []
        var e = Observation(received: start, latitude: 1, longitude: 1, accuracy: 10, arrival: start, source: "fixture")
        Reconciliation.ingest(e, into: &visits)
        XCTAssertEqual(Aggregation.totals(visits: visits, places: [], window: DateInterval(start: start, duration: 86400)).tracked, 0)
        e.departure = start.addingTimeInterval(3600)
        Reconciliation.ingest(e, into: &visits)
        Reconciliation.ingest(e, into: &visits)
        XCTAssertEqual(visits.count, 1)
        XCTAssertEqual(visits[0].departure, e.departure)
    }
    func testMidnightClippingAndUnknownGeography() {
        let v = Visit(latitude: 1, longitude: 1, accuracy: 10, arrival: start.addingTimeInterval(-3600), departure: start.addingTimeInterval(3600))
        let t = Aggregation.totals(visits: [v], places: [], window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(t.tracked, 3600)
        XCTAssertEqual(t.cities["Unknown geography"], 3600)
        XCTAssertEqual(t.missing, 82800)
    }
    func testAmbiguousCirclesAndManualCorrection() {
        var (visits, places) = Replay.day(start: start)
        var second = places[0]; second.id = UUID(); second.name = "Work"
        places.append(second)
        XCTAssertEqual(Matching.place(visits[0], in: places), .ambiguous)
        visits[0].manualPlaceID = second.id
        XCTAssertEqual(Matching.place(visits[0], in: places), .assigned(second.id))
        visits[0].manualUnassigned = true
        XCTAssertEqual(Matching.place(visits[0], in: places), .none)
        var edge = visits[1]; edge.latitude = places[0].latitude; edge.longitude = places[0].longitude; edge.accuracy = 200
        XCTAssertEqual(Matching.place(edge, in: [places[0]]), .ambiguous)
    }
    func testConflictingAttribution() {
        let (v, p) = Replay.day(start: start)
        var other = v[0]; other.geography = Geography(city: "Other", region: "Elsewhere", country: "Other")
        let t = Aggregation.totals(visits: v + [other], places: p, window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(t.tracked, 28800)
        XCTAssertEqual(t.cities["Unknown · conflicting visits"], 7200)
    }
    func testBorderTravelFlightGapAndZone() {
        let t = Aggregation.totals(visits: Replay.travel(start: start), places: [], window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(t.tracked, 21600)
        XCTAssertEqual(t.missing, 36000)
        XCTAssertEqual(t.cities.count, 2)
        // Arrival 10:00 UTC is 10:00 London, after departing 02:00 UTC / previous evening Toronto.
        XCTAssertEqual(t.cities["London, England, United Kingdom"], 14400)
        let now = start.addingTimeInterval(18*3600)
        let toronto = Aggregation.window(now: now, weekly: false, timeZone: TimeZone(identifier: "America/Toronto")!)
        XCTAssertEqual(toronto.start, start.addingTimeInterval(4*3600)) // DST transition day
        XCTAssertEqual(toronto.end, now)
    }
    func testStubGeocoderFailurePreservesUnknown() async {
        enum Offline: Error { case unavailable }
        let stub = StubGeocoder(result: .failure(Offline.unavailable))
        var visits = Replay.travel(start: start)
        visits[0].geography = nil
        do {
            visits[0].geography = try await stub.resolve(latitude: 43, longitude: -79)
            XCTFail("Expected offline failure")
        } catch { XCTAssertNil(visits[0].geography) }
        let t = Aggregation.totals(visits: visits, places: [], window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(t.cities["Unknown geography"], 7200)
        XCTAssertEqual(t.tracked, 21600)
    }
    func testHistoricalSundayAndMondayWeekReset() {
        let f = ISO8601DateFormatter()
        let now = f.date(from: "2026-11-16T17:00:00Z")!
        let sunday = f.date(from: "2026-11-15T17:00:00Z")!
        let zone = TimeZone(identifier: "America/Toronto")!
        let day = Aggregation.window(containing: sunday, grain: .day, now: now, timeZone: zone)
        XCTAssertEqual(day.start, f.date(from: "2026-11-15T05:00:00Z"))
        XCTAssertEqual(day.duration, 86400)
        let week = Aggregation.window(containing: sunday, grain: .week, now: now, timeZone: zone)
        XCTAssertEqual(week.start, f.date(from: "2026-11-09T05:00:00Z"))
        XCTAssertEqual(week.end, day.end)
        let fixture = Replay.day(start: day.start)
        XCTAssertEqual(Aggregation.totals(visits: fixture.0, places: fixture.1, window: day).tracked, 28800)
        let current = Aggregation.window(containing: now, grain: .week, now: now, timeZone: zone)
        XCTAssertEqual(current.start, day.end)
        XCTAssertEqual(current.end, now)
        XCTAssertEqual(Aggregation.totals(visits: fixture.0, places: fixture.1, window: current).tracked, 0)
    }
    func testMonthYearLeapAndNavigationBoundaries() {
        let f = ISO8601DateFormatter()
        let zone = TimeZone(secondsFromGMT: 0)!
        let leap = f.date(from: "2024-02-29T12:00:00Z")!
        let now = f.date(from: "2026-11-16T17:00:00Z")!
        let month = Aggregation.window(containing: leap, grain: .month, now: now, timeZone: zone)
        XCTAssertEqual(month.duration, 29 * 86400)
        let year = Aggregation.window(containing: leap, grain: .year, now: now, timeZone: zone)
        XCTAssertEqual(year.duration, 366 * 86400)
        XCTAssertEqual(PeriodGrain.month.shifted(from: leap, by: 1, timeZone: zone), month.end)
        let january = f.date(from: "2026-01-31T12:00:00Z")!
        XCTAssertEqual(PeriodGrain.month.shifted(from: january, by: -1, timeZone: zone), f.date(from: "2025-12-01T00:00:00Z"))
        for grain in PeriodGrain.allCases {
            let current = Aggregation.window(containing: now, grain: grain, now: now, timeZone: zone)
            XCTAssertEqual(current.end, now)
        }
    }
    func testSelectedDayDSTUsesCalendarDuration() {
        let zone = TimeZone(identifier: "America/Toronto")!
        let now = start.addingTimeInterval(2 * 86400)
        let day = Aggregation.window(containing: start.addingTimeInterval(12 * 3600), grain: .day, now: now, timeZone: zone)
        XCTAssertEqual(day.duration, 25 * 3600)
    }
    func testSuggestionConfirmationPreservesExistingPlacesAndOverrides() {
        var (visits, places) = Replay.day(start: start)
        let original = places[0]
        let candidate = PlaceSuggestion(name: "Store", address: "Example", latitude: visits[1].latitude, longitude: visits[1].longitude, distance: 0)
        XCTAssertTrue(PlaceSuggestions.canSuggest(visits[1], places: places))
        XCTAssertTrue(PlaceSuggestions.confirm(candidate, visitID: visits[1].id, radius: 150, visits: &visits, places: &places))
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(places[0].id, original.id)
        XCTAssertEqual(places[0].radius, original.radius)
        let assigned = visits[1].manualPlaceID
        XCTAssertFalse(PlaceSuggestions.confirm(candidate, visitID: visits[1].id, radius: 400, visits: &visits, places: &places))
        XCTAssertEqual(visits[1].manualPlaceID, assigned)
        XCTAssertEqual(places.count, 2)
        // A repeat visit near an existing circle may be ambiguous, but confirming
        // the same suggestion reuses the place without changing its radius.
        var repeatVisit = visits[1]
        repeatVisit.id = UUID(); repeatVisit.manualPlaceID = nil; repeatVisit.accuracy = 500
        visits.append(repeatVisit)
        XCTAssertTrue(PlaceSuggestions.confirm(candidate, visitID: repeatVisit.id, radius: 900, visits: &visits, places: &places))
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(places[1].radius, 150)
        XCTAssertEqual(visits[2].manualPlaceID, assigned)
        visits[2].manualPlaceID = nil; visits[2].manualUnassigned = true
        XCTAssertFalse(PlaceSuggestions.canSuggest(visits[2], places: places))
        XCTAssertFalse(PlaceSuggestions.canSuggest(visits[0], places: places))
    }
    func testTravelToggleDenominatorAndOpenStay() {
        let v = Replay.travel(start: start)
        var open = v[1]; open.departure = nil
        let window = DateInterval(start: start, duration: 86400)
        let off = Aggregation.totals(visits: v, places: [], window: window)
        let on = Aggregation.totals(visits: v + v, places: [], window: window, includeTravel: true)
        XCTAssertEqual(off.tracked, 6 * 3600)
        XCTAssertEqual(off.travel, 8 * 3600)
        XCTAssertEqual(off.accounted, 6 * 3600)
        XCTAssertEqual(off.missing, 10 * 3600)
        XCTAssertEqual(off.missing, on.missing)
        XCTAssertEqual(on.accounted, 14 * 3600)
        XCTAssertEqual(on.missing, 10 * 3600)
        XCTAssertEqual(on.cities.values.reduce(0, +), on.tracked)
        let pending = Aggregation.totals(visits: [v[0], open], places: [], window: window, includeTravel: true)
        XCTAssertEqual(pending.travel, 8 * 3600)
        XCTAssertEqual(pending.tracked, 2 * 3600)
        XCTAssertEqual(pending.missing, 14 * 3600) // current stay is never travel
        XCTAssertEqual(Aggregation.totals(visits: [open], places: [], window: window, includeTravel: true).travel, 0)
    }
    func testTravelClippingAndOverlaps() {
        let v = Replay.travel(start: start)
        let clipped = DateInterval(start: start.addingTimeInterval(4 * 3600), duration: 8 * 3600)
        XCTAssertEqual(Aggregation.totals(visits: v, places: [], window: clipped, includeTravel: true).travel, 6 * 3600)
        var overlap = v[0]
        overlap.departure = start.addingTimeInterval(11 * 3600)
        XCTAssertEqual(Aggregation.totals(visits: [v[0], overlap, v[1]], places: [], window: DateInterval(start: start, duration: 86400), includeTravel: true).travel, 0)
        var departureOnly = v[0]; departureOnly.arrival = nil
        let t = Aggregation.totals(visits: [departureOnly, v[1]], places: [], window: DateInterval(start: start, duration: 86400), includeTravel: true)
        XCTAssertEqual(t.travel, 8 * 3600)
        XCTAssertEqual(t.tracked, 4 * 3600)
        XCTAssertEqual(t.missing, 12 * 3600) // setup gap stays missing
    }
    func testGeographyIsIndependentAndClipsAtMidnight() {
        let session = UUID()
        let a = Geography(city: "A", region: "R", country: "C")
        let b = Geography(city: "B", region: "S", country: "C")
        func sample(_ offset: Double, _ geo: Geography?) -> GeographySample {
            GeographySample(timestamp: start.addingTimeInterval(offset), received: start, latitude: 0, longitude: 0, accuracy: 100, session: session, geography: geo)
        }
        let samples = [sample(-300, a), sample(300, b), sample(600, b)]
        let t = GeographyTimeline.totals(samples: samples + samples, window: DateInterval(start: start, duration: 3600))
        XCTAssertEqual(t.covered, 600)
        XCTAssertNil(t.cities[a.cityKey])
        XCTAssertEqual(t.cities[b.cityKey], 600)
        XCTAssertEqual(t.missing, 3000)
        let full = GeographyTimeline.totals(samples: samples, window: DateInterval(start: start.addingTimeInterval(-300), duration: 900))
        XCTAssertEqual(full.cities[a.cityKey], 300)
        XCTAssertEqual(full.cities[b.cityKey], 600)
    }
    func testGeographyGapsSessionsAccuracyAndOffline() {
        let session = UUID()
        let a = GeographySample(timestamp: start, received: start, latitude: 0, longitude: 0, accuracy: 100, session: session)
        var b = a; b.id = UUID(); b.timestamp = start.addingTimeInterval(300)
        let window = DateInterval(start: start, duration: 3600)
        XCTAssertEqual(GeographyTimeline.totals(samples: [a,b], window: window).cities["Unknown geography"], 300)
        b.session = UUID()
        XCTAssertEqual(GeographyTimeline.totals(samples: [a,b], window: window).covered, 0)
        b.session = session; b.timestamp = start.addingTimeInterval(901)
        XCTAssertEqual(GeographyTimeline.totals(samples: [a,b], window: window).covered, 0)
        b.timestamp = start.addingTimeInterval(300); b.accuracy = 2000
        XCTAssertEqual(GeographyTimeline.totals(samples: [a,b], window: window).covered, 0)
        XCTAssertEqual(GeographyTimeline.totals(samples: [a], window: window).covered, 0)
    }
    func testLegacyArchiveMigrationAndRoundTrip() throws {
        let original = Archive(visits: Replay.day(start: start).0, places: Replay.day(start: start).1, enabled: true)
        let encoded = try JSONEncoder().encode(original)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "geographySamples")
        object.removeValue(forKey: "geographyStartedAt")
        let migrated = try JSONDecoder().decode(Archive.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(migrated.visits.map(\.id), original.visits.map(\.id))
        XCTAssertEqual(migrated.places.map(\.id), original.places.map(\.id))
        XCTAssertTrue(migrated.enabled)
        XCTAssertNil(migrated.geographySamples)
        var updated = migrated
        updated.geographySamples = Replay.geography(start: start)
        let restored = try JSONDecoder().decode(Archive.self, from: JSONEncoder().encode(updated))
        XCTAssertEqual(restored.geographySamples?.count, 61)
        XCTAssertEqual(restored.visits.map(\.id), original.visits.map(\.id))
    }
    func testLegacyGeographyCutoverNoDoubleCounting() {
        let visits = Replay.day(start: start).0
        let cutoff = start.addingTimeInterval(3600)
        let session = UUID()
        let geo = Geography(city: "Kitchener", region: "ON", country: "Canada")
        let samples = [0.0, 3600, 3900, 4200].map {
            GeographySample(timestamp: start.addingTimeInterval($0), received: start, latitude: 0, longitude: 0, accuracy: 100, session: session, geography: geo)
        }
        let t = GeographyTimeline.totals(samples: samples, window: DateInterval(start: start, duration: 86400), legacyVisits: visits, cutover: cutoff)
        XCTAssertEqual(t.covered, 28800)
        XCTAssertEqual(t.cities[visits[0].geography!.cityKey], 28200)
        XCTAssertEqual(t.visitEstimated, 24600)
        XCTAssertEqual(t.cities[geo.cityKey], 600)
        let past = GeographyTimeline.totals(samples: samples, window: DateInterval(start: start, duration: 1800), legacyVisits: visits, cutover: cutoff)
        XCTAssertEqual(past.covered, 1800)
        XCTAssertNil(past.cities[geo.cityKey])
        let future = GeographyTimeline.totals(samples: samples, window: DateInterval(start: cutoff, duration: 3600), legacyVisits: visits, cutover: cutoff)
        XCTAssertEqual(future.covered, 3600)
        XCTAssertEqual(future.cities[visits[0].geography!.cityKey], 3000)
        let notStarted = GeographyTimeline.totals(samples: [], window: DateInterval(start: start, duration: 86400), legacyVisits: visits)
        XCTAssertEqual(notStarted.covered, 28800)
    }
    func testLayoutDefaultsPersistenceAndHiddenCards() {
        XCTAssertEqual(InsightCard.decodeLayout(""), [.placesMap, .summary, .visits, .geography])
        let custom: [InsightCard] = [.tags, .visits, .geography]
        XCTAssertEqual(InsightCard.decodeLayout(InsightCard.encodeLayout(custom)), custom)
        XCTAssertEqual(InsightCard.decodeLayout(InsightCard.encodeLayout([])), [])
        XCTAssertEqual(InsightCard.decodeLayout("visits,visits,unknown,placesMap,countries"), [.visits, .placesMap, .geography])
        XCTAssertEqual(InsightCard.decodeLayout("continents,visits,countries,geography,tags"), [.geography, .visits, .tags])
        XCTAssertEqual(InsightCard.decodeLayout("summary,geography,countries,continents"), [.summary, .geography])
        XCTAssertEqual(InsightCard.decodeLayout("countries"), [.geography])
        XCTAssertEqual(InsightCard.allCases, [.placesMap, .summary, .visits, .geography, .tags])
    }
    func testMapLayoutUpgradePreservesOrderAndAllowsHidingAfterUpgrade() {
        XCTAssertEqual(InsightCard.addingMapToLayout(""), [.placesMap, .summary, .visits, .geography])
        XCTAssertEqual(InsightCard.addingMapToLayout("tags,continents,visits,countries"), [.placesMap, .tags, .geography, .visits])
        XCTAssertEqual(InsightCard.addingMapToLayout("summary,placesMap,geography"), [.placesMap, .summary, .geography])
        XCTAssertEqual(InsightCard.addingMapToLayout("none"), [.placesMap])
        let customized: [InsightCard] = [.geography, .summary]
        XCTAssertEqual(InsightCard.decodeLayout(InsightCard.encodeLayout(customized)), customized)
        XCTAssertEqual(InsightCard.decodeLayout("none"), [])
    }
    func testCountriesContinentsAndLegacyGeography() {
        let canada = Geography(city: "Waterloo", region: "ON", country: "Canada")
        XCTAssertEqual(canada.continentKey, "North America")
        XCTAssertEqual(Geography(country: "Brazil", countryCode: "BR").continentKey, "South America")
        XCTAssertEqual(Geography(country: "United Kingdom", countryCode: "GB").continentKey, "Europe")
        XCTAssertEqual(Geography(country: "India", countryCode: "IN").continentKey, "Asia")
        XCTAssertEqual(Geography(country: "Unrecognized").continentKey, "Unknown continent")
        let visits = Replay.day(start: start).0
        let cutoff = start.addingTimeInterval(86400)
        let t = GeographyTimeline.totals(samples: [], window: DateInterval(start: start, duration: 86400), legacyVisits: visits, cutover: cutoff)
        XCTAssertEqual(t.countries["Canada"], 28800)
        XCTAssertEqual(t.continents["North America"], 28800)
        let samples = Replay.geography(start: start)
        let new = GeographyTimeline.totals(samples: samples, window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(new.countries["Canada"], 3600)
        XCTAssertEqual(new.continents["North America"], 3600)
    }
    func testMiscellaneousIsPerVisitAndPersistsWithoutCreatingAPlace() throws {
        let place = SavedPlace(name: "Home", latitude: 43.47, longitude: -80.5, radius: 150)
        var visit = Visit(latitude: place.latitude, longitude: place.longitude, accuracy: 10, arrival: start, departure: start.addingTimeInterval(360), manualPlaceID: place.id)
        let original = visit
        VisitAssignment.apply(.miscellaneous, to: &visit)
        XCTAssertEqual(Matching.place(visit, in: [place]), .miscellaneous)
        XCTAssertFalse(PendingVisits.needsName(visit, places: [place]))
        XCTAssertEqual(PendingVisits.count([visit], places: [place]), 0)
        XCTAssertFalse(PlaceSuggestions.canSuggest(visit, places: [place]))
        XCTAssertNil(visit.manualPlaceID)
        XCTAssertEqual(visit.id, original.id)
        XCTAssertEqual(visit.arrival, original.arrival)
        XCTAssertEqual(visit.departure, original.departure)
        XCTAssertEqual(visit.latitude, original.latitude)
        let decoded = try JSONDecoder().decode(Visit.self, from: JSONEncoder().encode(visit))
        XCTAssertEqual(VisitAssignment.selection(for: decoded), .miscellaneous)
        XCTAssertEqual(Matching.place(original, in: [place]), .assigned(place.id))
        // A different visit at the same coordinate still matches normally.
        var later = original; later.id = UUID(); later.manualPlaceID = nil
        XCTAssertEqual(Matching.place(later, in: [place]), .assigned(place.id))
        // Old archives have no optional category field and must still load.
        let old = try JSONDecoder().decode(Visit.self, from: JSONEncoder().encode(original))
        XCTAssertNil(old.isMiscellaneous)
        XCTAssertEqual(Matching.place(old, in: [place]), .assigned(place.id))
    }
    func testMiscellaneousBreakdownPreservesTravelAndGeography() {
        let geo = Geography(city: "Waterloo", region: "ON", country: "Canada")
        var first = Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start, departure: start.addingTimeInterval(360), geography: geo)
        var second = Visit(latitude: 1, longitude: 1, accuracy: 10, arrival: start.addingTimeInterval(480), departure: start.addingTimeInterval(1080), geography: geo)
        let window = DateInterval(start: start, duration: 1080)
        let original = Aggregation.totals(visits: [first, second], places: [], window: window)
        VisitAssignment.apply(.miscellaneous, to: &first)
        VisitAssignment.apply(.miscellaneous, to: &second)
        let off = Aggregation.totals(visits: [first, second], places: [], window: window)
        let on = Aggregation.totals(visits: [first, second], places: [], window: window, includeTravel: true)
        XCTAssertEqual(off.places["Miscellaneous"], 960)
        XCTAssertNil(off.places["No saved place"])
        XCTAssertEqual(off.tracked, original.tracked)
        XCTAssertEqual(off.cities, original.cities)
        XCTAssertEqual(off.regions, original.regions)
        XCTAssertEqual(off.travel, 120)
        XCTAssertEqual(on.accounted, 1080)
        XCTAssertEqual(off.accounted, 960)
        XCTAssertEqual(off.missing, 0)
        XCTAssertTrue(on.savedPlaceSeconds.isEmpty) // no category map pin
        XCTAssertEqual(on.places.values.reduce(0, +) + on.travel, on.accounted)
        let before = GeographyTimeline.totals(samples: [], window: window, legacyVisits: [first, second], cutover: nil)
        var automatic = first; VisitAssignment.apply(.automatic, to: &automatic)
        let after = GeographyTimeline.totals(samples: [], window: window, legacyVisits: [automatic, second], cutover: nil)
        XCTAssertEqual(before.cities, after.cities)
    }
    func testMiscellaneousCanBeReassignedAndSurvivesAppleUpdate() {
        let place = SavedPlace(name: "Home", latitude: 0, longitude: 0, radius: 150)
        var visit = Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start)
        VisitAssignment.apply(.miscellaneous, to: &visit)
        var visits = [visit]
        Reconciliation.ingest(Observation(received: start.addingTimeInterval(500), latitude: 0, longitude: 0, accuracy: 8, arrival: start, departure: start.addingTimeInterval(360), source: "fixture"), into: &visits)
        XCTAssertEqual(Matching.place(visits[0], in: [place]), .miscellaneous)
        VisitAssignment.apply(.place(place.id), to: &visits[0])
        XCTAssertNil(visits[0].isMiscellaneous)
        XCTAssertEqual(Matching.place(visits[0], in: [place]), .assigned(place.id))
        VisitAssignment.apply(.miscellaneous, to: &visits[0])
        VisitAssignment.apply(.automatic, to: &visits[0])
        XCTAssertEqual(Matching.place(visits[0], in: [place]), .assigned(place.id))
        XCTAssertTrue(PendingVisits.needsName(visits[0], places: []))
        VisitAssignment.apply(.miscellaneous, to: &visits[0])
        VisitAssignment.apply(.unassigned, to: &visits[0])
        XCTAssertEqual(Matching.place(visits[0], in: [place]), .none)
        VisitAssignment.apply(.miscellaneous, to: &visits[0])
        var places: [SavedPlace] = []
        guard case .saved = PlaceNaming.saveCustom(name: "New place", visitID: visit.id, radius: 150, visits: &visits, places: &places) else { return XCTFail("Could not reassign") }
        XCTAssertNil(visits[0].isMiscellaneous)
        XCTAssertEqual(Matching.place(visits[0], in: places), .assigned(places[0].id))
    }
    func testSavedPlaceTagsPersistNormalizeAndDecodeLegacyPlaces() throws {
        var places = [SavedPlace(name: "E7", latitude: 0, longitude: 0, radius: 150), SavedPlace(name: "Library", latitude: 1, longitude: 1, radius: 150)]
        let original = places[0]
        let legacy = try JSONDecoder().decode(SavedPlace.self, from: JSONEncoder().encode(original))
        XCTAssertNil(legacy.tags)
        XCTAssertTrue(PlaceTags.save([" Campus ", "campus", "  Study   Space  ", ""], placeID: original.id, places: &places))
        XCTAssertEqual(places[0].tags, ["Campus", "Study Space"])
        XCTAssertTrue(PlaceTags.save(["CAMPUS", "Restaurants"], placeID: places[1].id, places: &places))
        XCTAssertEqual(PlaceTags.names(in: places), ["Campus", "Restaurants", "Study Space"])
        let decoded = try JSONDecoder().decode([SavedPlace].self, from: JSONEncoder().encode(places))
        XCTAssertEqual(decoded[1].tags, ["Campus", "Restaurants"])
        XCTAssertEqual(places[0].id, original.id)
        XCTAssertEqual(places[0].radius, original.radius)
        XCTAssertEqual(places[0].latitude, original.latitude)
        XCTAssertFalse(PlaceTags.save(["Lost"], placeID: UUID(), places: &places))
        PlaceTags.save([], placeID: original.id, places: &places)
        XCTAssertNil(places[0].tags)
    }
    func testTagsApplyRetrospectivelyAcrossPlacesAndTravelDenominator() {
        var places = [SavedPlace(name: "E7", latitude: 0, longitude: 0, radius: 150), SavedPlace(name: "Library", latitude: 1, longitude: 1, radius: 150)]
        let visits = [Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start, departure: start.addingTimeInterval(3600), manualPlaceID: places[0].id), Visit(latitude: 1, longitude: 1, accuracy: 10, arrival: start.addingTimeInterval(4200), departure: start.addingTimeInterval(7800), manualPlaceID: places[1].id)]
        let window = DateInterval(start: start, duration: 7800)
        let before = Aggregation.totals(visits: visits, places: places, window: window)
        XCTAssertTrue(before.tags.isEmpty)
        PlaceTags.save(["Campus", "Studying"], placeID: places[0].id, places: &places)
        PlaceTags.save(["campus"], placeID: places[1].id, places: &places)
        let off = Aggregation.totals(visits: visits, places: places, window: window)
        let on = Aggregation.totals(visits: visits, places: places, window: window, includeTravel: true)
        XCTAssertEqual(off.tags["Campus"], 7200)
        XCTAssertEqual(off.tags["Studying"], 3600)
        XCTAssertEqual(off.tags, on.tags)
        XCTAssertEqual(on.accounted, 7800)
        XCTAssertEqual(off.accounted, 7200)
        XCTAssertEqual(off.places, before.places)
        XCTAssertEqual(off.savedPlaceSeconds, before.savedPlaceSeconds)
        XCTAssertEqual(off.travel, before.travel)
        XCTAssertEqual(off.cities, before.cities)
        XCTAssertEqual(visits[0].departure, start.addingTimeInterval(3600))
        PlaceTags.save([], placeID: places[0].id, places: &places)
        let removed = Aggregation.totals(visits: visits, places: places, window: window)
        XCTAssertEqual(removed.tags["Campus"], 3600)
        XCTAssertNil(removed.tags["Studying"])
    }
    func testTagTimeClipsDeduplicatesAndExcludesMiscellaneousAndAmbiguity() {
        let place = SavedPlace(name: "Campus Cafe", latitude: 0, longitude: 0, radius: 150, tags: ["Campus", "campus", "Restaurants"])
        let visit = Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start.addingTimeInterval(-3600), departure: start.addingTimeInterval(3600), manualPlaceID: place.id)
        let window = DateInterval(start: start, duration: 7200)
        let totals = Aggregation.totals(visits: [visit, visit], places: [place], window: window)
        XCTAssertEqual(totals.tags["Campus"], 3600)
        XCTAssertEqual(totals.tags["Restaurants"], 3600)
        var misc = visit; VisitAssignment.apply(.miscellaneous, to: &misc)
        XCTAssertTrue(Aggregation.totals(visits: [misc], places: [place], window: window).tags.isEmpty)
        var ambiguous = visit; ambiguous.manualPlaceID = nil; ambiguous.accuracy = 500
        XCTAssertTrue(Aggregation.totals(visits: [ambiguous], places: [place], window: window).tags.isEmpty)
        var current = visit; current.departure = nil; current.arrival = start
        let live = Aggregation.totals(visits: [current], places: [place], window: window, ongoingUntil: start.addingTimeInterval(1800))
        XCTAssertEqual(live.tags["Campus"], 1800)
        XCTAssertEqual(live.ongoing, 1800)
    }
    func testTagsInsightLayoutPreservesExistingChoices() {
        XCTAssertFalse(InsightCard.defaults.contains(.tags))
        XCTAssertEqual(InsightCard.decodeLayout("visits,tags,geography"), [.visits, .tags, .geography])
        XCTAssertEqual(InsightCard.encodeLayout([.tags, .summary]), "tags,summary")
        XCTAssertEqual(InsightCard.decodeLayout("none"), [])
    }
    func testPendingVisitBadgeAndResolution() {
        var (visits, places) = Replay.day(start: start)
        XCTAssertFalse(PendingVisits.needsName(visits[0], places: places))
        XCTAssertEqual(PendingVisits.count(visits + visits, places: places), 1)
        visits[1].departure = nil
        XCTAssertEqual(PendingVisits.count(visits, places: places), 1)
        let place = SavedPlace(name: "Store", latitude: visits[1].latitude, longitude: visits[1].longitude, radius: 25)
        places.append(place)
        visits[1].accuracy = 100 // circle is uncertain until confirmed
        XCTAssertEqual(PendingVisits.count(visits, places: places), 1)
        visits[1].manualPlaceID = place.id
        XCTAssertEqual(PendingVisits.count(visits, places: places), 0)
        visits[1].manualPlaceID = nil; visits[1].manualUnassigned = true
        XCTAssertEqual(PendingVisits.count(visits, places: places), 0)
        XCTAssertEqual(PendingVisits.count([], places: places), 0)
    }
    func testOngoingVisitUpdatesAndReconcilesWithoutChangingHistory() {
        let completed = Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start, departure: start.addingTimeInterval(7200))
        var open = Visit(latitude: 1, longitude: 1, accuracy: 10, arrival: start.addingTimeInterval(10800))
        let now = start.addingTimeInterval(18000)
        let window = DateInterval(start: start, end: now)
        let live = Aggregation.totals(visits: [completed, open], places: [], window: window, includeTravel: true, ongoingUntil: now)
        XCTAssertEqual(live.ongoing, 7200)
        XCTAssertEqual(live.tracked, 14400)
        XCTAssertEqual(live.travel, 3600)
        XCTAssertEqual(live.accounted, 18000)
        XCTAssertEqual(live.missing, 0)
        let withoutTravel = Aggregation.totals(visits: [completed, open], places: [], window: window, ongoingUntil: now)
        XCTAssertEqual(withoutTravel.missing, live.missing)
        XCTAssertEqual(withoutTravel.accounted, 14400)
        XCTAssertEqual(withoutTravel.tracked + withoutTravel.travel + withoutTravel.missing, withoutTravel.elapsed)
        XCTAssertNil(open.departure)
        let later = now.addingTimeInterval(60)
        XCTAssertEqual(Aggregation.totals(visits: [completed, open], places: [], window: DateInterval(start: start, end: later), ongoingUntil: later).ongoing, 7260)
        open.departure = now.addingTimeInterval(-300)
        let final = Aggregation.totals(visits: [completed, open], places: [], window: window, ongoingUntil: now)
        let original = Aggregation.totals(visits: [completed, open], places: [], window: window)
        XCTAssertEqual(final.ongoing, 0)
        XCTAssertEqual(final.tracked, original.tracked)
        XCTAssertEqual(final.tracked, 14100)
    }
    func testOngoingClipsAtMidnightAndExcludesStaleOpenVisit() {
        let old = Visit(latitude: 0, longitude: 0, accuracy: 10, arrival: start.addingTimeInterval(-7200))
        let current = Visit(latitude: 1, longitude: 1, accuracy: 10, arrival: start.addingTimeInterval(-3600))
        let now = start.addingTimeInterval(3600)
        let yesterday = Aggregation.totals(visits: [old, current], places: [], window: DateInterval(start: start.addingTimeInterval(-86400), end: start), ongoingUntil: now)
        let today = Aggregation.totals(visits: [old, current], places: [], window: DateInterval(start: start, end: now), ongoingUntil: now)
        XCTAssertEqual(yesterday.ongoing, 3600)
        XCTAssertEqual(today.ongoing, 3600)
        var newer = current; newer.id = UUID(); newer.arrival = start; newer.departure = now
        XCTAssertNil(Aggregation.ongoingVisit(visits: [old, current, newer], now: now))
        XCTAssertEqual(Aggregation.totals(visits: [old, current, newer], places: [], window: DateInterval(start: start, end: now), ongoingUntil: now).ongoing, 0)
    }
    func testIndependentAwayReadingStopsLiveEstimateAcrossMidnight() {
        let arrival = start.addingTimeInterval(-3 * 3600)
        let visit = Visit(latitude: 43.47, longitude: -80.5, accuracy: 18, arrival: arrival)
        let now = start.addingTimeInterval(3600)
        let session = UUID()
        let here = GeographySample(timestamp: start.addingTimeInterval(-3600), received: start.addingTimeInterval(-3600), latitude: visit.latitude, longitude: visit.longitude, accuracy: 27, session: session)
        let away = GeographySample(timestamp: start.addingTimeInterval(3000), received: start.addingTimeInterval(3000), latitude: 43.51, longitude: -80.5, accuracy: 8, session: session)
        let samples = [away, here] // storage ordering does not affect evidence
        XCTAssertNil(Aggregation.ongoingVisit(visits: [visit], now: now, samples: samples))
        XCTAssertEqual(Aggregation.departureEvidence(for: visit, samples: samples, now: now), away.timestamp)
        let yesterday = Aggregation.totals(visits: [visit], places: [], window: DateInterval(start: arrival, end: start), ongoingUntil: now, samples: samples)
        let today = Aggregation.totals(visits: [visit], places: [], window: DateInterval(start: start, end: now), ongoingUntil: now, samples: samples)
        XCTAssertEqual(yesterday.ongoing, 7200)
        XCTAssertEqual(today.tracked, 0)
        XCTAssertEqual(today.missing, 3600)
        XCTAssertNil(visit.departure)
        XCTAssertEqual(visit.arrival, arrival)
        // No return reading can resurrect the original open visit.
        var returned = here; returned.timestamp = now; returned.received = now
        XCTAssertNil(Aggregation.ongoingVisit(visits: [visit], now: now, samples: samples + [returned]))
        XCTAssertEqual(Aggregation.estimatedVisitEnd(for: visit, samples: samples + [returned], now: now), here.timestamp)
    }
    func testAwayEvidenceRejectsNoiseAndIgnoresPreArrivalAndFutureFixes() {
        let visit = Visit(latitude: 43.47, longitude: -80.5, accuracy: 18, arrival: start)
        let now = start.addingTimeInterval(3600)
        let near = GeographySample(timestamp: start.addingTimeInterval(60), received: start.addingTimeInterval(60), latitude: 43.471, longitude: -80.5, accuracy: 100, session: UUID())
        var poor = near; poor.latitude += 0.1; poor.accuracy = 101
        var old = poor; old.accuracy = 8; old.timestamp = start.addingTimeInterval(-1)
        var future = old; future.timestamp = now.addingTimeInterval(60)
        var undelivered = old; undelivered.timestamp = start.addingTimeInterval(60); undelivered.received = now.addingTimeInterval(60)
        var invalid = old; invalid.timestamp = start.addingTimeInterval(60); invalid.latitude = .nan
        let samples = [near, poor, old, future, undelivered, invalid]
        XCTAssertEqual(Aggregation.ongoingVisit(visits: [visit], now: now, samples: samples)?.id, visit.id)
        XCTAssertEqual(Aggregation.estimatedVisitEnd(for: visit, samples: samples, now: now), now)
    }
    func testAwayWithoutSupportingFixDoesNotInventVisitDuration() {
        let visit = Visit(latitude: 43.47, longitude: -80.5, accuracy: 18, arrival: start)
        let now = start.addingTimeInterval(3600)
        let away = GeographySample(timestamp: now, received: now, latitude: 43.51, longitude: -80.5, accuracy: 8, session: UUID())
        let totals = Aggregation.totals(visits: [visit], places: [], window: DateInterval(start: start, end: now), includeTravel: true, ongoingUntil: now, samples: [away])
        XCTAssertEqual(totals.tracked, 0)
        XCTAssertEqual(totals.travel, 0) // an away fix is not a confirmed travel interval
        XCTAssertEqual(totals.missing, 3600)
        XCTAssertNil(visit.departure)
    }
    func testDelayedAppleDepartureOverridesIndependentEstimate() {
        let place = SavedPlace(name: "Cafe", latitude: 43.47, longitude: -80.5, radius: 150)
        var visits = [Visit(latitude: place.latitude, longitude: place.longitude, accuracy: 18, arrival: start, manualPlaceID: place.id)]
        let now = start.addingTimeInterval(7200)
        let away = GeographySample(timestamp: start.addingTimeInterval(3600), received: start.addingTimeInterval(3600), latitude: 43.51, longitude: -80.5, accuracy: 8, session: UUID())
        let id = visits[0].id
        Reconciliation.ingest(Observation(received: now, latitude: place.latitude, longitude: place.longitude, accuracy: 18, arrival: start, departure: start.addingTimeInterval(3000), source: "fixture"), into: &visits)
        let totals = Aggregation.totals(visits: visits, places: [place], window: DateInterval(start: start, end: now), ongoingUntil: now, samples: [away])
        XCTAssertEqual(totals.tracked, 3000)
        XCTAssertEqual(totals.ongoing, 0)
        XCTAssertEqual(visits[0].id, id)
        XCTAssertEqual(visits[0].manualPlaceID, place.id)
        var home = visits[0]; home.id = UUID(); home.arrival = start.addingTimeInterval(4000); home.departure = nil
        XCTAssertEqual(Aggregation.ongoingVisit(visits: visits + [home], now: now, samples: [away])?.id, home.id)
    }
    func testCoordinateCorrectionCompletesVisitAndPreservesAssignment() {
        let place = UUID()
        var visits = [Visit(latitude: 43.645, longitude: -79.3824, accuracy: 102, arrival: start, manualPlaceID: place)]
        let id = visits[0].id
        let event = Observation(received: start.addingTimeInterval(30000), latitude: 43.646, longitude: -79.3855, accuracy: 50, arrival: start, departure: start.addingTimeInterval(29000), source: "fixture")
        Reconciliation.ingest(event, into: &visits)
        XCTAssertEqual(visits.count, 1)
        XCTAssertEqual(visits[0].id, id)
        XCTAssertEqual(visits[0].manualPlaceID, place)
        XCTAssertEqual(visits[0].latitude, event.latitude)
        var late = event; late.departure = nil; late.latitude = 0
        Reconciliation.ingest(late, into: &visits)
        XCTAssertEqual(visits[0].departure, event.departure)
        XCTAssertEqual(visits[0].latitude, event.latitude)
    }
    func testRepairIsIdempotentAndRetainsOriginalRecords() {
        let open = Visit(latitude: 43.645, longitude: -79.3824, accuracy: 102, arrival: start, manualPlaceID: UUID())
        let completed = Visit(latitude: 43.646, longitude: -79.3855, accuracy: 50, arrival: start, departure: start.addingTimeInterval(3600), manualPlaceID: UUID())
        var archive = Archive(visits: [open, completed])
        Reconciliation.repair(&archive, at: start.addingTimeInterval(7200))
        XCTAssertEqual(archive.visits.count, 1)
        XCTAssertEqual(archive.visits[0].id, completed.id)
        XCTAssertEqual(archive.visits[0].manualPlaceID, completed.manualPlaceID)
        XCTAssertEqual(archive.supersededVisits?.first?.id, open.id)
        let cut = archive.geographyBackfillThrough
        Reconciliation.repair(&archive, at: start.addingTimeInterval(9999))
        XCTAssertEqual(archive.supersededVisits?.count, 1)
        XCTAssertEqual(archive.geographyBackfillThrough, cut)
    }
    func testStaleOpenDoesNotSuppressLaterTravel() {
        let v = Replay.travel(start: start)
        var stale = v[0]; stale.id = UUID(); stale.departure = nil
        let window = DateInterval(start: start, duration: 86400)
        XCTAssertEqual(Aggregation.travelIntervals(visits: [stale] + v, window: window).reduce(0) { $0 + $1.duration }, 28800)
        let later = Visit(latitude: 1, longitude: 1, accuracy: 10, arrival: start.addingTimeInterval(60000), departure: start.addingTimeInterval(65000))
        let next = Visit(latitude: 2, longitude: 2, accuracy: 10, arrival: start.addingTimeInterval(70000))
        XCTAssertTrue(Aggregation.travelIntervals(visits: [stale, later, next], window: window).contains { $0.start == later.departure && $0.end == next.arrival })
    }
    func testStationaryEvidenceSurvivesSparseReadingsButNotRestart() {
        let sample = GeographySample(timestamp: start, received: start, latitude: 0, longitude: 0, accuracy: 10, session: UUID(), geography: Geography(city: "Waterloo", region: "ON", country: "Canada"))
        let stay = StationaryStay(start: start, confirmed: start.addingTimeInterval(900), sampleID: sample.id, session: sample.session)
        let window = DateInterval(start: start, duration: 7200)
        let active = GeographyTimeline.totals(samples: [sample], window: window, stationary: [stay], activeSession: sample.session)
        XCTAssertEqual(active.covered, 7200)
        XCTAssertEqual(active.stationaryEstimated, 7200)
        let restarted = GeographyTimeline.totals(samples: [sample], window: window, stationary: [stay], activeSession: UUID())
        XCTAssertEqual(restarted.covered, 900)
        var finished = stay; finished.end = start.addingTimeInterval(3600)
        XCTAssertEqual(GeographyTimeline.totals(samples: [sample], window: window, stationary: [finished]).covered, 3600)
    }
    func testFreshAreaAnchorDoesNotRequirePauseOrVisit() {
        let session = UUID()
        var sample = GeographySample(timestamp: start, received: start, latitude: 43.47, longitude: -80.5, accuracy: 8, session: session)
        XCTAssertEqual(GeographyAreaTracking.radius(for: sample, now: start, session: session), 200)
        XCTAssertNil(GeographyAreaTracking.radius(for: sample, now: start.addingTimeInterval(1800), session: session))
        XCTAssertNil(GeographyAreaTracking.radius(for: sample, now: start, session: UUID()))
        sample.accuracy = 1000
        XCTAssertNil(GeographyAreaTracking.radius(for: sample, now: start, session: session))
        sample.accuracy = 200
        XCTAssertEqual(GeographyAreaTracking.radius(for: sample, now: start, session: session), 450)
    }
    func testConfirmedAreaCoversQuietDayFromConfirmationAndStopsAtExit() {
        let sample = GeographySample(timestamp: start, received: start, latitude: 43.47, longitude: -80.5, accuracy: 8, session: UUID(), geography: Geography(city: "Waterloo", region: "ON", country: "Canada"))
        let confirmed = start.addingTimeInterval(10)
        var stay = GeographyAreaTracking.confirmInside(sample: sample, radius: 200, at: confirmed)
        let end = start.addingTimeInterval(18 * 3600)
        let live = GeographyTimeline.totals(samples: [sample], window: DateInterval(start: start, end: end), stationary: [stay], activeSession: sample.session)
        XCTAssertEqual(live.cities[sample.geography!.cityKey], 18 * 3600 - 10)
        XCTAssertEqual(live.missing, 10)
        stay.end = end
        let later = GeographyTimeline.totals(samples: [sample], window: DateInterval(start: start, duration: 20 * 3600), stationary: [stay], activeSession: sample.session)
        XCTAssertEqual(later.covered, live.covered)
        XCTAssertEqual(later.missing, 2 * 3600 + 10)
    }
    func testAreaFixKeepsLocalEvidenceAndReplacesOutsideOrAccurateEdge() {
        let sample = GeographySample(timestamp: start, received: start, latitude: 43.47, longitude: -80.5, accuracy: 8, session: UUID())
        var fresh = sample; fresh.id = UUID(); fresh.latitude += 0.0001
        XCTAssertEqual(GeographyAreaTracking.action(for: fresh, anchor: sample, radius: 200), .keep)
        fresh.latitude += 0.01
        XCTAssertEqual(GeographyAreaTracking.action(for: fresh, anchor: sample, radius: 200), .replace)
        fresh.latitude = sample.latitude; fresh.accuracy = 1000
        XCTAssertEqual(GeographyAreaTracking.action(for: fresh, anchor: sample, radius: 200), .wait)
        fresh.accuracy = -1
        XCTAssertEqual(GeographyAreaTracking.action(for: fresh, anchor: sample, radius: 200), .wait)
    }
    func testAreaEvidenceDoesNotInventTravelOrBridgeRestart() {
        let session = UUID()
        let home = GeographySample(timestamp: start, received: start, latitude: 43.47, longitude: -80.5, accuracy: 8, session: session, geography: Geography(city: "Waterloo", region: "ON", country: "Canada"))
        let away = GeographySample(timestamp: start.addingTimeInterval(19 * 3600), received: start, latitude: 43.4, longitude: -80.3, accuracy: 10, session: session, geography: Geography(city: "Cambridge", region: "ON", country: "Canada"))
        var first = GeographyAreaTracking.confirmInside(sample: home, radius: 200, at: start)
        first.end = start.addingTimeInterval(18 * 3600)
        let second = GeographyAreaTracking.confirmInside(sample: away, radius: 200, at: away.timestamp)
        let window = DateInterval(start: start, duration: 20 * 3600)
        let t = GeographyTimeline.totals(samples: [home, away], window: window, stationary: [first, second], activeSession: session)
        XCTAssertEqual(t.cities[home.geography!.cityKey], 18 * 3600)
        XCTAssertEqual(t.cities[away.geography!.cityKey], 3600)
        XCTAssertEqual(t.missing, 3600)
        let restarted = GeographyTimeline.totals(samples: [home, away], window: window, stationary: [first, second], activeSession: UUID())
        XCTAssertEqual(restarted.covered, 18 * 3600)
    }
    func testAreaRepairPreservesRawHistoryAndOnlyAdvancesCutoffOnce() throws {
        let (visits, places) = Replay.day(start: start)
        let samples = Replay.geography(start: start)
        var archive = Archive(visits: visits, places: places, enabled: true, geographySamples: samples, geographyStartedAt: start, geographyBackfillThrough: start)
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let beforeVisits = try encoder.encode(archive.visits), beforeSamples = try encoder.encode(samples)
        let cutoff = start.addingTimeInterval(4 * 3600)
        GeographyAreaTracking.repair(&archive, through: cutoff)
        GeographyAreaTracking.repair(&archive, through: cutoff.addingTimeInterval(3600))
        XCTAssertEqual(archive.geographyBackfillThrough, cutoff)
        XCTAssertEqual(archive.geographyAreaVersion, 1)
        XCTAssertEqual(try encoder.encode(archive.visits), beforeVisits)
        XCTAssertEqual(try encoder.encode(archive.geographySamples!), beforeSamples)
        let t = GeographyTimeline.totals(samples: samples, window: DateInterval(start: start, duration: 8 * 3600), legacyVisits: visits, cutover: start, backfillThrough: archive.geographyBackfillThrough)
        XCTAssertEqual(t.covered, 8 * 3600)
        XCTAssertGreaterThan(t.visitEstimated, 0)
    }
    func testClosedOvernightVisitFillsHistoricalSessionGapWithoutMutatingVisit() throws {
        let geo = Geography(city: "Waterloo", region: "ON", country: "Canada")
        let visit = Visit(latitude: 43, longitude: -80, accuracy: 10,
            arrival: start.addingTimeInterval(18.5 * 3600), departure: start.addingTimeInterval(31 * 3600), geography: geo)
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let before = try encoder.encode(visit)
        let window = DateInterval(start: start, duration: 86400)
        let result = GeographyTimeline.totals(samples: [], window: window, legacyVisits: [visit], cutover: start,
            activeSession: UUID(), backfillThrough: start.addingTimeInterval(-86400))
        XCTAssertEqual(result.cities[geo.cityKey], 5.5 * 3600)
        XCTAssertEqual(result.visitEstimated, 5.5 * 3600)
        XCTAssertEqual(result.covered, 5.5 * 3600)
        XCTAssertEqual(try encoder.encode(visit), before)
    }
    func testVisitFallbackKeepsDirectCityReadingsAndDoesNotDoubleCount() {
        let home = Geography(city: "Waterloo", region: "ON", country: "Canada")
        let actual = Geography(city: "Toronto", region: "ON", country: "Canada")
        let visit = Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, departure: start.addingTimeInterval(3600), geography: home)
        let session = UUID()
        let samples = [60.0, 120].map { offset in
            GeographySample(timestamp: start.addingTimeInterval(offset), received: start.addingTimeInterval(offset), latitude: 43.65, longitude: -79.38, accuracy: 5, session: session, geography: actual)
        }
        let result = GeographyTimeline.totals(samples: samples, window: DateInterval(start: start, duration: 3600), legacyVisits: [visit], cutover: start)
        XCTAssertEqual(result.cities[actual.cityKey], 60)
        XCTAssertEqual(result.cities[home.cityKey], 3540)
        XCTAssertEqual(result.visitEstimated, 3540)
        XCTAssertEqual(result.covered, 3600)
        XCTAssertEqual(result.cities.values.reduce(0, +), result.covered)
    }
    func testOngoingGeographyFallbackStopsAtDepartureEvidenceAndClipsAtMidnight() {
        let geo = Geography(city: "Waterloo", region: "ON", country: "Canada")
        let open = Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start.addingTimeInterval(-3600), geography: geo)
        let session = UUID()
        let supporting = GeographySample(timestamp: start.addingTimeInterval(3600), received: start.addingTimeInterval(3600), latitude: 43, longitude: -80, accuracy: 5, session: session, geography: geo)
        let away = GeographySample(timestamp: start.addingTimeInterval(7200), received: start.addingTimeInterval(7200), latitude: 44, longitude: -79, accuracy: 5, session: session, geography: nil)
        let result = GeographyTimeline.totals(samples: [supporting, away], window: DateInterval(start: start, duration: 86400), legacyVisits: [open], cutover: start, ongoingUntil: start.addingTimeInterval(10800))
        XCTAssertEqual(result.cities[geo.cityKey], 3600)
        XCTAssertEqual(result.visitEstimated, 3600)
        XCTAssertEqual(result.covered, 3600)
        let live = GeographyTimeline.totals(samples: [], window: DateInterval(start: start, duration: 86400), legacyVisits: [open], cutover: start, ongoingUntil: start.addingTimeInterval(86400 + 3600))
        XCTAssertEqual(live.cities[geo.cityKey], 86400)
    }
    func testVisitFallbackDoesNotInferTravelCitiesFromEndpoints() {
        let home = Geography(city: "Waterloo", region: "ON", country: "Canada")
        let work = Geography(city: "Toronto", region: "ON", country: "Canada")
        let visits = [Visit(latitude: 43, longitude: -80, accuracy: 10, arrival: start, departure: start.addingTimeInterval(600), geography: home),
                      Visit(latitude: 44, longitude: -79, accuracy: 10, arrival: start.addingTimeInterval(1800), departure: start.addingTimeInterval(2400), geography: work)]
        let result = GeographyTimeline.totals(samples: [], window: DateInterval(start: start, duration: 3600), legacyVisits: visits, cutover: start)
        XCTAssertEqual(result.covered, 1200)
        XCTAssertEqual(result.missing, 2400)
        XCTAssertEqual(result.cities[home.cityKey], 600)
        XCTAssertEqual(result.cities[work.cityKey], 600)
    }
    func testCompletedVisitFallbackContinuesBeyondOldRepairCutoff() {
        let v = Replay.day(start: start).0
        let samples = Replay.geography(start: start)
        let cutoff = start.addingTimeInterval(14400)
        let t = GeographyTimeline.totals(samples: samples, window: DateInterval(start: start, duration: 28800), legacyVisits: v, cutover: start, backfillThrough: cutoff)
        XCTAssertEqual(t.covered, 28800)
        XCTAssertEqual(t.visitEstimated, 25200)
        XCTAssertEqual(t.cities.values.reduce(0, +), t.covered)
        XCTAssertEqual(t.countries.values.reduce(0, +), t.covered)
        XCTAssertEqual(t.missing, 0)
    }
    func testSuggestedNameReusesExistingPlaceBeyondOldFiftyMeterLimit() {
        var visits = [Visit(latitude: 1, longitude: 1, accuracy: 500, arrival: start)]
        let saved = SavedPlace(name: "Kitchener Station", latitude: 0, longitude: 0, radius: 150)
        var places = [saved]
        let suggestion = PlaceSuggestion(name: "  kitchener   STATION ", address: "Station", latitude: 1, longitude: 1, distance: 0, applePlaceID: "station-id")
        XCTAssertTrue(PlaceSuggestions.confirm(suggestion, visitID: visits[0].id, radius: 500, visits: &visits, places: &places))
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(visits[0].manualPlaceID, saved.id)
        XCTAssertEqual(places[0].radius, 150)
        XCTAssertEqual(places[0].latitude, 0)
        XCTAssertEqual(places[0].applePlaceID, "station-id")
        XCTAssertEqual(places[0].name, "Kitchener Station")
    }
    func testCustomDuplicateNameRejectedWithoutMutatingVisit() {
        var visits = Replay.day(start: start).0
        var places = [SavedPlace(name: "Union Station", latitude: 1, longitude: 1, radius: 150)]
        let result = PlaceNaming.saveCustom(name: " UNION   station ", visitID: visits[0].id, radius: 900, visits: &visits, places: &places)
        XCTAssertEqual(result, .duplicate(places[0].id))
        XCTAssertEqual(places.count, 1)
        XCTAssertNil(visits[0].manualPlaceID)
        XCTAssertEqual(PlaceNaming.saveCustom(name: "New place", visitID: visits[0].id, radius: 150, visits: &visits, places: &places), .saved(places.last!.id))
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(visits[0].manualPlaceID, places[1].id)
    }
    func testSavingRadiusUpdatesExistingPlaceAndKeepsCurrentVisitAssigned() throws {
        let place = SavedPlace(name: "Home", latitude: 43.47, longitude: -80.5, radius: 150)
        var places = [place]
        var visits = [Visit(latitude: 43.4708, longitude: -80.5, accuracy: 10, arrival: start, departure: start.addingTimeInterval(3600))]
        let original = visits[0]
        XCTAssertEqual(Matching.place(original, in: places), .assigned(place.id))
        XCTAssertTrue(PlaceNaming.saveRadius(25, placeID: place.id, visitID: original.id, visits: &visits, places: &places))
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(places[0].id, place.id)
        XCTAssertEqual(places[0].name, place.name)
        XCTAssertEqual(places[0].latitude, place.latitude)
        XCTAssertEqual(places[0].longitude, place.longitude)
        XCTAssertEqual(places[0].radius, 25)
        XCTAssertEqual(visits[0].arrival, original.arrival)
        XCTAssertEqual(visits[0].departure, original.departure)
        XCTAssertEqual(Matching.place(visits[0], in: places), .assigned(place.id))
        let decoded = try JSONDecoder().decode([SavedPlace].self, from: JSONEncoder().encode(places))
        XCTAssertEqual(decoded[0].radius, 25)
    }
    func testSavingRadiusRejectsInvalidDraftAndUnrelatedPlace() {
        let place = SavedPlace(name: "Home", latitude: 43.47, longitude: -80.5, radius: 150)
        let other = SavedPlace(name: "Work", latitude: 43.64, longitude: -79.38, radius: 150)
        var places = [place, other]
        var visits = [Visit(latitude: place.latitude, longitude: place.longitude, accuracy: 10, arrival: start)]
        for value in [Double.nan, .infinity, 0, 1001] {
            XCTAssertFalse(PlaceNaming.saveRadius(value, placeID: place.id, visitID: visits[0].id, visits: &visits, places: &places))
        }
        XCTAssertFalse(PlaceNaming.saveRadius(200, placeID: other.id, visitID: visits[0].id, visits: &visits, places: &places))
        XCTAssertEqual(places.map(\.radius), [150, 150])
        XCTAssertNil(visits[0].manualPlaceID)
    }
    func testDuplicatePlaceRepairPreservesTimeAndRedirectsAssignments() {
        var visits = Replay.day(start: start).0
        let a = SavedPlace(name: "Union Station", latitude: 0, longitude: 0, radius: 100)
        let b = SavedPlace(name: "union station", latitude: 1, longitude: 1, radius: 200)
        visits[0].manualPlaceID = a.id; visits[1].manualPlaceID = b.id
        var archive = Archive(visits: visits, places: [a,b], repairVersion: 1)
        PlaceNaming.repair(&archive)
        XCTAssertEqual(archive.places.count, 1)
        XCTAssertEqual(archive.places[0].id, a.id)
        XCTAssertEqual(archive.visits.map(\.manualPlaceID), [a.id,a.id])
        XCTAssertEqual(archive.supersededPlaces?.first?.id, b.id)
        let t = Aggregation.totals(visits: archive.visits, places: archive.places, window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(t.places["Union Station"], 28800)
        PlaceNaming.repair(&archive)
        XCTAssertEqual(archive.supersededPlaces?.count, 1)
        XCTAssertEqual(archive.repairVersion, 2)
    }
    func testApplePlaceIdentityReusesCustomName() {
        var visits = [Visit(latitude: 1, longitude: 1, accuracy: 500, arrival: start)]
        let saved = SavedPlace(name: "My station", latitude: 0, longitude: 0, radius: 150, applePlaceID: "station-id")
        var places = [saved]
        let suggestion = PlaceSuggestion(name: "Official Station", address: "Station", latitude: 1, longitude: 1, distance: 0, applePlaceID: "station-id")
        XCTAssertTrue(PlaceSuggestions.confirm(suggestion, visitID: visits[0].id, radius: 500, visits: &visits, places: &places))
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(places[0].name, "My station")
        XCTAssertEqual(visits[0].manualPlaceID, saved.id)
    }
    func testEmptyAndUnknownArrival() {
        let v = Visit(latitude: 0, longitude: 0, accuracy: 10, departure: start.addingTimeInterval(3600))
        let t = Aggregation.totals(visits: [v], places: [], window: DateInterval(start: start, duration: 86400))
        XCTAssertEqual(t.tracked, 0)
        XCTAssertEqual(t.missing, 86400)
    }
}
