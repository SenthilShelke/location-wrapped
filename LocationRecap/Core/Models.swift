import Foundation

struct Geography: Codable, Equatable {
    var city: String?
    var region: String?
    var country: String?
    var countryCode: String?
    var countryKey: String { country ?? "Unknown country" }
    var continentKey: String {
        let code = countryCode ?? Self.countryCodes[country?.lowercased() ?? ""]
        guard let code, let continent = Locale.Region(code).continent else { return "Unknown continent" }
        // Foundation groups the Americas together; split using its subcontinent.
        if continent.identifier == "019" {
            return Locale.Region(code).containingRegion?.identifier == "005" ? "South America" : "North America"
        }
        return Locale(identifier: "en").localizedString(forRegionCode: continent.identifier) ?? "Unknown continent"
    }
    private static let countryCodes: [String: String] = {
        var result: [String: String] = [:]
        for region in Locale.Region.isoRegions {
            for locale in [Locale(identifier: "en"), Locale.current] {
                if let name = locale.localizedString(forRegionCode: region.identifier) { result[name.lowercased()] = region.identifier }
            }
            result[region.identifier.lowercased()] = region.identifier
        }
        return result
    }()
    var cityKey: String { [city ?? "Unknown city", region ?? "Unknown region", country ?? "Unknown country"].joined(separator: ", ") }
    var regionKey: String { [region ?? "Unknown region", country ?? "Unknown country"].joined(separator: ", ") }
}
struct Observation: Codable, Identifiable {
    var id = UUID()
    var received: Date
    var latitude: Double
    var longitude: Double
    var accuracy: Double
    var arrival: Date?
    var departure: Date?
    var source: String
}
struct Visit: Codable, Identifiable {
    var id = UUID()
    var latitude: Double
    var longitude: Double
    var accuracy: Double
    var arrival: Date?
    var departure: Date?
    var geography: Geography?
    var manualPlaceID: UUID?
    var manualUnassigned = false
    var isMiscellaneous: Bool?
}
struct SavedPlace: Codable, Identifiable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var radius: Double
    var applePlaceID: String?
    var tags: [String]?
    var isHome: Bool?
}
enum VisitAssignment: Hashable {
    case automatic, unassigned, miscellaneous, home, place(UUID)
    static func selection(for visit: Visit) -> Self {
        if visit.isMiscellaneous == true { return .miscellaneous }
        if visit.manualUnassigned { return .unassigned }
        if let id = visit.manualPlaceID { return .place(id) }
        return .automatic
    }
    static func apply(_ selection: Self, to visit: inout Visit) {
        visit.isMiscellaneous = selection == .miscellaneous ? true : nil
        visit.manualUnassigned = selection == .unassigned
        if case .place(let id) = selection { visit.manualPlaceID = id }
        else { visit.manualPlaceID = nil }
    }
}
enum PlaceMatch: Equatable { case assigned(UUID), ambiguous, none, miscellaneous }
enum Matching {
    static func distance(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        let p = Double.pi / 180
        let x = pow(sin((c-a)*p/2), 2) + cos(a*p)*cos(c*p)*pow(sin((d-b)*p/2), 2)
        return 6_371_000 * 2 * atan2(sqrt(x), sqrt(max(0, 1-x)))
    }
    static func place(_ visit: Visit, in places: [SavedPlace]) -> PlaceMatch {
        if visit.isMiscellaneous == true { return .miscellaneous }
        if visit.manualUnassigned { return .none }
        if let id = visit.manualPlaceID { return .assigned(id) }
        guard visit.accuracy >= 0 else { return .ambiguous }
        let possible = places.filter { distance(visit.latitude, visit.longitude, $0.latitude, $0.longitude) <= $0.radius + visit.accuracy }
        guard !possible.isEmpty else { return .none }
        if possible.count == 1, let p = possible.first,
           distance(visit.latitude, visit.longitude, p.latitude, p.longitude) + visit.accuracy <= p.radius { return .assigned(p.id) }
        return .ambiguous
    }
}
enum Reconciliation {
    static func ingest(_ event: Observation, into visits: inout [Visit]) {
        if let i = visits.firstIndex(where: { $0.arrival == event.arrival && event.arrival != nil }) {
            // Arrival timestamps identify updates even when Apple's coordinate changes.
            // Never let a delayed arrival-only callback erase a completed departure.
            if event.departure != nil || visits[i].departure == nil {
                if Matching.distance(visits[i].latitude, visits[i].longitude, event.latitude, event.longitude) > 10 { visits[i].geography = nil }
                visits[i].latitude = event.latitude
                visits[i].longitude = event.longitude
                visits[i].accuracy = event.accuracy
            }
            if let departure = event.departure { visits[i].departure = departure }
            return
        }
        visits.append(Visit(latitude: event.latitude, longitude: event.longitude, accuracy: event.accuracy, arrival: event.arrival, departure: event.departure))
    }
    static func canonical(_ visits: [Visit]) -> [Visit] {
        var result: [Visit] = []
        for visit in visits {
            guard let arrival = visit.arrival, let i = result.firstIndex(where: { $0.arrival == arrival }) else { result.append(visit); continue }
            // Keep the completed record's identity and manual decision. Unmerged
            // originals remain in the repair archive for inspection.
            let preferNew = (result[i].departure == nil && visit.departure != nil) ||
                (result[i].departure != nil && visit.departure != nil && visit.departure! > result[i].departure!)
            if preferNew { result[i] = visit }
        }
        return result.sorted {
            let a = $0.arrival ?? $0.departure ?? .distantPast
            let b = $1.arrival ?? $1.departure ?? .distantPast
            return a == b ? $0.id.uuidString < $1.id.uuidString : a < b
        }
    }
    static func repair(_ archive: inout Archive, at now: Date) {
        guard (archive.repairVersion ?? 0) < 1 else { return }
        let canonicalVisits = canonical(archive.visits)
        let retained = Set(canonicalVisits.map(\.id))
        archive.supersededVisits = (archive.supersededVisits ?? []) + archive.visits.filter { !retained.contains($0.id) }
        archive.visits = canonicalVisits
        // Replay complete raw observations to recover refined coordinates without
        // replacing the chosen record's manually confirmed place.
        for event in archive.observations.sorted(by: { $0.received < $1.received }) where event.departure != nil && event.arrival != nil {
            ingest(event, into: &archive.visits)
        }
        archive.geographyBackfillThrough = now
        archive.repairVersion = 1
    }
}
struct Totals {
    var elapsed: TimeInterval
    var tracked: TimeInterval = 0
    var ongoing: TimeInterval = 0
    var ongoingPlaces: Set<String> = []
    var cities: [String: TimeInterval] = [:]
    var regions: [String: TimeInterval] = [:]
    var countries: [String: TimeInterval] = [:]
    var continents: [String: TimeInterval] = [:]
    var places: [String: TimeInterval] = [:]
    var tags: [String: TimeInterval] = [:]
    var savedPlaceSeconds: [UUID: TimeInterval] = [:]
    var savedPlaceVisitIDs: [UUID: Set<UUID>] = [:]
    var travel: TimeInterval = 0
    var includesTravel = false
    var accounted: TimeInterval { tracked + (includesTravel ? travel : 0) }
    var missing: TimeInterval { max(0, elapsed - tracked - travel) }
}
enum PeriodGrain: String, CaseIterable, Identifiable {
    case day = "Day", week = "Week", month = "Month", year = "Year"
    var id: String { rawValue }
    var component: Calendar.Component {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        case .year: return .year
        }
    }
    static func calendar(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        return calendar
    }
    func interval(containing date: Date, timeZone: TimeZone = .current) -> DateInterval {
        Self.calendar(timeZone: timeZone).dateInterval(of: component, for: date)!
    }
    func shifted(from date: Date, by count: Int, timeZone: TimeZone = .current) -> Date {
        let start = interval(containing: date, timeZone: timeZone).start
        return Self.calendar(timeZone: timeZone).date(byAdding: component, value: count, to: start)!
    }
}
enum Aggregation {
    static func window(now: Date, weekly: Bool, timeZone: TimeZone = .current) -> DateInterval {
        window(containing: now, grain: weekly ? .week : .day, now: now, timeZone: timeZone)
    }
    static func window(containing date: Date, grain: PeriodGrain, now: Date, timeZone: TimeZone = .current) -> DateInterval {
        let period = grain.interval(containing: date, timeZone: timeZone)
        // Historical periods are complete; the current period only includes elapsed time.
        return DateInterval(start: period.start, end: max(period.start, min(period.end, now)))
    }
    // Infer bounded gaps only. An open arrival can end travel, but never starts it.
    // Subtract all observed stays (including open stays) and union duplicate gaps.
    static func travelIntervals(visits: [Visit], window: DateInterval) -> [DateInterval] {
        let valid = Reconciliation.canonical(visits).filter { v in
            if let a = v.arrival, let d = v.departure { return d > a }
            return true
        }
        let arrivals = valid.compactMap(\.arrival).sorted()
        let candidates: [DateInterval] = valid.compactMap { v in
            guard let d = v.departure, let a = arrivals.first(where: { $0 >= d }), a > d else { return nil }
            let start = max(d, window.start), end = min(a, window.end)
            return end > start ? DateInterval(start: start, end: end) : nil
        }
        guard !candidates.isEmpty else { return [] }
        let stays: [DateInterval] = valid.compactMap { v in
            guard let a = v.arrival else { return nil }
            let nextArrival = arrivals.first(where: { $0 > a })
            let inferredEnd = v.departure ?? nextArrival ?? window.end
            let start = max(a, window.start), end = min(inferredEnd, window.end)
            return end > start ? DateInterval(start: start, end: end) : nil
        }
        let edges = Set((candidates + stays).flatMap { [$0.start, $0.end] }).sorted()
        var result: [DateInterval] = []
        for i in 0..<(edges.count - 1) {
            let start = edges[i], end = edges[i+1]
            guard candidates.contains(where: { $0.start < end && $0.end > start }),
                  !stays.contains(where: { $0.start < end && $0.end > start }) else { continue }
            if let last = result.last, last.end == start {
                result[result.count - 1] = DateInterval(start: last.start, end: end)
            } else { result.append(DateInterval(start: start, end: end)) }
        }
        return result
    }
    static func ongoingVisit(visits: [Visit], now: Date, samples: [GeographySample] = []) -> Visit? {
        let eligible = visits.filter { ($0.arrival ?? .distantFuture) <= now }
        guard let latest = eligible.compactMap(\.arrival).max(),
              !eligible.contains(where: { $0.arrival == latest && $0.departure != nil }) else { return nil }
        guard let visit = eligible.first(where: { $0.arrival == latest && $0.departure == nil }),
              departureEvidence(for: visit, samples: samples, now: now) == nil else { return nil }
        return visit
    }
    // Independent readings can disprove a live visit without supplying Apple's
    // departure timestamp. Ignore noisy/invalid fixes and use an uncertainty
    // margin, not a saved-place circle (which is only an assignment rule).
    private static func visitReadings(_ visit: Visit, samples: [GeographySample], now: Date) -> [GeographySample] {
        guard let arrival = visit.arrival, visit.accuracy.isFinite, visit.accuracy >= 0,
              visit.latitude.isFinite, visit.longitude.isFinite,
              (-90...90).contains(visit.latitude), (-180...180).contains(visit.longitude) else { return [] }
        return samples.filter {
            $0.timestamp >= arrival && $0.timestamp <= now && $0.received <= now &&
            $0.accuracy.isFinite && $0.accuracy >= 0 && $0.accuracy <= 100 &&
            $0.latitude.isFinite && $0.longitude.isFinite &&
            (-90...90).contains($0.latitude) && (-180...180).contains($0.longitude)
        }.sorted { $0.timestamp < $1.timestamp }
    }
    static func departureEvidence(for visit: Visit, samples: [GeographySample], now: Date) -> Date? {
        let radius = max(150, visit.accuracy + 100)
        return visitReadings(visit, samples: samples, now: now).first {
            Matching.distance(visit.latitude, visit.longitude, $0.latitude, $0.longitude) - $0.accuracy > radius
        }?.timestamp
    }
    static func estimatedVisitEnd(for visit: Visit, samples: [GeographySample], now: Date) -> Date {
        guard let away = departureEvidence(for: visit, samples: samples, now: now) else { return now }
        let radius = max(150, visit.accuracy + 100)
        // The interval between the last supporting fix and the away fix is
        // unknown. Never fabricate a departure or resume this visit on return.
        return visitReadings(visit, samples: samples, now: now).last {
            $0.timestamp < away && Matching.distance(visit.latitude, visit.longitude, $0.latitude, $0.longitude) + $0.accuracy <= radius
        }?.timestamp ?? visit.arrival ?? now
    }
    static func totals(visits: [Visit], places: [SavedPlace], window: DateInterval, includeTravel: Bool = false, ongoingUntil: Date? = nil, samples: [GeographySample] = []) -> Totals {
        var input = visits
        var ongoingID: UUID?
        if let now = ongoingUntil, let open = ongoingVisit(visits: visits, now: now), let index = input.firstIndex(where: { $0.id == open.id }), now > open.arrival! {
            input[index].departure = estimatedVisitEnd(for: open, samples: samples, now: now)
            ongoingID = open.id
        }
        let usable = input.filter { v in
            guard let a = v.arrival, let d = v.departure else { return false }
            return d > a && d > window.start && a < window.end
        }
        let edges = Set(usable.flatMap { [max($0.arrival!, window.start), min($0.departure!, window.end)] }).sorted()
        var result = Totals(elapsed: window.duration)
        result.includesTravel = includeTravel
        result.travel = travelIntervals(visits: visits, window: window).reduce(0) { $0 + $1.duration }
        guard edges.count > 1 else { return result }
        let tagNames = Dictionary(uniqueKeysWithValues: PlaceTags.names(in: places).map { (PlaceNaming.key($0), $0) })
        for i in 0..<(edges.count-1) {
            let a = edges[i], b = edges[i+1]
            let active = usable.filter { $0.arrival! < b && $0.departure! > a }
            guard !active.isEmpty else { continue }
            let seconds = b.timeIntervalSince(a)
            result.tracked += seconds
            let isOngoing = active.contains { $0.id == ongoingID } && !active.contains { $0.id != ongoingID }
            if isOngoing { result.ongoing += seconds }
            func consensus(_ labels: [String]) -> String { Set(labels).count == 1 ? labels[0] : "Unknown · conflicting visits" }
            let city = consensus(active.map { $0.geography?.cityKey ?? "Unknown geography" })
            let region = consensus(active.map { $0.geography?.regionKey ?? "Unknown geography" })
            let place = consensus(active.map { v in
                switch Matching.place(v, in: places) {
                case .miscellaneous: return "Miscellaneous"
                case .none: return "No saved place"
                case .ambiguous: return "Ambiguous place"
                case .assigned(let id): return places.first(where: { $0.id == id })?.name ?? "Unknown place"
                }
            })
            result.cities[city, default: 0] += seconds
            result.regions[region, default: 0] += seconds
            result.countries[consensus(active.map { $0.geography?.countryKey ?? "Unknown country" }), default: 0] += seconds
            result.continents[consensus(active.map { $0.geography?.continentKey ?? "Unknown continent" }), default: 0] += seconds
            result.places[place, default: 0] += seconds
            let assignedIDs = active.compactMap { v -> UUID? in
                if case .assigned(let id) = Matching.place(v, in: places), places.contains(where: { $0.id == id }) { return id }
                return nil
            }
            if assignedIDs.count == active.count, Set(assignedIDs).count == 1, let id = assignedIDs.first {
                result.savedPlaceSeconds[id, default: 0] += seconds
                result.savedPlaceVisitIDs[id, default: []].formUnion(active.map(\.id))
                if let saved = places.first(where: { $0.id == id }) {
                    for tag in Set((saved.tags ?? []).map { PlaceNaming.key($0) }) {
                        if let name = tagNames[tag] { result.tags[name, default: 0] += seconds }
                    }
                }
            }
            if isOngoing { result.ongoingPlaces.insert(place) }
        }
        return result
    }
}
enum Replay {
    static func day(start: Date) -> ([Visit], [SavedPlace]) {
        let gym = SavedPlace(name: "Gym", latitude: 43.65, longitude: -79.38, radius: 150)
        let geo = Geography(city: "Toronto", region: "Ontario", country: "Canada")
        return ([Visit(latitude: 43.65, longitude: -79.38, accuracy: 10, arrival: start, departure: start.addingTimeInterval(7200), geography: geo), Visit(latitude: 43.7, longitude: -79.4, accuracy: 10, arrival: start.addingTimeInterval(7200), departure: start.addingTimeInterval(28800), geography: geo)], [gym])
    }
    static func travel(start: Date) -> [Visit] {
        [Visit(latitude: 43.65, longitude: -79.38, accuracy: 20, arrival: start, departure: start.addingTimeInterval(7200), geography: Geography(city: "Toronto", region: "Ontario", country: "Canada")), Visit(latitude: 51.5, longitude: -0.12, accuracy: 20, arrival: start.addingTimeInterval(36000), departure: start.addingTimeInterval(50400), geography: Geography(city: "London", region: "England", country: "United Kingdom"))]
    }
}

