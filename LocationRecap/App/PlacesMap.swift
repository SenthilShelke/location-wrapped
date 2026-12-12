import SwiftUI
import MapKit

struct MapDashboard: View {
    @EnvironmentObject var store: Store
    @Binding var grain: PeriodGrain
    @Binding var selectedDate: Date
    @Binding var replay: Int
    var showsCloseButton = false
    @Environment(\.dismiss) private var dismiss
    @State private var choosingPeriod = false
    @State private var replayIsPlaying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("map.showTravelPath") private var showTravelPath = false
    @AppStorage("map.showPlacePercentages") private var showPlacePercentages = false
    var body: some View {
        GeometryReader { screen in
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let start = Calendar.current.startOfDay(for: context.date)
                let fixture = Replay.day(start: start)
                let visits = replay == 1 ? fixture.0 : replay == 2 ? Replay.travel(start: start) : store.data.visits
                let places = replay == 1 ? fixture.1 : replay == 2 ? [] : store.data.places
                let window = replay == 0 ? Aggregation.window(containing: selectedDate, grain: grain, now: context.date) : DateInterval(start: start, duration: 86400)
                let totals = Aggregation.totals(visits: visits, places: places, window: window, includeTravel: true, ongoingUntil: replay == 0 ? context.date : nil, samples: replay == 0 ? (store.data.geographySamples ?? []) : [])
                VStack(spacing: 0) {
                    if !replayIsPlaying {
                    HStack(spacing: 8) {
                        RecapPeriodControl(grain: $grain, selectedDate: $selectedDate, replay: replay, now: context.date, compact: true) { choosingPeriod = true }
                        Menu {
                            Toggle("Show place percentages", isOn: $showPlacePercentages)
                            Toggle("Show travel path", isOn: $showTravelPath)
                        } label: {
                            Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                        }.accessibilityLabel("Map display options")
                        if showsCloseButton {
                            Button { dismiss() } label: {
                                Image(systemName: "xmark").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
                            }.accessibilityLabel("Close map")
                        }
                    }.padding(.horizontal, 12).padding(.vertical, 8)
                        .allowsHitTesting(!replayIsPlaying).accessibilityHidden(replayIsPlaying)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                    PlacesMapInsight(items: PlaceMapItem.items(places: places, totals: totals), total: totals.accounted,
                        trips: TravelPath.trips(visits: visits, places: places, samples: replay == 0 ? (store.data.routeSamples ?? store.data.geographySamples ?? []) : Replay.geography(start: start), window: window),
                        showsPath: showTravelPath,
                        allowsPlayback: !choosingPeriod,
                        unmapped: max(0, totals.tracked - totals.savedPlaceSeconds.values.reduce(0, +)),
                        showPlacePercentages: showPlacePercentages,
                        playbackState: $replayIsPlaying,
                        playbackTopInset: screen.safeAreaInsets.top,
                        playbackTrailingInset: screen.safeAreaInsets.trailing,
                        framingKey: "\(replay)-\(grain.rawValue)-\(window.start.timeIntervalSince1970)")
                }
                .sheet(isPresented: $choosingPeriod) {
                    NavigationStack {
                        List {
                            Section {
                                Picker("Data", selection: $replay) { Text("My iPhone").tag(0); Text("Sample day").tag(1); Text("Travel replay").tag(2) }
                            }
                            if replay == 0 {
                                RecapPeriodPicker(grain: $grain, selectedDate: $selectedDate, now: context.date, window: window)
                            }
                        }
                        .navigationTitle("Map period").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { choosingPeriod = false } } }
                    }.tint(.teal)
                }
            }.toolbar(.hidden, for: .navigationBar)
        }
        .statusBarHidden(replayIsPlaying)
        .interactiveDismissDisabled(replayIsPlaying)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.45), value: replayIsPlaying)
        }
    }
}

/// Native map gestures distinguish a drag/pinch from a single tap to expand.
struct RecapPlacesMap: View {
    @AppStorage("map.satelliteMode") private var satelliteMode = false
    @AppStorage("map.showPlacePercentages") private var showPlacePercentages = false
    let items: [PlaceMapItem]
    let total: Double
    var trips: [TravelTrip] = []
    private var paths: [[GeographySample]] { trips.flatMap(\.segments) }
    let framingKey: String
    var expand: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: expand) {
                HStack {
                    Text("Your places").font(.title3.weight(.semibold))
                    Spacer()
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Expand places map")
            Group {
                if items.isEmpty && paths.isEmpty {
                    Button(action: expand) {
                        VStack(spacing: 12) {
                            Image(systemName: "map").font(.largeTitle).foregroundStyle(.secondary)
                            Text("Your places will appear here").font(.headline)
                            Text("Save a place from Visits, or choose an earlier period.")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(uiColor: .secondarySystemBackground))
                    }.buttonStyle(.plain)
                } else {
                    SavedPlacesMap(items: items, total: total, trips: trips, framingKey: framingKey,
                        interactive: true, selectedID: .constant(nil), onExpand: expand, showPlacePercentages: showPlacePercentages, satelliteMode: satelliteMode)
                }
            }.frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 20))

        }
    }
}

struct PlaceMapItem: Identifiable, Equatable {
    let id: UUID
    let name: String
    let latitude: Double
    let longitude: Double
    let seconds: Double
    let visitCount: Int
    let ongoing: Bool
    var isHome = false
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    static func items(places: [SavedPlace], totals: Totals) -> [Self] {
        places.compactMap { place in
            guard let seconds = totals.savedPlaceSeconds[place.id], seconds > 0,
                  CLLocationCoordinate2DIsValid(.init(latitude: place.latitude, longitude: place.longitude)) else { return nil }
            return Self(id: place.id, name: place.name, latitude: place.latitude, longitude: place.longitude,
                        seconds: seconds, visitCount: totals.savedPlaceVisitIDs[place.id]?.count ?? 0,
                        ongoing: totals.ongoingPlaces.contains(place.name), isHome: place.isHome == true)
        }.sorted { $0.seconds == $1.seconds ? $0.name < $1.name : $0.seconds > $1.seconds }
    }
}
private func mapPercent(_ seconds: Double, total: Double) -> String {
    "\(total > 0 ? Int((seconds / total * 100).rounded()) : 0)%"
}
#if DEBUG
// Isolated rendering fixture; never writes visits or saved places.
struct MapClusterPreview: View {
    private static let items: [PlaceMapItem] = [
        ("Home", 43.47, -80.52), ("Cafe", 43.47, -80.52),
        ("Station", 43.46, -80.49), ("Shop", 43.645, -79.38), ("Office", 43.646, -79.383)
    ].map { PlaceMapItem(id: UUID(), name: $0.0, latitude: $0.1, longitude: $0.2, seconds: 3600, visitCount: 1, ongoing: false) }
    @State private var step = 0
    @State private var completed = false
    private var items: [PlaceMapItem] {
        (step / 2).isMultiple(of: 2) ? Self.items : [Self.items[0], Self.items[2], Self.items[3]]
    }
    var body: some View {
        NavigationStack {
            VStack {
                SavedPlacesMap(items: items, total: Double(items.count) * 3600, framingKey: "cluster-regression-\(step / 2)",
                    interactive: true, selectedID: .constant(nil), focusIDs: step.isMultiple(of: 2) ? [] : [Self.items[0].id],
                    showPlacePercentages: step.isMultiple(of: 3), satelliteMode: true)
                Text(completed ? "Map regression passed" : "Map regression · \(step)/20")
                    .font(.headline).padding()
            }.navigationTitle("Synthetic map check")
        }.tint(.teal)
            .fullScreenCover(isPresented: $completed) { MapReplayRenderingPreview() }
            .task {
                print("MAP_ANNOTATION_REGRESSION_STARTED")
                for next in 1...20 {
                    do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
                    step = next
                    print("MAP_ANNOTATION_REGRESSION_STEP \(next)")
                }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                completed = true
                print("MAP_ANNOTATION_REGRESSION_PASSED")
            }
    }
}