protocol VisitGeocoder {
    func resolve(latitude: Double, longitude: Double) async throws -> Geography
}
struct StubGeocoder: VisitGeocoder {
    var result: Result<Geography, Error>
    func resolve(latitude: Double, longitude: Double) async throws -> Geography { try result.get() }
}

struct PlaceSuggestion: Identifiable {
    var id = UUID()
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double
    var distance: Double
    var applePlaceID: String?
}
enum PlaceSuggestions {
    static func existingPlace(for suggestion: PlaceSuggestion, in places: [SavedPlace]) -> SavedPlace? {
        places.first {
            (suggestion.applePlaceID != nil && $0.applePlaceID == suggestion.applePlaceID) ||
            PlaceNaming.key($0.name) == PlaceNaming.key(suggestion.name)
        }
    }
    static func canSuggest(_ visit: Visit, places: [SavedPlace]) -> Bool {
        guard visit.manualPlaceID == nil, !visit.manualUnassigned, visit.isMiscellaneous != true else { return false }
        if case .assigned = Matching.place(visit, in: places) { return false }
        return true
    }
    // A confirmation cannot overwrite an existing manual decision or edit a saved circle.
    @discardableResult static func confirm(_ suggestion: PlaceSuggestion, visitID: UUID, radius: Double, circle: PlaceCircle? = nil, visits: inout [Visit], places: inout [SavedPlace]) -> Bool {
        guard let index = visits.firstIndex(where: { $0.id == visitID }), canSuggest(visits[index], places: places) else { return false }
        let existing = existingPlace(for: suggestion, in: places)
        let chosen = circle ?? PlaceCircle(latitude: suggestion.latitude, longitude: suggestion.longitude, radius: radius)
        guard chosen.isValid else { return false }
        let place = existing ?? SavedPlace(name: suggestion.name, latitude: chosen.latitude, longitude: chosen.longitude, radius: chosen.radius, applePlaceID: suggestion.applePlaceID)
        if existing == nil { places.append(place) }
        else if let i = places.firstIndex(where: { $0.id == place.id }), places[i].applePlaceID == nil {
            places[i].applePlaceID = suggestion.applePlaceID
        }
        visits[index].manualPlaceID = place.id
        visits[index].manualUnassigned = false
        visits[index].isMiscellaneous = nil
        return true
    }
}

// Independent geography observations; never converted to visits.
struct GeographySample: Codable, Identifiable {
    var id = UUID()
    var timestamp: Date
    var received: Date
    var latitude: Double
    var longitude: Double
    var accuracy: Double
    var session: UUID
    var geography: Geography?
}
/// Recorded travel traces only: no directions lookup or invented links across gaps.
enum TravelPath {
    static func cycledSelection(_ current: String?, ids: [String], step: Int) -> String? {
        let count = ids.count + 1
        let index = current.flatMap { ids.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        let next = ((index + step) % count + count) % count
        return next == 0 ? nil : ids[next - 1]
    }
    static func screenDistance(x: Double, y: Double, ax: Double, ay: Double, bx: Double, by: Double) -> Double {
        let dx = bx - ax, dy = by - ay, lengthSquared = dx * dx + dy * dy
        let t = lengthSquared > 0 ? max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / lengthSquared)) : 0
        return hypot(x - (ax + t * dx), y - (ay + t * dy))
    }
    static func segments(visits: [Visit], samples: [GeographySample], window: DateInterval, precise: Bool = false) -> [[GeographySample]] {
        let intervals = Aggregation.travelIntervals(visits: visits, window: window)
        let ordered = samples.filter { $0.timestamp >= window.start && $0.timestamp <= window.end }.sorted { $0.timestamp < $1.timestamp }
        var index = 0
        var result: [[GeographySample]] = []
        for interval in intervals {
            var run: [GeographySample] = []
            func flush() {
                if run.count > 1 { result.append(run) }
                run = []
            }
            while index < ordered.count && ordered[index].timestamp < interval.start { index += 1 }
            while index < ordered.count && ordered[index].timestamp <= interval.end {
                let sample = ordered[index]
                index += 1
                guard sample.latitude.isFinite, sample.longitude.isFinite,
                      abs(sample.latitude) <= 90, abs(sample.longitude) <= 180,
                      sample.accuracy.isFinite, sample.accuracy >= 0, sample.accuracy <= (precise ? 35 : 250),
                      sample.received >= sample.timestamp else { flush(); continue }
                if let last = run.last {
                    let gap = sample.timestamp.timeIntervalSince(last.timestamp)
                    if gap == 0 { continue }
                    let speed = Matching.distance(last.latitude, last.longitude, sample.latitude, sample.longitude) / gap
                    let distance = Matching.distance(last.latitude, last.longitude, sample.latitude, sample.longitude)
                    if sample.session != last.session || gap > (precise ? 20 : 15 * 60) || speed > 100 || (precise && distance > 200) { flush() }
                }
                run.append(sample)
            }
            flush()
        }
        return result
    }
}
struct TravelTrip: Identifiable {
    var id: String { "\(interval.start.timeIntervalSince1970)-\(interval.end.timeIntervalSince1970)" }
    let interval: DateInterval
    let origin: String
    let destination: String
    let ordinal: Int
    let segments: [[GeographySample]]
    var destinationLatitude: Double? = nil
    var destinationLongitude: Double? = nil
    var title: String { "\(origin) → \(destination)" }
}
extension TravelPath {
    static func trips(visits: [Visit], places: [SavedPlace], samples: [GeographySample], window: DateInterval) -> [TravelTrip] {
        let canonical = Reconciliation.canonical(visits)
        let intervals = Aggregation.travelIntervals(visits: canonical, window: window)
        let segments = segments(visits: canonical, samples: samples, window: window, precise: true)
        func name(_ visit: Visit?) -> String {
            guard let visit else { return "Visit" }
            if case .assigned(let id) = Matching.place(visit, in: places), let place = places.first(where: { $0.id == id }) { return place.name }
            return visit.isMiscellaneous == true ? "Miscellaneous" : "Unnamed visit"
        }
        return intervals.enumerated().map { index, interval in
            let origin = canonical.filter { ($0.departure ?? .distantFuture) <= interval.start }.max { $0.departure! < $1.departure! }
            let destination = canonical.filter { ($0.arrival ?? .distantPast) >= interval.end }.min { $0.arrival! < $1.arrival! }
            let paths = segments.filter { ($0.first?.timestamp ?? .distantPast) >= interval.start && ($0.last?.timestamp ?? .distantFuture) <= interval.end }
            return TravelTrip(interval: interval, origin: name(origin), destination: name(destination), ordinal: index, segments: paths, destinationLatitude: destination?.latitude, destinationLongitude: destination?.longitude)
        }
    }
}
/// Distance-based replay of a single supported segment. Separate segments are
/// never concatenated, so playback cannot invent movement across a GPS gap.
struct PathReplayGeometry {
    struct Position {
        let latitude: Double
        let longitude: Double
        let bearing: Double
        let segmentIndex: Int
        let segmentFraction: Double
    }
    let samples: [GeographySample]
    let cumulative: [Double]
    var distance: Double { cumulative.last ?? 0 }
    var duration: Double { min(30, max(6, distance / 150)) }
    init(samples: [GeographySample]) {
        self.samples = samples
        var sums: [Double] = []
        var length = 0.0
        for i in samples.indices {
            if i > 0 { length += Matching.distance(samples[i - 1].latitude, samples[i - 1].longitude, samples[i].latitude, samples[i].longitude) }
            sums.append(length)
        }
        cumulative = sums
    }
    static func eased(_ progress: Double) -> Double {
        let p = max(0, min(1, progress))
        return p * p * (3 - 2 * p)
    }
    private static func zoomEased(_ progress: Double) -> Double {
        let t = max(0, min(1, progress)), shoulder = 0.85
        if t <= shoulder { return pow(t, 2.5) }
        // Match value and slope at the accelerating curve, then gently settle
        // its final 15% to zero zoom velocity at the boundary/visit.
        let u = (t - shoulder) / (1 - shoulder)
        let a = pow(shoulder, 2.5), slope = 2.5 * pow(shoulder, 1.5) * (1 - shoulder)
        return (2*u*u*u - 3*u*u + 1) * a + (u*u*u - 2*u*u + u) * slope + (-2*u*u*u + 3*u*u)
    }
    static func cameraDistance(progress: Double, close: Double, departure: Double, arrival: Double) -> Double {
        let p = max(0, min(1, progress)), near = max(1, close)
        let boundary = 0.3
        let a: Double, b: Double, amount: Double
        if p < boundary { a = max(near, departure); b = near; amount = zoomEased(p / boundary) }
        else if p > 1 - boundary { a = near; b = max(near, arrival); amount = zoomEased((p - (1 - boundary)) / boundary) }
        else { return near }
        // Zoom is perceptually logarithmic. Both transitions start gently and
        // increase their rate while marker motion accelerates/decelerates.
        return exp(log(a) + (log(b) - log(a)) * amount)
    }
    func position(progress: Double) -> Position? {
        guard samples.count >= 2, distance > 0 else { return nil }
        let target = Self.eased(progress) * distance
        var low = 1, high = cumulative.count - 1
        while low < high {
            let mid = (low + high) / 2
            if cumulative[mid] < target { low = mid + 1 } else { high = mid }
        }
        let a = samples[low - 1], b = samples[low]
        let length = cumulative[low] - cumulative[low - 1]
        let t = length > 0 ? max(0, min(1, (target - cumulative[low - 1]) / length)) : 0
        // Interpolate across the short longitude arc at the date line.
        var delta = b.longitude - a.longitude
        if delta > 180 { delta -= 360 }; if delta < -180 { delta += 360 }
        var longitude = a.longitude + delta * t
        if longitude > 180 { longitude -= 360 }; if longitude < -180 { longitude += 360 }
        let radians = Double.pi / 180
        let y = sin(delta * radians) * cos(b.latitude * radians)
        let x = cos(a.latitude * radians) * sin(b.latitude * radians) - sin(a.latitude * radians) * cos(b.latitude * radians) * cos(delta * radians)
        return Position(latitude: a.latitude + (b.latitude - a.latitude) * t, longitude: longitude,
                        bearing: atan2(y, x) / radians, segmentIndex: low - 1, segmentFraction: t)
    }
}
/// Camera ownership is independent of playback time. Explicit Free/Follow
/// actions change ownership; returning to follow retains the browsed zoom.
struct PathReplayCameraControl {
    private(set) var follows = true
    private(set) var zoomScale = 1.0
    mutating func toggleFollowing(observedDistance: Double, cinematicDistance: Double) {
        if follows { browse() }
        else { follow(observedDistance: observedDistance, cinematicDistance: cinematicDistance) }
    }
    mutating func browse() { follows = false }
    mutating func adjustZoom(observedDistance: Double, cinematicDistance: Double) {
        guard observedDistance.isFinite, cinematicDistance.isFinite, observedDistance > 0, cinematicDistance > 0 else { return }
        zoomScale = max(0.05, min(1000, observedDistance / cinematicDistance))
    }
    mutating func follow(observedDistance: Double, cinematicDistance: Double) {
        adjustZoom(observedDistance: observedDistance, cinematicDistance: cinematicDistance)
        follows = true
    }
}
/// Replay camera updates wait until the fullscreen transition has finished
/// and the drawable size has remained stable. This never advances replay time.
struct PathReplayLayoutGate {
    private var width = 0.0
    private var height = 0.0
    private var changedAt = 0.0
    private var notBefore = 0.0
    mutating func restart(at time: Double) { notBefore = time + 0.55 }
    mutating func observe(width: Double, height: Double, at time: Double) {
        guard width.isFinite, height.isFinite, time.isFinite else { return }
        if abs(self.width - width) > 0.1 || abs(self.height - height) > 0.1 {
            self.width = width; self.height = height; changedAt = time
        }
    }
    func ready(at time: Double) -> Bool {
        width > 0 && height > 0 && time.isFinite && time >= notBefore && time - changedAt >= 0.15
    }
}
/// A pauseable virtual clock; speed changes affect future deltas only.
struct PathReplayClock {
    private(set) var elapsed = 0.0
    private var lastWallTime: Double?
    mutating func tick(at time: Double, speed: Int) -> Double {
        guard time.isFinite else { return elapsed }
        if let lastWallTime { elapsed += max(0, time - lastWallTime) * Double(max(1, min(5, speed))) }
        lastWallTime = max(lastWallTime ?? time, time)
        return elapsed
    }
    mutating func pause() { lastWallTime = nil }
    mutating func nextPhase() { elapsed = 0 }
}
/// Pure capture policy: high accuracy while moving, back off after two minutes
/// of supporting stationary readings. No motion permission or timers polling GPS.
struct RouteCapturePolicy {
    private(set) var moving = true
    private(set) var poorSignal = false
    private var unavailableSince: Date?
    private var anchor: GeographySample?
    private var stationarySince: Date?
    private var lastTimestamp: Date?
    mutating func reset() { self = Self() }
    mutating func signalUnavailable() { moving = false; poorSignal = true; stationarySince = nil }
    mutating func observe(_ sample: GeographySample, speed: Double) {
        guard sample.accuracy.isFinite, sample.accuracy >= 0 else { return }
        if let lastTimestamp, sample.timestamp <= lastTimestamp { return }
        lastTimestamp = sample.timestamp
        if sample.accuracy > 100 {
            if unavailableSince == nil { unavailableSince = sample.timestamp }
            if sample.timestamp.timeIntervalSince(unavailableSince!) >= 120 { signalUnavailable() }
            return
        }
        unavailableSince = nil
        if poorSignal {
            guard sample.accuracy <= 35 else { return }
            poorSignal = false; moving = true; anchor = nil; stationarySince = nil
        }
        if let anchor {
            let distance = Matching.distance(anchor.latitude, anchor.longitude, sample.latitude, sample.longitude)
            if speed >= 0.8 || distance > max(25, anchor.accuracy + sample.accuracy) {
                moving = true; stationarySince = nil; self.anchor = sample; return
            }
        }
        if anchor == nil { anchor = sample }
        if stationarySince == nil { stationarySince = sample.timestamp }
        if sample.timestamp.timeIntervalSince(stationarySince!) >= 120 { moving = false }
    }
    static func shouldKeep(_ sample: GeographySample, after last: GeographySample?) -> Bool {
        guard sample.accuracy >= 0, sample.accuracy <= 35, sample.latitude.isFinite, sample.longitude.isFinite,
              abs(sample.latitude) <= 90, abs(sample.longitude) <= 180 else { return false }
        guard let last, last.session == sample.session else { return true }
        let gap = sample.timestamp.timeIntervalSince(last.timestamp)
        guard gap >= 1 else { return false }
        let distance = Matching.distance(last.latitude, last.longitude, sample.latitude, sample.longitude)
        guard distance / gap <= 100 else { return false }
        return distance >= 5 || gap >= 10
    }
}
struct GeographyTotals {
    var elapsed: TimeInterval
    var covered: TimeInterval = 0
    var cities: [String: TimeInterval] = [:]
    var regions: [String: TimeInterval] = [:]
    var countries: [String: TimeInterval] = [:]
    var continents: [String: TimeInterval] = [:]
    var stationaryEstimated: TimeInterval = 0
    var visitEstimated: TimeInterval = 0
    var missing: TimeInterval { max(0, elapsed - covered) }
}
struct StationaryStay: Codable, Identifiable {
    var id = UUID()
    var start: Date
    var confirmed: Date
    var end: Date?
    var sampleID: UUID
    var session: UUID
    var radius: Double?
}
enum GeographyAreaTracking {
    enum FixAction { case keep, replace, wait }
    // A fresh, reasonably accurate fix can establish a bounded monitored area.
    // No visits, place assignments or same-city endpoint inference are used.
    static func radius(for sample: GeographySample, now: Date, session: UUID) -> Double? {
        guard sample.session == session, sample.accuracy >= 0, sample.accuracy <= 250,
              (-10...120).contains(now.timeIntervalSince(sample.timestamp)),
              sample.latitude.isFinite, sample.longitude.isFinite,
              (-90...90).contains(sample.latitude), (-180...180).contains(sample.longitude) else { return nil }
        return max(200, min(500, sample.accuracy * 2 + 50))
    }
    static func action(for sample: GeographySample, anchor: GeographySample, radius: Double) -> FixAction {
        guard sample.session == anchor.session, sample.accuracy >= 0 else { return .wait }
        let distance = Matching.distance(sample.latitude, sample.longitude, anchor.latitude, anchor.longitude)
        if distance + sample.accuracy <= radius { return .keep }
        if sample.accuracy <= 250 || distance - sample.accuracy > radius { return .replace }
        return .wait
    }
    static func confirmInside(sample: GeographySample, radius: Double, at now: Date) -> StationaryStay {
        // Count from the actual inside-state confirmation, never from an old fix.
        StationaryStay(start: now, confirmed: now, sampleID: sample.id, session: sample.session, radius: radius)
    }
    static func repair(_ archive: inout Archive, through now: Date) {
        guard (archive.geographyAreaVersion ?? 0) < 1 else { return }
        archive.geographyBackfillThrough = max(archive.geographyBackfillThrough ?? .distantPast, now)
        archive.geographyAreaVersion = 1
    }
}
enum GeographyTimeline {
    static let maximumGap: TimeInterval = 15 * 60
    private struct Segment {
        var interval: DateInterval
        var geography: Geography?
        var priority: Int // observations, stationary evidence, historical, visit backfill
    }
    static func totals(samples: [GeographySample], window: DateInterval, legacyVisits: [Visit] = [], cutover: Date? = nil, stationary: [StationaryStay] = [], activeSession: UUID? = nil, backfillThrough: Date? = nil, ongoingUntil: Date? = nil) -> GeographyTotals {
        var result = GeographyTotals(elapsed: window.duration)
        var segments: [Segment] = []
        func add(_ start: Date, _ end: Date, _ geography: Geography?, _ priority: Int) {
            let a = max(start, window.start), b = min(end, window.end)
            if b > a { segments.append(Segment(interval: DateInterval(start: a, end: b), geography: geography, priority: (geography == nil && priority < 2) ? 4 : priority)) }
        }
        let boundary = cutover ?? window.end
        let visits = Reconciliation.canonical(legacyVisits)
        for v in visits {
            if let a = v.arrival, let d = v.departure, d > a { add(a, min(d, boundary), v.geography, 2) }
        }
        let sampleStart = max(window.start, cutover ?? window.start)
        let ordered = samples.filter { $0.accuracy >= 0 && $0.accuracy <= 1000 }.sorted { $0.timestamp < $1.timestamp }
        var unique: [GeographySample] = []
        for sample in ordered where unique.last?.timestamp != sample.timestamp { unique.append(sample) }
        if unique.count > 1 {
            for i in 0..<(unique.count - 1) {
                let a = unique[i], b = unique[i+1]
                let gap = b.timestamp.timeIntervalSince(a.timestamp)
                guard a.session == b.session, gap > 0, gap <= maximumGap else { continue }
                let midpoint = a.timestamp.addingTimeInterval(gap / 2)
                add(max(a.timestamp, sampleStart), midpoint, a.geography, 0)
                add(max(midpoint, sampleStart), b.timestamp, b.geography, 0)
            }
        }
        let byID = Dictionary(uniqueKeysWithValues: samples.map { ($0.id, $0) }.uniquedByKey())
        for stay in stationary {
            guard let sample = byID[stay.sampleID], sample.session == stay.session,
                  sample.accuracy >= 0, sample.accuracy <= 1000 else { continue }
            // Only a live monitoring session can extend a stationary estimate.
            let end = stay.end ?? (stay.session == activeSession ? window.end : stay.confirmed)
            add(max(stay.start, sampleStart), end, sample.geography, 1)
        }
        // A repair cutoff limits a one-time migration, not the lifetime of
        // geography estimates. Completed visits remain evidence for every day.
        // They only fill gaps: readings and monitored stationary intervals win.
        for visit in visits {
            guard let arrival = visit.arrival, let departure = visit.departure else { continue }
            add(max(arrival, sampleStart), departure, visit.geography, 3)
        }
        // Only the latest open visit can extend, bounded by the caller's clock
        // and independent departure evidence. Never bridge a journey or resume
        // an old open visit simply because its departure callback is missing.
        if let until = ongoingUntil ?? backfillThrough,
           let current = Aggregation.ongoingVisit(visits: visits, now: until),
           let arrival = current.arrival {
            let end = Aggregation.estimatedVisitEnd(for: current, samples: samples, now: until)
            add(max(arrival, sampleStart), end, current.geography, 3)
        }
        let edges = Set(segments.flatMap { [$0.interval.start, $0.interval.end] }).sorted()
        guard edges.count > 1 else { return result }
        for i in 0..<(edges.count - 1) {
            let a = edges[i], b = edges[i+1]
            let active = segments.filter { $0.interval.start < b && $0.interval.end > a }
            guard let priority = active.map(\.priority).min() else { continue }
            let chosen = active.filter { $0.priority == priority }
            let seconds = b.timeIntervalSince(a)
            result.covered += seconds
            if priority == 1 { result.stationaryEstimated += seconds }
            if priority == 3 { result.visitEstimated += seconds }
            func consensus(_ values: [String]) -> String { Set(values).count == 1 ? values[0] : "Unknown · conflicting evidence" }
            result.cities[consensus(chosen.map { $0.geography?.cityKey ?? "Unknown geography" }), default: 0] += seconds
            result.regions[consensus(chosen.map { $0.geography?.regionKey ?? "Unknown geography" }), default: 0] += seconds
            result.countries[consensus(chosen.map { $0.geography?.countryKey ?? "Unknown country" }), default: 0] += seconds
            result.continents[consensus(chosen.map { $0.geography?.continentKey ?? "Unknown continent" }), default: 0] += seconds
        }
        return result
    }
}
private extension Array where Element == (UUID, GeographySample) {
    func uniquedByKey() -> [(UUID, GeographySample)] {
        var seen = Set<UUID>()
        return filter { seen.insert($0.0).inserted }
    }
}