private struct MapReplayRenderingPreview: View {
    @State private var session: UUID?
    @State private var running = false
    @State private var satellite = true
    @State private var cameraRequest = 0
    @State private var finished = false
    @State private var failed = false
    private static let samples: [GeographySample] = {
        let session = UUID(), start = Date(timeIntervalSince1970: 1_800_000_000)
        return (0...60).map { i in
            let t = Double(i) / 60, time = start.addingTimeInterval(Double(i))
            return GeographySample(timestamp: time, received: time, latitude: 43.47 - 0.01 * t + sin(t * .pi * 2) * 0.001,
                longitude: -80.52 + 0.03 * t, accuracy: 5, session: session)
        }
    }()
    private static let trips: [TravelTrip] = [
        TravelTrip(interval: .init(start: samples[0].timestamp, duration: 60), origin: "Synthetic A", destination: "Synthetic B", ordinal: 0, segments: [samples]),
        TravelTrip(interval: .init(start: samples[0].timestamp.addingTimeInterval(120), duration: 60), origin: "Synthetic B", destination: "Synthetic A", ordinal: 1, segments: [Array(samples.reversed())])
    ]
    var body: some View {
        VStack {
            SavedPlacesMap(items: [], total: 0, trips: Self.trips, framingKey: "render-regression", interactive: true,
                selectedID: .constant(nil), satelliteMode: satellite, playbackID: session, playbackRunning: running,
                playbackSpeed: 1, cameraModeRequest: cameraRequest,
                onPlaybackFinished: { _ in finished = true; running = false },
                onPlaybackPaused: { _ in failed = true; running = false; print("MAP_REPLAY_RENDER_REGRESSION_PAUSED") })
            Text("Synthetic replay rendering check").font(.headline).padding()
        }.task {
            print("MAP_REPLAY_RENDER_REGRESSION_STARTED")
            do {
                try await Task.sleep(for: .seconds(1))
                session = UUID(); running = true
                for i in 1...4 {
                    try await Task.sleep(for: .seconds(3))
                    satellite.toggle()
                    print("MAP_REPLAY_RENDER_STYLE_SWITCH \(i)")
                }
                running = false
                try await Task.sleep(for: .seconds(1))
                running = true
                cameraRequest += 1
                try await Task.sleep(for: .seconds(2))
                cameraRequest += 1
                for _ in 0..<120 {
                    try await Task.sleep(for: .milliseconds(500))
                    if failed { print("MAP_REPLAY_RENDER_REGRESSION_FAILED"); return }
                    if finished { print("MAP_REPLAY_RENDER_REGRESSION_PASSED"); return }
                }
                print("MAP_REPLAY_RENDER_REGRESSION_INCOMPLETE")
            } catch { return }
        }
    }
}

#endif
struct PlacesMapInsight: View {
    @AppStorage("map.satelliteMode") private var satelliteMode = false
    let items: [PlaceMapItem]
    let total: Double
    var trips: [TravelTrip] = []
    private var paths: [[GeographySample]] { trips.flatMap(\.segments) }
    var showsPath = false
    var allowsPlayback = true
    let unmapped: Double
    var showPlacePercentages = false
    var playbackState: Binding<Bool> = .constant(false)
    var playbackTopInset: CGFloat = 0
    var playbackTrailingInset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var isPlaying: Bool { playbackState.wrappedValue }
    @State private var playbackSpeed = 1
    @State private var choosingPlaybackSpeed = false
    @State private var detailsExpanded = false
    @State private var replayFollowing = true
    @State private var cameraModeRequest = 0
    let framingKey: String
    @State private var selectionPeriodKey: String?
    private var selectionIsCurrent: Bool { selectionPeriodKey == nil || selectionPeriodKey == framingKey }
    @State private var selectedID: UUID?
    @State private var focusIDs: [UUID] = []
    @State private var groupIDs: [UUID] = []
    @State private var fitRevision = 0
    @State private var selectedTripID: String?
    @State private var preserveViewport = false
    @State private var playbackID: UUID?
    @AppStorage("map.showTravelPath") private var replayPathsVisible = false
    private var canReplay: Bool { paths.contains { PathReplayGeometry(samples: $0).distance > 0 } }
    private var selectedTrip: TravelTrip? { selectionIsCurrent ? trips.first { $0.id == selectedTripID } : nil }
    private var selected: PlaceMapItem? { selectionIsCurrent ? items.first { $0.id == selectedID } : nil }
    private var group: [PlaceMapItem] { selectionIsCurrent ? items.filter { groupIDs.contains($0.id) } : [] }
    var body: some View {
        VStack(spacing: 0) {
            Group {
            if items.isEmpty && (!showsPath || paths.isEmpty) {
                ContentUnavailableView("No saved-place time", systemImage: "map", description: Text("Choose another period or assign recorded visits to saved places."))
            } else {
            SavedPlacesMap(items: items, total: total, trips: showsPath || playbackID != nil ? trips : [], framingKey: "\(framingKey)-\(fitRevision)", interactive: true, selectedID: $selectedID, focusIDs: selectionIsCurrent ? focusIDs : [], onCluster: openGroup, selectedTripID: selectionIsCurrent ? selectedTripID : nil, showPlacePercentages: showPlacePercentages, satelliteMode: satelliteMode, onTrip: { selectTrip($0, recenter: false) }, onPlace: selectPlace, preserveViewport: selectionIsCurrent && preserveViewport, playbackID: playbackID, playbackRunning: isPlaying, playbackSpeed: playbackSpeed, reduceMotionEnabled: reduceMotion, cameraModeRequest: cameraModeRequest, onFollowChanged: { follows, token in if playbackID == token { replayFollowing = follows } }, onPlaybackTrip: { id, token in
                    guard playbackID == token else { return }
                    selectionPeriodKey = framingKey
                    selectedTripID = id; selectedID = nil; focusIDs = []; groupIDs = []; preserveViewport = true
                }, onPlaybackFinished: { token in
                    if playbackID == token { playbackID = nil; setPlaying(false); preserveViewport = true }
                }, onPlaybackPaused: { token in if playbackID == token { setPlaying(false); preserveViewport = true } })

            }
            }
                .ignoresSafeArea(isPlaying ? .all : [], edges: .all)
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 10) {
                        HStack(spacing: 0) {
                            Button { satelliteMode.toggle() } label: {
                                Image(systemName: satelliteMode ? "map.fill" : "globe.americas.fill")
                                    .font(.title3.weight(.semibold)).frame(width: 44, height: 44)
                            }.accessibilityLabel(satelliteMode ? "Switch to standard map" : "Switch to satellite map")
                                .accessibilityValue(satelliteMode ? "Satellite, 3D" : "Standard, 2D")
                            Divider().frame(height: 24)
                            if isPlaying {
                                Button { cameraModeRequest += 1 } label: {
                                    Image(systemName: replayFollowing ? "hand.draw" : "location.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(width: 44, height: 44)
                                }.accessibilityLabel(replayFollowing ? "Explore map freely" : "Follow replay position")
                                    .accessibilityValue(replayFollowing ? "Following" : "Exploring map")
                            } else {
                                Button {
                                    stopPlayback()
                                    selectedID = nil; selectedTripID = nil; groupIDs = []; focusIDs = []; preserveViewport = false; fitRevision += 1
                                } label: {
                                    Image(systemName: "scope").frame(width: 44, height: 44)
                                }.accessibilityLabel("Show all places")
                            }
                        }.buttonStyle(.plain).foregroundStyle(.primary)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                        HStack(spacing: 0) {
                            Button { choosingPlaybackSpeed = true } label: {
                                HStack(spacing: 3) {
                                    Text("\(playbackSpeed)×").monospacedDigit().font(.subheadline.weight(.semibold))
                                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                                }.frame(width: 54, height: 44)
                            }.accessibilityLabel("Playback speed, \(playbackSpeed) times")
                                .popover(isPresented: $choosingPlaybackSpeed, arrowEdge: .top) {
                                    VStack(spacing: 0) {
                                        ForEach(1...5, id: \.self) { speed in
                                            Button {
                                                playbackSpeed = speed
                                                choosingPlaybackSpeed = false
                                            } label: {
                                                HStack(spacing: 10) {
                                                    Image(systemName: "checkmark")
                                                        .font(.caption.weight(.semibold))
                                                        .opacity(playbackSpeed == speed ? 1 : 0)
                                                        .frame(width: 16)
                                                    Text("\(speed)×").monospacedDigit()
                                                }.frame(width: 88, height: 44)
                                                    .contentShape(Rectangle())
                                            }.buttonStyle(.plain)
                                                .accessibilityLabel("\(speed) times")
                                                .accessibilityAddTraits(playbackSpeed == speed ? .isSelected : [])
                                        }
                                    }.padding(6)
                                        .presentationCompactAdaptation(.popover)
                                }
                            Divider().frame(height: 18)
                            Button {
                                if isPlaying { setPlaying(false) }
                                else {
                                    replayPathsVisible = true
                                    selectedID = nil; focusIDs = []; groupIDs = []; preserveViewport = true
                                    if playbackID == nil { replayFollowing = true; playbackID = UUID() }
                                    setPlaying(true)
                                }
                            } label: {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
                            }.accessibilityLabel(isPlaying ? "Pause trip replay" : playbackID == nil ? "Replay all trips" : "Resume trip replay")
                                .disabled((!canReplay || !allowsPlayback) && playbackID == nil)
                        }.background(.background, in: Capsule())
                    }.padding(.horizontal, 12).padding(.trailing, isPlaying ? playbackTrailingInset : 0).padding(.top, isPlaying ? playbackTopInset + 12 : 12)
                }
            if !isPlaying {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    if showsPath { tripControl }
                    else {
                        Text(selected?.name ?? "Your places").font(.subheadline.weight(.semibold))
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !items.isEmpty {
                        Menu {
                            ForEach(items) { place in
                                Button("\(place.name) · \(detailPercent(place.seconds, total: total))") { selectPlace(place.id) }
                            }
                        } label: {
                            Image(systemName: "list.bullet").frame(width: 44, height: 44)
                        }.accessibilityLabel("Choose a place")
                    }
                    if selected != nil || !group.isEmpty || unmapped > 0 {
                        Button { detailsExpanded.toggle() } label: {
                            Image(systemName: detailsExpanded ? "chevron.down" : "chevron.up")
                                .font(.caption.weight(.semibold)).frame(width: 44, height: 44)
                        }.accessibilityLabel(detailsExpanded ? "Hide place details" : "Show place details")
                            .accessibilityValue(detailsExpanded ? "Expanded" : "Collapsed")
                    }
                }
                if detailsExpanded {
                ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                if !group.isEmpty {
                    Text("\(group.count) places in this group").font(.headline)
                        VStack(spacing: 0) {
                            ForEach(group) { place in
                                Button { selectPlace(place.id) } label: {
                                    HStack {
                                        Text(place.name).multilineTextAlignment(.leading)
                                        Spacer()
                                        Text("\(duration(place.seconds)) · \(detailPercent(place.seconds, total: total))").monospacedDigit()
                                    }.font(.subheadline).frame(minHeight: 44)
                                }.buttonStyle(.plain).accessibilityHint("Selects and zooms to this place")
                                if place.id != group.last?.id { Divider() }
                            }
                        }
                }
                selectionDetails
                if unmapped > 0 { legend("Unassigned / ambiguous", seconds: unmapped, icon: "questionmark.circle") }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.bottom, 8)
                }.frame(maxHeight: 220)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 4)
                .allowsHitTesting(!isPlaying).accessibilityHidden(isPlaying)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.45), value: isPlaying)
        .onDisappear { stopPlayback() }
        .onChange(of: allowsPlayback) { _, allowed in if !allowed { stopPlayback() } }
        .onChange(of: framingKey) { _, _ in selectionPeriodKey = framingKey; stopPlayback(); focusIDs = []; groupIDs = []; selectedID = nil; selectedTripID = nil; preserveViewport = false; fitRevision += 1 }
        .onChange(of: showsPath) { _, enabled in if !enabled { stopPlayback(); selectedTripID = nil; preserveViewport = false; fitRevision += 1 } }
        .onChange(of: trips.map(\.id)) { _, ids in
            stopPlayback()
            if let selectedTripID, !ids.contains(selectedTripID) { self.selectedTripID = nil; preserveViewport = false; fitRevision += 1 }
        }
    }
    private var tripControl: some View {
        HStack(spacing: 8) {
            Button { cycleTrip(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }.accessibilityLabel("Previous trip").disabled(trips.isEmpty)
            VStack(spacing: 3) {
                if let trip = selectedTrip {
                    HStack(spacing: 6) {
                        Circle().fill(Color(tripColor(trip.ordinal))).frame(width: 8, height: 8)
                        Text("\(trip.ordinal + 1). \(trip.title)").fontWeight(.medium).lineLimit(2).multilineTextAlignment(.center)
                    }
                    Text("\(trip.interval.start.formatted(date: .omitted, time: .shortened)) – \(trip.interval.end.formatted(date: Calendar.current.isDate(trip.interval.start, inSameDayAs: trip.interval.end) ? .omitted : .abbreviated, time: .shortened)) · \(duration(trip.interval.duration))\(trip.segments.isEmpty ? " · No path" : "")")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                } else {
                    Text("All trips (\(trips.count))").fontWeight(.medium)
                }
            }.font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityElement(children: .combine)
                .accessibilityAdjustableAction { direction in
                    switch direction { case .increment: cycleTrip(1); case .decrement: cycleTrip(-1); @unknown default: break }
                }
            Button { cycleTrip(1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }.accessibilityLabel("Next trip").disabled(trips.isEmpty)
        }.buttonStyle(.plain)
    }
    private func setPlaying(_ value: Bool) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.45)) { playbackState.wrappedValue = value }
    }
    private func stopPlayback() {
        if playbackID != nil { playbackID = nil; preserveViewport = true }
        setPlaying(false)
    }
    private func cycleTrip(_ step: Int) {
        selectTrip(TravelPath.cycledSelection(selectedTripID, ids: trips.map(\.id), step: step), recenter: true)
    }
    private func selectTrip(_ id: String?, recenter: Bool) {
        selectionPeriodKey = framingKey
        stopPlayback()
        selectedTripID = id; selectedID = nil; focusIDs = []; groupIDs = []
        preserveViewport = !recenter
        if recenter { fitRevision += 1 }
    }
    private func openGroup(_ ids: [UUID]) {
        selectionPeriodKey = framingKey
        stopPlayback()
        preserveViewport = false
        selectedTripID = nil
        selectedID = nil
        groupIDs = ids
        focusIDs = ids
        detailsExpanded = true
    }
    private func selectPlace(_ id: UUID) {
        selectionPeriodKey = framingKey
        stopPlayback()
        preserveViewport = false
        selectedTripID = nil
        selectedID = id
        detailsExpanded = true
        groupIDs = []
        focusIDs = [id]
    }
    @ViewBuilder private var selectionDetails: some View {
        if let place = selected {
            VStack(alignment: .leading, spacing: 4) {
                Text(place.name).font(.headline)
                Text("\(duration(place.seconds)) · \(detailPercent(place.seconds, total: total)) · \(place.visitCount) \(place.visitCount == 1 ? "visit" : "visits")")
                    .font(.subheadline).foregroundStyle(.secondary)
                if place.ongoing { Text("Includes ongoing estimate").font(.caption).foregroundStyle(.teal) }
            }.accessibilityElement(children: .combine)
        }
    }
    private func legend(_ name: String, seconds: Double, icon: String) -> some View {
        HStack {
            Label(name, systemImage: icon).lineLimit(2)
            Spacer()
            Text("\(duration(seconds)) · \(detailPercent(seconds, total: total))").monospacedDigit()
        }.font(.subheadline).accessibilityElement(children: .combine)
    }
}