extension Replay {
    static func geography(start: Date) -> [GeographySample] {
        let session = UUID()
        return (0...60).map { minute in
            GeographySample(timestamp: start.addingTimeInterval(Double(minute) * 60), received: start.addingTimeInterval(Double(minute) * 60), latitude: 43.4, longitude: -80.5 + Double(minute) * 0.001, accuracy: 100, session: session, geography: Geography(city: minute < 30 ? "Waterloo" : "Kitchener", region: "Ontario", country: "Canada"))
        }
    }
}

struct Archive: Codable {
    var visits: [Visit] = []
    var observations: [Observation] = []
    var places: [SavedPlace] = []
    var enabled = false
    var diagnostics: [String] = []
    // Optional fields decode archives written before geography capture existed.
    var geographySamples: [GeographySample]?
    var routeSamples: [GeographySample]?
    var geographyStartedAt: Date?
    var stationaryStays: [StationaryStay]?
    var geographyBackfillThrough: Date?
    var supersededVisits: [Visit]?
    var supersededPlaces: [SavedPlace]?
    var repairVersion: Int?
    var geographyAreaVersion: Int?
    var homeRoleVersion: Int?
    var notifiedVisitIDs: [UUID]?
}

enum InsightCard: String, CaseIterable, Identifiable {
    case placesMap, summary, visits, geography, tags
    var id: String { rawValue }
    var title: String {
        switch self {
        case .placesMap: return "Your places map"
        case .summary: return "Your time, accounted for"
        case .visits: return "Visits Breakdown"
        case .geography: return "Geography Breakdown"
        case .tags: return "Tags Breakdown"
        }
    }
    static let defaults: [InsightCard] = [.placesMap, .summary, .visits, .geography]
    static func addingMapToLayout(_ previous: String) -> [InsightCard] {
        [.placesMap] + decodeLayout(previous).filter { $0 != .placesMap }
    }
    static func decodeLayout(_ value: String) -> [InsightCard] {
        if value.isEmpty { return defaults }
        if value == "none" { return [] }
        var seen = Set<InsightCard>()
        return value.split(separator: ",").compactMap { raw in
            // Older layouts had separate country/continent cards. Fold them
            // into one geography insight at the first geographic position.
            let card = (raw == "countries" || raw == "continents") ? InsightCard.geography : InsightCard(rawValue: String(raw))
            guard let card, seen.insert(card).inserted else { return nil }
            return card
        }
    }
    static func encodeLayout(_ cards: [InsightCard]) -> String {
        cards.isEmpty ? "none" : cards.map(\.rawValue).joined(separator: ",")
    }
}