private final class PlaceMapAnnotation: NSObject, MKAnnotation {
    var item: PlaceMapItem
    var total: Double
    var coordinate: CLLocationCoordinate2D { item.coordinate }
    var title: String? { "\(item.name) · \(mapPercent(item.seconds, total: total))" }
    init(_ item: PlaceMapItem, total: Double) { self.item = item; self.total = total }
}
private class PlacePercentageView: MKAnnotationView {
    private let label = UILabel()
    private let dot = UIView()
    private let house = UIImageView(image: UIImage(systemName: "house.fill"))
    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .label
        label.backgroundColor = .secondarySystemGroupedBackground
        label.textAlignment = .center
        label.layer.cornerRadius = 12
        label.layer.borderWidth = 1.5
        label.layer.borderColor = UIColor.systemTeal.cgColor
        label.clipsToBounds = true
        dot.backgroundColor = .systemTeal
        dot.layer.cornerRadius = 4
        house.tintColor = .systemTeal; house.contentMode = .scaleAspectFit
        addSubview(label); addSubview(dot); addSubview(house)
        collisionMode = .rectangle
        clusteringIdentifier = "savedPlaces"
        isAccessibilityElement = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(showPercentages: Bool) {
        label.isHidden = false; dot.isHidden = false; house.isHidden = true
        label.attributedText = nil
        let text: String
        if let place = annotation as? PlaceMapAnnotation {
            text = place.title ?? place.item.name
            accessibilityHint = "Shows time and visit details"
            displayPriority = .defaultHigh
        } else if let cluster = annotation as? MKClusterAnnotation {
            let members = cluster.memberAnnotations.compactMap { $0 as? PlaceMapAnnotation }
            text = "\(members.count) places · \(mapPercent(members.reduce(0) { $0 + $1.item.seconds }, total: members.first?.total ?? 0))"
            accessibilityHint = "Zooms to these places and shows a list with their times"
            displayPriority = .required
        } else { return }
        if !showPercentages {
            frame.size = CGSize(width: 44, height: 44)
            centerOffset = .zero
            if let cluster = annotation as? MKClusterAnnotation {
                label.text = "\(cluster.memberAnnotations.count)"
                label.font = UIFont.preferredFont(forTextStyle: .caption1)
                label.frame = CGRect(x: 6, y: 6, width: 32, height: 32)
                label.layer.cornerRadius = 16
                dot.isHidden = true
                accessibilityLabel = "\(cluster.memberAnnotations.count) places"
            } else {
                label.isHidden = true
                dot.frame = CGRect(x: 16, y: 16, width: 12, height: 12)
                dot.layer.cornerRadius = 6
                if (annotation as? PlaceMapAnnotation)?.item.isHome == true {
                    dot.isHidden = true; house.isHidden = false
                    house.frame = CGRect(x: 11, y: 11, width: 22, height: 22)
                }
                accessibilityLabel = (annotation as? PlaceMapAnnotation).map { $0.item.isHome ? "Home, " + $0.item.name : $0.item.name }
            }
            accessibilityTraits = .button
            return
        }
        label.layer.cornerRadius = 12
        dot.layer.cornerRadius = 4
        label.text = text
        label.font = UIFont.preferredFont(forTextStyle: .subheadline)
        if (annotation as? PlaceMapAnnotation)?.item.isHome == true {
            let attachment = NSTextAttachment()
            attachment.image = UIImage(systemName: "house.fill")?.withTintColor(.label)
            attachment.bounds = CGRect(x: 0, y: -2, width: 16, height: 16)
            let attributed = NSMutableAttributedString(attachment: attachment)
            attributed.append(NSAttributedString(string: " " + text))
            label.attributedText = attributed
        }
        let width = min(220, max(80, label.intrinsicContentSize.width + 24))
        let height = max(36, label.intrinsicContentSize.height + 16)
        frame.size = CGSize(width: width, height: height + 10)
        label.frame = CGRect(x: 0, y: 0, width: width, height: height)
        dot.frame = CGRect(x: width / 2 - 4, y: height + 2, width: 8, height: 8)
        centerOffset = CGPoint(x: 0, y: -frame.height / 2)
        accessibilityLabel = text
        accessibilityTraits = .button
    }
    override func setSelected(_ selected: Bool, animated: Bool) {
        super.setSelected(selected, animated: animated)
        label.layer.borderWidth = selected ? 3 : 1.5
        dot.layer.borderColor = UIColor.label.cgColor
        dot.layer.borderWidth = selected ? 2 : 0
    }
}
/// Cluster views never enter the ordinary-place reuse pool. Their annotation
/// type and non-clustering role stay fixed throughout their lifetime.
private final class PlaceClusterView: PlacePercentageView {
    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        clusteringIdentifier = nil
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
private final class SizedPlacesMapView: MKMapView {
    var onLayout: ((SizedPlacesMapView) -> Void)?
    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(self)
    }
}
private struct SavedPlacesMap: UIViewRepresentable {
    let items: [PlaceMapItem]
    let total: Double
    var trips: [TravelTrip] = []
    private var paths: [[GeographySample]] { trips.flatMap(\.segments) }
    let framingKey: String
    let interactive: Bool
    @Binding var selectedID: UUID?
    var focusIDs: [UUID] = []
    var onCluster: ([UUID]) -> Void = { _ in }
    var onExpand: (() -> Void)?
    var selectedTripID: String?
    var showPlacePercentages = false
    var satelliteMode = false
    var onTrip: (String) -> Void = { _ in }
    var onPlace: ((UUID) -> Void)?
    var preserveViewport = false
    var playbackID: UUID?
    var playbackRunning = false
    var playbackSpeed = 1
    var reduceMotionEnabled = false
    var cameraModeRequest = 0
    var onFollowChanged: (Bool, UUID) -> Void = { _, _ in }
    var onPlaybackTrip: (String, UUID) -> Void = { _, _ in }
    var onPlaybackFinished: (UUID) -> Void = { _ in }
    var onPlaybackPaused: (UUID) -> Void = { _ in }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> SizedPlacesMapView {
        let map = SizedPlacesMapView()
        map.delegate = context.coordinator
        context.coordinator.activeMap = map
        context.coordinator.observeBackground()
        map.onLayout = { [weak coordinator = context.coordinator] map in
            coordinator?.syncPlayback(map)
            coordinator?.fitIfNeeded(map)
        }
        context.coordinator.updateMapStyle(map)
        map.showsUserLocation = false
        map.isPitchEnabled = satelliteMode
        map.isRotateEnabled = interactive
        map.isScrollEnabled = interactive
        map.isZoomEnabled = interactive
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.mapTapped(_:)))
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = false
        map.addGestureRecognizer(tap)
        if onExpand != nil {
            map.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Expand map", target: context.coordinator, selector: #selector(Coordinator.accessibilityExpand))]
        }
        map.register(PlacePercentageView.self, forAnnotationViewWithReuseIdentifier: MKMapViewDefaultAnnotationViewReuseIdentifier)
        map.register(PlaceClusterView.self, forAnnotationViewWithReuseIdentifier: MKMapViewDefaultClusterAnnotationViewReuseIdentifier)
        return map
    }
    func updateUIView(_ map: SizedPlacesMapView, context: Context) {
        let c = context.coordinator
        c.parent = self
        c.updateMapStyle(map)
        map.isUserInteractionEnabled = true
        c.updateCameraInteraction(map)
        for annotation in map.annotations { map.view(for: annotation)?.isEnabled = !playbackRunning }
        let geometry = framingKey + items.map { "\($0.id):\($0.latitude):\($0.longitude)" }.sorted().joined() + focusIDs.map(\.uuidString).sorted().joined()
        if c.items != items || c.total != total || c.showPlacePercentages != showPlacePercentages || c.annotationPeriodKey != framingKey {
            c.items = items; c.total = total; c.showPlacePercentages = showPlacePercentages
            c.updateAnnotations(map)
        }
        let pathKey = trips.map { "\($0.id):\($0.ordinal):" + $0.segments.map { $0.map { "\($0.id):\($0.latitude):\($0.longitude)" }.joined() }.joined(separator: "|") }.joined() + (selectedTripID ?? "all")
        if c.pathKey != pathKey {
            c.pathKey = pathKey
            map.removeOverlays(map.overlays.filter { $0 is TripPolyline })
            // Draw unselected trips first, then the selected trip above them.
            let ordered = trips.sorted { ($0.id == selectedTripID ? 1 : 0) < ($1.id == selectedTripID ? 1 : 0) }
            for trip in ordered {
                for path in trip.segments {
                    let coordinates = path.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                    let line = TripPolyline(coordinates: coordinates, count: coordinates.count)
                    line.tripID = trip.id
                    line.colorIndex = trip.ordinal
                    line.emphasized = selectedTripID == nil || trip.id == selectedTripID
                    map.addOverlay(line, level: .aboveRoads)
                }
            }
        }
        c.raiseReplayMarker(on: map)
        c.geometry = geometry + (paths.isEmpty ? "" : "-path")
        c.syncPlayback(map)
        c.fitIfNeeded(map)
        map.setNeedsLayout()
    }
    static func dismantleUIView(_ map: SizedPlacesMapView, coordinator: Coordinator) {
        coordinator.stopReplay(notify: false)
        coordinator.removeBackgroundObserver()
        map.delegate = nil; map.onLayout = nil
    }
    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: SavedPlacesMap
        var items: [PlaceMapItem] = []
        var total = -1.0
        var pathKey = ""
        var showPlacePercentages = false
        var annotationPeriodKey: String?
        private let annotationViews = NSHashTable<PlacePercentageView>.weakObjects()
        func updateAnnotations(_ map: MKMapView) {
            let incoming = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let existing = map.annotations.compactMap { $0 as? PlaceMapAnnotation }
            let removed = existing.filter { annotation in
                guard let item = incoming[annotation.item.id] else { return true }
                return item.latitude != annotation.item.latitude || item.longitude != annotation.item.longitude
            }
            if annotationPeriodKey != parent.framingKey || !removed.isEmpty {
                // Clear native cluster/selection state before changing its members.
                for annotation in map.selectedAnnotations { map.deselectAnnotation(annotation, animated: false) }
            }
            annotationPeriodKey = parent.framingKey
            let removedIDs = Set(removed.map { $0.item.id })
            let retained = existing.filter { !removedIDs.contains($0.item.id) }
            for annotation in retained {
                if let item = incoming[annotation.item.id] { annotation.item = item; annotation.total = total }
            }
            map.removeAnnotations(removed)
            let retainedIDs = Set(retained.map { $0.item.id })
            map.addAnnotations(items.filter { !retainedIDs.contains($0.id) }.map { PlaceMapAnnotation($0, total: total) })
            // Totals, names and display toggles only refresh content. They do not
            // destroy/recreate MapKit's cluster membership every minute.
            for view in annotationViews.allObjects {
                view.configure(showPercentages: showPlacePercentages)
                view.isEnabled = !parent.playbackRunning
            }
        }
        private var appliedSatelliteMode: Bool?
        func updateMapStyle(_ map: MKMapView) {
            guard appliedSatelliteMode != parent.satelliteMode else { return }
            appliedSatelliteMode = parent.satelliteMode
            if parent.satelliteMode {
                let config = MKHybridMapConfiguration(elevationStyle: .realistic)
                config.pointOfInterestFilter = .excludingAll
                map.preferredConfiguration = config
            } else {
                let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
                config.pointOfInterestFilter = .excludingAll
                map.preferredConfiguration = config
            }
            map.isPitchEnabled = parent.satelliteMode
            let camera = map.camera.copy() as! MKMapCamera
            camera.pitch = parent.satelliteMode ? 45 : 0
            map.setCamera(camera, animated: !parent.reduceMotionEnabled && !UIAccessibility.isReduceMotionEnabled && !parent.playbackRunning)

        }
        @objc func mapTapped(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, let map = gesture.view as? MKMapView else { return }
            guard !parent.playbackRunning else { return }
            if let expand = parent.onExpand { expand(); return }
            if playingID != nil { stopReplay(notify: true) }
            let tap = gesture.location(in: map)
            var distances: [String: Double] = [:]
            for line in map.overlays.compactMap({ $0 as? TripPolyline }) {
                guard line.boundingMapRect.intersects(map.visibleMapRect) else { continue }
                let points = line.points()
                for index in 1..<line.pointCount {
                    let a = map.convert(points[index - 1].coordinate, toPointTo: map)
                    let b = map.convert(points[index].coordinate, toPointTo: map)
                    let distance = TravelPath.screenDistance(x: tap.x, y: tap.y, ax: a.x, ay: a.y, bx: b.x, by: b.y)
                    distances[line.tripID] = min(distances[line.tripID] ?? .infinity, distance)
                }
            }
            guard let nearest = distances.values.min(), nearest <= 22 else { return }
            // Exact overlapping out/back paths can be selected by repeated taps.
            let candidates = parent.trips.filter { (distances[$0.id] ?? .infinity) <= min(22, nearest + 4) }
            let current = candidates.firstIndex { $0.id == parent.selectedTripID }
            let next = current.map { ($0 + 1) % candidates.count } ?? 0
            if !candidates.isEmpty {
                for annotation in map.selectedAnnotations { map.deselectAnnotation(annotation, animated: false) }
                parent.onTrip(candidates[next].id)
            }
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view: UIView? = touch.view
            while let current = view, current !== gestureRecognizer.view {
                if current is MKAnnotationView { return parent.onExpand != nil }
                if current is UIControl { return false }
                view = current.superview
            }
            return true
        }
        @objc func accessibilityExpand() -> Bool { parent.onExpand?(); return true }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            otherGestureRecognizer is UIPanGestureRecognizer || otherGestureRecognizer is UIPinchGestureRecognizer ||
                ((otherGestureRecognizer as? UITapGestureRecognizer)?.numberOfTapsRequired ?? 0) > 1
        }
        func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
            if overlay is ReplayPositionOverlay {
                let renderer = ReplayPositionRenderer(overlay: overlay)
                markerRenderer = renderer
                updateMarker()
                return renderer
            }
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = DirectionPolylineRenderer(polyline: line)
            let trip = line as? TripPolyline
            renderer.strokeColor = tripColor(trip?.colorIndex ?? 0).withAlphaComponent(trip?.emphasized == false ? 0.18 : 1)
            renderer.lineWidth = trip?.emphasized == false ? 3 : 4
            renderer.lineJoin = .round
            renderer.lineCap = .round
            return renderer
        }
        weak var activeMap: MKMapView?
        private var displayLink: CADisplayLink?
        private var lastHandledPlaybackID: UUID?
        private(set) var playingID: UUID?
        private var backgroundObserver: NSObjectProtocol?
        private struct ReplayLeg {
            let trip: TravelTrip
            let geometry: PathReplayGeometry
            let lastInTrip: Bool
        }
        private enum ReplayPhase { case preparing, moving, stopped, gap }
        private var replayLegs: [ReplayLeg] = []
        private var replayLegIndex = 0
        private var replayPhase = ReplayPhase.preparing
        private var replayClock = PathReplayClock()
        private var layoutGate = PathReplayLayoutGate()
        private var cameraResumePending = false
        private var pendingReducedMotionOverview = false
        private var followHeading = 0.0
        private var markerOverlay: ReplayPositionOverlay?
        private weak var markerRenderer: ReplayPositionRenderer?
        private var markerOpacity = 0.0
        private var markerCoordinate: CLLocationCoordinate2D?
        private var markerBearing = 0.0
        private var reduceMotion = false
        private var departureDistance = 2000.0
        private var arrivalDistance = 2000.0
        private var entryCenter = CLLocationCoordinate2D(latitude: 0, longitude: 0)
        private var entryDistance = 2000.0
        private var cameraControl = PathReplayCameraControl()
        private var handledCameraModeRequest = 0
        private var recenterStart: CFTimeInterval?
        private var recenterCoordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
        private var recenterDistance = 2000.0
        private var cinematicDistance: Double {
            guard replayLegs.indices.contains(replayLegIndex) else { return closeDistance }
            switch replayPhase {
            case .moving:
                return PathReplayGeometry.cameraDistance(progress: min(1, replayClock.elapsed / replayLegs[replayLegIndex].geometry.duration), close: closeDistance, departure: departureDistance, arrival: arrivalDistance)
            case .preparing:
                let t = PathReplayGeometry.eased(min(1, replayClock.elapsed / 0.45))
                return exp(log(entryDistance) + (log(departureDistance) - log(entryDistance)) * t)
            default: return arrivalDistance
            }
        }
        func updateCameraInteraction(_ map: MKMapView) {
            // Explicit camera mode owns interaction; no dependency on MapKit's
            // internal gesture recognizer classes or delivery order.
            let canBrowse = parent.interactive && (!parent.playbackRunning || !cameraControl.follows)
            map.isScrollEnabled = canBrowse
            map.isZoomEnabled = canBrowse
            map.isRotateEnabled = canBrowse
            map.isPitchEnabled = canBrowse && parent.satelliteMode
        }
        private func publishFollowState() {
            guard let token = playingID else { return }
            let callback = parent.onFollowChanged, follows = cameraControl.follows
            DispatchQueue.main.async { callback(follows, token) }
        }
        private func beginRecentering(on map: MKMapView) {
            recenterStart = CACurrentMediaTime()
            followHeading = map.camera.heading
            recenterCoordinate = map.camera.centerCoordinate
            recenterDistance = max(1, map.camera.centerCoordinateDistance)
        }
        private func applyReplayCamera(center: CLLocationCoordinate2D, distance: Double, on map: MKMapView, at time: Double) {
            guard cameraControl.follows, !reduceMotion else { return }
            var center = center, distance = distance * cameraControl.zoomScale
            if let start = recenterStart {
                let t = min(1, max(0, (time - start) / 0.4)), eased = PathReplayGeometry.eased(t)
                var delta = center.longitude - recenterCoordinate.longitude
                if delta > 180 { delta -= 360 }; if delta < -180 { delta += 360 }
                var longitude = recenterCoordinate.longitude + delta * eased
                if longitude > 180 { longitude -= 360 }; if longitude < -180 { longitude += 360 }
                center = .init(latitude: recenterCoordinate.latitude + (center.latitude - recenterCoordinate.latitude) * eased, longitude: longitude)
                distance = exp(log(recenterDistance) + (log(max(1, distance)) - log(recenterDistance)) * eased)
                if t >= 1 { recenterStart = nil }
            }
            map.setCamera(MKMapCamera(lookingAtCenter: center, fromDistance: distance, pitch: parent.satelliteMode ? 45 : 0, heading: followHeading), animated: false)
        }
        private var closeDistance: Double {
            guard replayLegs.indices.contains(replayLegIndex) else { return 700 }
            let geometry = replayLegs[replayLegIndex].geometry
            return max(300, min(1600, geometry.distance / geometry.duration * 1.5)) * 1.7
        }
        func observeBackground() {
            guard backgroundObserver == nil else { return }
            backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let token = self.playingID else { return }
                    self.pauseReplay()
                    let paused = self.parent.onPlaybackPaused
                    DispatchQueue.main.async { paused(token) }
                }
            }
        }
        func removeBackgroundObserver() {
            if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
            backgroundObserver = nil
        }
        func syncPlayback(_ map: MKMapView) {
            guard let requested = parent.playbackID else {
                if playingID != nil { stopReplay(notify: false) }
                lastHandledPlaybackID = nil
                return
            }
            guard map.bounds.width > 0, map.bounds.height > 0 else { return }
            if requested != lastHandledPlaybackID {
                stopReplay(notify: false)
                lastHandledPlaybackID = requested; playingID = requested; activeMap = map
                cameraControl = PathReplayCameraControl(); handledCameraModeRequest = parent.cameraModeRequest; recenterStart = nil
                publishFollowState()
                reduceMotion = parent.reduceMotionEnabled
                replayLegs = parent.trips.flatMap { trip -> [ReplayLeg] in
                    let geometries = trip.segments.map { PathReplayGeometry(samples: $0) }.filter { $0.distance > 0 && $0.samples.count > 1 }
                    return geometries.enumerated().map { ReplayLeg(trip: trip, geometry: $0.element, lastInTrip: $0.offset == geometries.count - 1) }
                }
                guard !replayLegs.isEmpty else { stopReplay(notify: true); return }
                replayLegIndex = 0; replayClock = PathReplayClock()
                beginReplayLeg()
            }
            guard playingID != nil else { return }
            if handledCameraModeRequest != parent.cameraModeRequest {
                handledCameraModeRequest = parent.cameraModeRequest
                cameraControl.toggleFollowing(observedDistance: map.camera.centerCoordinateDistance, cinematicDistance: cinematicDistance)
                if !cameraControl.follows { recenterStart = nil }
                else if reduceMotion { pendingReducedMotionOverview = true }
                else { beginRecentering(on: map) }
                publishFollowState()
            }
            if reduceMotion != parent.reduceMotionEnabled {
                reduceMotion = parent.reduceMotionEnabled
                pendingReducedMotionOverview = reduceMotion && cameraControl.follows
                if !reduceMotion && cameraControl.follows { beginRecentering(on: map) }
                updateMarker()
            }
            if parent.playbackRunning {
                if displayLink == nil {
                    if cameraControl.follows && !reduceMotion { beginRecentering(on: map) }
                    replayClock.pause()
                    layoutGate.restart(at: CACurrentMediaTime())
                    cameraResumePending = true
                    let link = CADisplayLink(target: self, selector: #selector(replayFrame(_:)))
                    link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
                    displayLink = link; link.add(to: .main, forMode: .common)
                }
            } else { pauseReplay() }
            updateCameraInteraction(map)
            updateMarker()
        }
        private func pauseReplay() {
            displayLink?.invalidate(); displayLink = nil
            replayClock.pause()
            updateMarker()
        }
        func stopReplay(notify: Bool) {
            let token = playingID
            displayLink?.invalidate(); displayLink = nil
            playingID = nil; cameraResumePending = false; pendingReducedMotionOverview = false
            if let markerOverlay { activeMap?.removeOverlay(markerOverlay) }
            markerOverlay = nil; markerRenderer = nil; markerOpacity = 0
            markerCoordinate = nil; recenterStart = nil
            replayLegs = []; replayClock = PathReplayClock()
            if notify, let token {
                let finished = parent.onPlaybackFinished
                DispatchQueue.main.async { finished(token) }
            }
        }
        private func beginReplayLeg() {
            guard let map = activeMap, let token = playingID, replayLegs.indices.contains(replayLegIndex) else { return }
            let leg = replayLegs[replayLegIndex]
            guard let start = leg.geometry.position(progress: 0), let end = leg.geometry.position(progress: 1) else { stopReplay(notify: true); return }
            if markerOverlay == nil {
                let overlay = ReplayPositionOverlay()
                markerOverlay = overlay
                map.addOverlay(overlay, level: .aboveRoads)
            }
            markerOpacity = 0
            entryCenter = map.camera.centerCoordinate
            entryDistance = max(1, map.camera.centerCoordinateDistance / cameraControl.zoomScale)
            markerCoordinate = .init(latitude: start.latitude, longitude: start.longitude)
            markerBearing = start.bearing
            replayPhase = .preparing; replayClock.nextPhase()
            departureDistance = overviewDistance(around: markerCoordinate!, on: map)
            var stop = CLLocationCoordinate2D(latitude: leg.trip.destinationLatitude ?? end.latitude, longitude: leg.trip.destinationLongitude ?? end.longitude)
            if !CLLocationCoordinate2DIsValid(stop) { stop = .init(latitude: end.latitude, longitude: end.longitude) }
            arrivalDistance = overviewDistance(around: stop, on: map)
            pendingReducedMotionOverview = reduceMotion && cameraControl.follows
            updateMarker()
            if replayLegIndex == 0 || replayLegs[replayLegIndex - 1].trip.id != leg.trip.id {
                let changed = parent.onPlaybackTrip, id = leg.trip.id
                DispatchQueue.main.async { changed(id, token) }
            }
        }
        private func overviewDistance(around coordinate: CLLocationCoordinate2D, on map: MKMapView) -> Double {
            var coordinates = [coordinate]
            for place in parent.items where Matching.distance(coordinate.latitude, coordinate.longitude, place.latitude, place.longitude) < 1000 {
                if coordinates.allSatisfy({ Matching.distance($0.latitude, $0.longitude, place.latitude, place.longitude) > 50 }) { coordinates.append(place.coordinate) }
            }
            let rect = framingRect(coordinates: coordinates, focused: false, minimumMeters: closeDistance * 1.5)
            let horizontal = min(115, map.bounds.width * 0.25), vertical = min(65, map.bounds.height * 0.2)
            let fitted = map.mapRectThatFits(rect, edgePadding: .init(top: vertical, left: horizontal, bottom: vertical, right: horizontal))
            let desiredHeight = fitted.height / MKMapPointsPerMeterAtLatitude(coordinate.latitude)
            let currentHeight = map.visibleMapRect.height / MKMapPointsPerMeterAtLatitude(map.centerCoordinate.latitude)
            let calibrated = map.camera.centerCoordinateDistance * desiredHeight / max(1, currentHeight)
            return max(closeDistance * 2, min(100_000, calibrated))
        }
        // A single map-plane renderer shares the route's projection in 2D and
        // 3D; no screen-space icon or independent Core Animation movement.
        private func updateMarker() {
            guard let map = activeMap, let coordinate = markerCoordinate,
                  replayLegs.indices.contains(replayLegIndex) else { return }
            let color = tripColor(replayLegs[replayLegIndex].trip.ordinal).resolvedColor(with: map.traitCollection).cgColor
            markerRenderer?.update(point: MKMapPoint(coordinate), bearing: markerBearing,
                                   opacity: markerOpacity, color: color,
                                   zoomScale: map.bounds.width / max(1, map.visibleMapRect.width))
        }
        func raiseReplayMarker(on map: MKMapView) {
            guard let overlay = markerOverlay, let last = map.overlays.last,
                  (last as AnyObject) !== overlay else { return }
            map.removeOverlay(overlay)
            map.addOverlay(overlay, level: .aboveRoads)
        }
        @objc private func replayFrame(_ link: CADisplayLink) {
            guard let map = activeMap, playingID != nil, replayLegs.indices.contains(replayLegIndex), parent.playbackRunning else { pauseReplay(); return }
            layoutGate.observe(width: map.bounds.width, height: map.bounds.height, at: link.timestamp)
            guard layoutGate.ready(at: link.timestamp) else {
                replayClock.pause()
                cameraResumePending = true
                if reduceMotion && cameraControl.follows { pendingReducedMotionOverview = true }
                return
            }
            if pendingReducedMotionOverview {
                pendingReducedMotionOverview = false
                if reduceMotion && cameraControl.follows {
                    fitCoordinates(map, coordinates: replayLegs[replayLegIndex].geometry.samples.map { .init(latitude: $0.latitude, longitude: $0.longitude) }, focused: false, animated: false)
                }
            }
            if cameraResumePending {
                cameraResumePending = false
                if cameraControl.follows && !reduceMotion { beginRecentering(on: map) }
                if replayPhase == .preparing && replayClock.elapsed == 0 {
                    entryCenter = map.camera.centerCoordinate
                    entryDistance = max(1, map.camera.centerCoordinateDistance / cameraControl.zoomScale)
                    if let coordinate = markerCoordinate { departureDistance = overviewDistance(around: coordinate, on: map) }
                }
            }
            let elapsed = replayClock.tick(at: link.timestamp, speed: replayPhase == .moving ? parent.playbackSpeed : 1)
            let leg = replayLegs[replayLegIndex]
            switch replayPhase {
            case .preparing:
                let t = min(1, elapsed / 0.45), eased = PathReplayGeometry.eased(t)
                if !reduceMotion, let coordinate = markerCoordinate {
                    var delta = coordinate.longitude - entryCenter.longitude
                    if delta > 180 { delta -= 360 }; if delta < -180 { delta += 360 }
                    var longitude = entryCenter.longitude + delta * eased
                    if longitude > 180 { longitude -= 360 }; if longitude < -180 { longitude += 360 }
                    let center = CLLocationCoordinate2D(latitude: entryCenter.latitude + (coordinate.latitude - entryCenter.latitude) * eased, longitude: longitude)
                    let distance = exp(log(entryDistance) + (log(departureDistance) - log(entryDistance)) * eased)
                    applyReplayCamera(center: center, distance: distance, on: map, at: link.timestamp)
                }
                // Hide the position marker while framing an unknown gap; fade
                // it in only once the camera has settled on the recorded start.
                markerOpacity = max(0, min(1, (t - 0.8) / 0.2))
                updateMarker()
                if elapsed >= 0.45 {
                    replayPhase = .moving; replayClock.nextPhase()
                }
            case .moving:
                let progress = min(1, elapsed / leg.geometry.duration)
                if let position = leg.geometry.position(progress: progress) {
                    // Interpolate the exact projected polyline edge, rather
                    // than a latitude-linear chord that can diverge from it.
                    let a = leg.geometry.samples[position.segmentIndex]
                    let b = leg.geometry.samples[position.segmentIndex + 1]
                    let start = MKMapPoint(CLLocationCoordinate2D(latitude: a.latitude, longitude: a.longitude))
                    let end = MKMapPoint(CLLocationCoordinate2D(latitude: b.latitude, longitude: b.longitude))
                    var dx = end.x - start.x
                    let world = MKMapRect.world.width
                    if dx > world / 2 { dx -= world }; if dx < -world / 2 { dx += world }
                    var x = start.x + dx * position.segmentFraction
                    if x < 0 { x += world }; if x > world { x -= world }
                    let coordinate = MKMapPoint(x: x, y: start.y + (end.y - start.y) * position.segmentFraction).coordinate
                    markerCoordinate = coordinate
                    CATransaction.begin(); CATransaction.setDisableActions(true)
                    markerOpacity = 1
                    markerBearing = position.bearing
                    if !reduceMotion {
                        let distance = PathReplayGeometry.cameraDistance(progress: progress, close: closeDistance, departure: departureDistance, arrival: arrivalDistance)
                        applyReplayCamera(center: coordinate, distance: distance, on: map, at: link.timestamp)
                    }
                    updateMarker()
                    CATransaction.commit()
                }
                if progress >= 1 {
                    replayClock.nextPhase()
                    if leg.lastInTrip { replayPhase = .stopped }
                    else { markerOpacity = 0; replayPhase = .gap }
                }
            case .stopped:
                if let coordinate = markerCoordinate { applyReplayCamera(center: coordinate, distance: arrivalDistance, on: map, at: link.timestamp) }
                updateMarker()
                if elapsed >= 0.45 { advanceReplay() }
            case .gap:
                updateMarker()
                if elapsed >= 0.25 { advanceReplay() }
            }
        }
        private func advanceReplay() {
            replayLegIndex += 1
            if replayLegIndex >= replayLegs.count { stopReplay(notify: true) }
            else { beginReplayLeg() }
        }
        var geometry = ""
        private var appliedGeometry = ""
        private var fittedSize = CGSize.zero
        init(_ parent: SavedPlacesMap) { self.parent = parent }
        func fitIfNeeded(_ map: MKMapView) {
            // SwiftUI may first update a map at zero or provisional size. Fit
            // again at its actual size, without resetting ordinary pan/zoom.
            guard map.bounds.width > 0, map.bounds.height > 0 else { return }
            if playingID != nil {
                appliedGeometry = geometry; fittedSize = map.bounds.size
                return
            }
            // A path tap changes selection, not the user's camera. Keep this
            // policy through subsequent footer/layout updates, until explicit
            // carousel, place, period or overview navigation requests a fit.
            if parent.preserveViewport && !appliedGeometry.isEmpty {
                appliedGeometry = geometry; fittedSize = map.bounds.size
                return
            }
            guard geometry != appliedGeometry || map.bounds.size != fittedSize else { return }
            // Use MapKit's native pan/zoom glide after the initial framing.
            // Keep subsequent layout corrections animated too, so a changing
            // details panel does not interrupt recentering with a jump.
            let animate = !appliedGeometry.isEmpty && !UIAccessibility.isReduceMotionEnabled
            appliedGeometry = geometry
            fittedSize = map.bounds.size
            let trip = parent.trips.first { $0.id == parent.selectedTripID }
            let fitPaths = trip?.segments ?? parent.paths
            let points = trip != nil && !fitPaths.isEmpty ? [] : parent.items.filter { parent.focusIDs.isEmpty || parent.focusIDs.contains($0.id) }
            var coordinates = points.map(\.coordinate)
            if parent.focusIDs.isEmpty { coordinates += fitPaths.flatMap { $0.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) } } }
            fitCoordinates(map, coordinates: coordinates, focused: !parent.focusIDs.isEmpty, animated: animate)
        }
        func fitCoordinates(_ map: MKMapView, coordinates: [CLLocationCoordinate2D], focused: Bool, animated: Bool, minimumMeters: Double = 0) {
            guard let first = coordinates.first else { return }
            if coordinates.count == 1 {
                let distance = max(minimumMeters, focused ? 400 : 2000)
                map.setRegion(MKCoordinateRegion(center: first, latitudinalMeters: distance, longitudinalMeters: distance), animated: animated)
                return
            }
            let rect = framingRect(coordinates: coordinates, focused: focused, minimumMeters: minimumMeters)
            let horizontal = min(115, map.bounds.width * 0.25), vertical = min(65, map.bounds.height * 0.2)
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal), animated: animated)
        }
        private func framingRect(coordinates: [CLLocationCoordinate2D], focused: Bool, minimumMeters: Double) -> MKMapRect {
            guard let first = coordinates.first else { return .null }
            var rect = MKMapRect.null
            for coordinate in coordinates {
                let point = MKMapPoint(coordinate)
                rect = rect.union(MKMapRect(x: point.x, y: point.y, width: 1, height: 1))
            }
            let singleMinimum = coordinates.count == 1 ? (focused ? 400.0 : 2000.0) : (focused ? 80.0 : 250.0)
            let minimum = max(minimumMeters, singleMinimum) * MKMapPointsPerMeterAtLatitude(first.latitude)
            return rect.insetBy(dx: -max(0, minimum - rect.width) / 2, dy: -max(0, minimum - rect.height) / 2)
        }
        func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
            guard annotation is PlaceMapAnnotation || annotation is MKClusterAnnotation else { return nil }
            let identifier = annotation is MKClusterAnnotation ? MKMapViewDefaultClusterAnnotationViewReuseIdentifier : MKMapViewDefaultAnnotationViewReuseIdentifier
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier, for: annotation) as! PlacePercentageView
            assert((annotation is MKClusterAnnotation) == (view is PlaceClusterView))
            annotationViews.add(view)
            view.configure(showPercentages: parent.showPlacePercentages)
            view.isEnabled = !parent.playbackRunning
            view.setSelected(view.isSelected, animated: false)
            return view
        }
        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard !parent.playbackRunning else { return }
            if parent.onExpand != nil { return }
            if playingID != nil { stopReplay(notify: true) }
            if let place = view.annotation as? PlaceMapAnnotation {
                if let onPlace = parent.onPlace { onPlace(place.item.id) }
                else { parent.selectedID = place.item.id }
            } else if let cluster = view.annotation as? MKClusterAnnotation {
                let ids = cluster.memberAnnotations.compactMap { ($0 as? PlaceMapAnnotation)?.item.id }
                mapView.deselectAnnotation(cluster, animated: false)
                parent.onCluster(ids)
            }
        }
    }
}