enum PendingVisits {
    static func needsName(_ visit: Visit, places: [SavedPlace]) -> Bool {
        // Explicitly choosing "No saved place" is a completed user decision.
        if visit.manualUnassigned || visit.isMiscellaneous == true { return false }
        if case .assigned(let id) = Matching.place(visit, in: places),
           let place = places.first(where: { $0.id == id }),
           !place.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        return true
    }
    static func count(_ visits: [Visit], places: [SavedPlace]) -> Int {
        Set(visits.filter { needsName($0, places: places) }.map(\.id)).count
    }
}

enum PlaceTags {
    static func cleaned(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.compactMap { value in
            let name = value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            let key = PlaceNaming.key(name)
            guard !key.isEmpty, seen.insert(key).inserted else { return nil }
            return name
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
    static func names(in places: [SavedPlace]) -> [String] {
        cleaned(places.flatMap { $0.tags ?? [] })
    }
    @discardableResult static func save(_ tags: [String], placeID: UUID, places: inout [SavedPlace]) -> Bool {
        guard let index = places.firstIndex(where: { $0.id == placeID }) else { return false }
        let existing = Dictionary(uniqueKeysWithValues: names(in: places).map { (PlaceNaming.key($0), $0) })
        let values = cleaned(tags).map { existing[PlaceNaming.key($0)] ?? $0 }
        places[index].tags = values.isEmpty ? nil : values
        return true
    }
}

/// A user-confirmed saved-place circle, independent of any detected visit fix.
struct PlaceCircle: Equatable {
    var latitude: Double
    var longitude: Double
    var radius: Double
    var isValid: Bool {
        latitude.isFinite && longitude.isFinite && radius.isFinite &&
        (-90...90).contains(latitude) && (-180...180).contains(longitude) && (25...1000).contains(radius)
    }
    init(latitude: Double, longitude: Double, radius: Double) {
        self.latitude = latitude; self.longitude = longitude; self.radius = radius
    }
    init(_ place: SavedPlace) { self.init(latitude: place.latitude, longitude: place.longitude, radius: place.radius) }
}

enum CustomPlaceResult: Equatable { case saved(UUID), duplicate(UUID), invalid }
enum PlaceNaming {
    @discardableResult static func saveCircle(_ circle: PlaceCircle, placeID: UUID, visits: inout [Visit], places: inout [SavedPlace]) -> Bool {
        guard circle.isValid, let index = places.firstIndex(where: { $0.id == placeID }) else { return false }
        // Preserve all visits currently assigned here before changing matching
        // geometry. Their detected coordinates, timestamps and geography stay raw.
        let assigned = visits.indices.filter { Matching.place(visits[$0], in: places) == .assigned(placeID) }
        for i in assigned { VisitAssignment.apply(.place(placeID), to: &visits[i]) }
        places[index].latitude = circle.latitude
        places[index].longitude = circle.longitude
        places[index].radius = circle.radius
        return true
    }
    @discardableResult static func saveRadius(_ radius: Double, placeID: UUID, visitID: UUID, visits: inout [Visit], places: inout [SavedPlace]) -> Bool {
        guard radius.isFinite, (25...1000).contains(radius),
              let p = places.firstIndex(where: { $0.id == placeID }),
              let v = visits.firstIndex(where: { $0.id == visitID }),
              Matching.place(visits[v], in: places) == .assigned(placeID) else { return false }
        places[p].radius = radius
        // Saving the place for this visit confirms its existing assignment,
        // even if the smaller circle would no longer auto-match the old fix.
        visits[v].manualPlaceID = placeID
        visits[v].manualUnassigned = false
        visits[v].isMiscellaneous = nil
        return true
    }
    static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    static func saveCustom(name: String, visitID: UUID, radius: Double, circle: PlaceCircle? = nil, visits: inout [Visit], places: inout [SavedPlace]) -> CustomPlaceResult {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key(trimmed).isEmpty, let i = visits.firstIndex(where: { $0.id == visitID }) else { return .invalid }
        if key(trimmed) == "home", let home = HomePlace.current(in: places) { return .duplicate(home.id) }
        if let existing = places.first(where: { key($0.name) == key(trimmed) }) { return .duplicate(existing.id) }
        let v = visits[i]
        let chosen = circle ?? PlaceCircle(latitude: v.latitude, longitude: v.longitude, radius: radius)
        guard chosen.isValid else { return .invalid }
        let place = SavedPlace(name: trimmed, latitude: chosen.latitude, longitude: chosen.longitude, radius: chosen.radius, isHome: key(trimmed) == "home" ? true : nil)
        places.append(place)
        visits[i].manualPlaceID = place.id
        visits[i].manualUnassigned = false
        visits[i].isMiscellaneous = nil
        return .saved(place.id)
    }
    static func repair(_ archive: inout Archive) {
        guard (archive.repairVersion ?? 0) < 2 else { return }
        let groups = Dictionary(grouping: archive.places, by: { key($0.name) })
        let references = Dictionary(grouping: archive.visits.compactMap(\.manualPlaceID), by: { $0 }).mapValues(\.count)
        var places: [SavedPlace] = []
        var redirects: [UUID: UUID] = [:]
        var originals: [SavedPlace] = []
        var handled = Set<String>()
        for first in archive.places where handled.insert(key(first.name)).inserted {
            let group = groups[key(first.name)]!
            // Prefer the circle most often explicitly confirmed on active visits.
            // Ties retain the original saved record.
            var canonical = group[0]
            for place in group.dropFirst() where references[place.id, default: 0] > references[canonical.id, default: 0] { canonical = place }
            if canonical.applePlaceID == nil { canonical.applePlaceID = group.compactMap(\.applePlaceID).first }
            var merged = canonical
            let mergedTags = PlaceTags.cleaned(group.flatMap { $0.tags ?? [] })
            merged.tags = mergedTags.isEmpty ? nil : mergedTags
            places.append(merged)
            for place in group where place.id != canonical.id {
                redirects[place.id] = canonical.id
                originals.append(place)
            }
        }
        // Redirect explicit assignments; preserve circles on the original records.
        for i in archive.visits.indices {
            let v = archive.visits[i]
            if let id = v.manualPlaceID, let canonical = redirects[id] { archive.visits[i].manualPlaceID = canonical }
        }
        archive.supersededPlaces = (archive.supersededPlaces ?? []) + originals
        archive.places = places
        archive.repairVersion = 2
    }
}

/// Local append-only daily route files, separate from the compact visit archive.
/// A newline starts each batch so an interrupted final record cannot swallow
/// the next batch. Loading ignores an incomplete record and deduplicates IDs.
enum LocalRouteFiles {
    static func append(_ samples: [GeographySample], at directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        let groups = Dictionary(grouping: samples) { Int(floor($0.timestamp.timeIntervalSince1970 / 86400)) }
        for (day, points) in groups {
            let file = directory.appending(path: "route-\(day).jsonl")
            var batch = Data([10])
            for point in points { batch.append(try encoder.encode(point)); batch.append(10) }
            if !FileManager.default.fileExists(atPath: file.path) {
                #if os(iOS)
                try batch.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
#else
                try batch.write(to: file, options: [.atomic])
#endif
            } else {
                let handle = try FileHandle(forWritingTo: file)
                defer { try? handle.close() }
                try handle.seekToEnd(); try handle.write(contentsOf: batch)
                try handle.synchronize()
            }
        }
    }
    static func load(at directory: URL) throws -> [GeographySample] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        var result: [GeographySample] = []
        let decoder = JSONDecoder()
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) where file.pathExtension == "jsonl" {
            let bytes = try Data(contentsOf: file)
            for line in bytes.split(separator: 10) {
                if let sample = try? decoder.decode(GeographySample.self, from: Data(line)) { result.append(sample) }
            }
        }
        return result
    }
}