private func tripColor(_ index: Int) -> UIColor {
    let colors: [UIColor] = [.systemTeal, .systemOrange, .systemPurple, .systemBlue, .systemPink, .systemGreen]
    return colors[index % colors.count]
}
private final class TripPolyline: MKPolyline {
    var tripID = ""
    var colorIndex = 0
    var emphasized = true
}
private final class DirectionPolylineRenderer: MKPolylineRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        super.draw(mapRect, zoomScale: zoomScale, in: context)
        guard let line = polyline as? TripPolyline, line.emphasized, line.pointCount > 1, zoomScale > 0 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.setStrokeColor(UIColor.label.cgColor)
        context.setLineWidth(2 / zoomScale)
        context.setLineCap(.round)
        var remaining: CGFloat = 65 / zoomScale
        let spacing: CGFloat = 90 / zoomScale
        let size: CGFloat = 6 / zoomScale
        let points = line.points()
        for index in 1..<line.pointCount {
            let a = point(for: points[index - 1]), b = point(for: points[index])
            let dx = b.x - a.x, dy = b.y - a.y, length = hypot(dx, dy)
            guard length > 0 else { continue }
            var offset = remaining
            while offset <= length {
                let x = a.x + dx * offset / length, y = a.y + dy * offset / length
                let ux = dx / length, uy = dy / length
                context.move(to: CGPoint(x: x - ux * size - uy * size * 0.65, y: y - uy * size + ux * size * 0.65))
                context.addLine(to: CGPoint(x: x, y: y))
                context.addLine(to: CGPoint(x: x - ux * size + uy * size * 0.65, y: y - uy * size - ux * size * 0.65))
                context.strokePath()
                offset += spacing
            }
            remaining = offset - length
        }
    }
}

/// Deliberately not an annotation: both the line and tracker are draped into
/// MapKit's ground plane, including realistic elevation and camera pitch.
private final class ReplayPositionOverlay: NSObject, MKOverlay {
    var coordinate: CLLocationCoordinate2D { .init(latitude: 0, longitude: 0) }
    var boundingMapRect: MKMapRect { .world }
}
private final class ReplayPositionRenderer: MKOverlayRenderer {
    private struct Position {
        let point: MKMapPoint
        let bearing: Double
        let opacity: Double
        let color: CGColor
    }
    // MapKit can draw different tiles concurrently. Never read mutable UI state
    // or a partially updated position from a render worker.
    private let lock = NSLock()
    private var position: Position?
    private var invalidationRadius = 0.0
    func update(point: MKMapPoint, bearing: Double, opacity: Double, color: CGColor, zoomScale: Double) {
        guard point.x.isFinite, point.y.isFinite, bearing.isFinite, zoomScale.isFinite, zoomScale > 0 else { return }
        lock.lock()
        let previous = position, oldRadius = max(invalidationRadius, 28 / zoomScale)
        position = Position(point: point, bearing: bearing, opacity: opacity, color: color)
        let radius = 28 / zoomScale
        invalidationRadius = radius
        lock.unlock()
        // Separate dirty rectangles avoid redrawing the whole world across a gap.
        if let previous {
            setNeedsDisplay(MKMapRect(x: previous.point.x - oldRadius, y: previous.point.y - oldRadius, width: oldRadius * 2, height: oldRadius * 2))
        }
        setNeedsDisplay(MKMapRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
    }
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        lock.lock(); let current = position; lock.unlock()
        guard let current, current.opacity > 0, zoomScale > 0 else { return }
        let radius = 20 / zoomScale
        guard mapRect.intersects(MKMapRect(x: current.point.x - radius, y: current.point.y - radius, width: radius * 2, height: radius * 2)) else { return }
        let center = point(for: current.point)
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: 1 / zoomScale, y: 1 / zoomScale)
        context.rotate(by: current.bearing * .pi / 180)
        context.setAlpha(current.opacity)
        context.setFillColor(current.color)
        context.fillEllipse(in: CGRect(x: -18, y: -18, width: 36, height: 36))
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
        context.setLineWidth(1.5)
        context.strokeEllipse(in: CGRect(x: -18, y: -18, width: 36, height: 36))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.move(to: CGPoint(x: 0, y: -12))
        context.addLine(to: CGPoint(x: 9, y: 10))
        context.addLine(to: CGPoint(x: 0, y: 6))
        context.addLine(to: CGPoint(x: -9, y: 10))
        context.closePath(); context.fillPath()
    }
}