/// Home is a role on a real saved circle; the unset UI option has no fabricated coordinates.
enum HomePlace {
    static func current(in places: [SavedPlace]) -> SavedPlace? { places.first { $0.isHome == true } }
    static func migrate(_ archive: inout Archive) {
        guard archive.homeRoleVersion == nil else { return }
        if current(in: archive.places) == nil,
           let i = archive.places.firstIndex(where: { PlaceNaming.key($0.name) == "home" }) {
            archive.places[i].isHome = true
        }
        archive.homeRoleVersion = 1
    }
    @discardableResult static func assign(visitID: UUID, circle: PlaceCircle? = nil, in archive: inout Archive) -> Bool {
        guard let i = archive.visits.firstIndex(where: { $0.id == visitID }) else { return false }
        let visit = archive.visits[i]
        let homeID: UUID
        if let home = current(in: archive.places) { homeID = home.id }
        else if case .assigned(let id) = Matching.place(visit, in: archive.places), let p = archive.places.firstIndex(where: { $0.id == id }) {
            archive.places[p].isHome = true
            homeID = id
        } else {
            let chosen = circle ?? PlaceCircle(latitude: visit.latitude, longitude: visit.longitude, radius: max(150, min(1000, visit.accuracy * 2)))
            guard chosen.isValid else { return false }
            let place = SavedPlace(name: "Home", latitude: chosen.latitude, longitude: chosen.longitude, radius: chosen.radius, isHome: true)
            archive.places.append(place); homeID = place.id
        }
        VisitAssignment.apply(.place(homeID), to: &archive.visits[i])
        return true
    }
    /// Require three separate nights with at least two hours between midnight and 6am.
    /// Only completed stays in the last 30 days contribute; ties stay unproposed.
    static func suggestion(visits: [Visit], places: [SavedPlace], now: Date, calendar: Calendar = .current) -> Visit? {
        guard current(in: places) == nil else { return nil }
        let cutoff = now.addingTimeInterval(-30 * 86400)
        let eligible = visits.filter { v in
            guard let a = v.arrival, let d = v.departure else { return false }
            return a >= cutoff && d <= now && d > a && v.accuracy >= 0 && v.accuracy <= 100 && v.isMiscellaneous != true && !v.manualUnassigned
        }
        var candidates: [(Visit, Int, Double)] = []
        for seed in eligible {
            var nights = Set<Date>(), seconds = 0.0
            for v in eligible where Matching.distance(seed.latitude, seed.longitude, v.latitude, v.longitude) <= 150 {
                guard let a = v.arrival, let d = v.departure else { continue }
                var day = calendar.startOfDay(for: a)
                while day < d {
                    guard let end = calendar.date(byAdding: .hour, value: 6, to: day), let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                    let overlap = max(0, min(d, end).timeIntervalSince(max(a, day)))
                    if overlap >= 7200 { nights.insert(day); seconds += overlap }
                    day = next
                }
            }
            if nights.count >= 3 { candidates.append((seed, nights.count, seconds)) }
        }
        candidates.sort { $0.1 == $1.1 ? $0.2 > $1.2 : $0.1 > $1.1 }
        guard let best = candidates.first else { return nil }
        if let rival = candidates.first(where: { Matching.distance(best.0.latitude, best.0.longitude, $0.0.latitude, $0.0.longitude) > 300 }), rival.1 >= best.1 { return nil }
        return best.0
    }
}
/// Called around reconciliation, never on launch or historical repairs.
enum VisitAlerts {
    static func newVisitIDs(before: [Visit], after: [Visit], notified: [UUID], places: [SavedPlace] = []) -> [UUID] {
        let known = Set(before.map(\.id)).union(notified)
        return after.filter { $0.arrival != nil && !known.contains($0.id) && PendingVisits.needsName($0, places: places) }.map(\.id)
    }
}
