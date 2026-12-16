import SwiftUI
import MapKit

@main struct LocationRecapApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Group {
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--map-cluster-preview") {
                    MapClusterPreview()
                } else {
                    ContentView()
                }
#else
                ContentView()
#endif
            }.environmentObject(store)
                .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in store.refresh() }
        }
            .onChange(of: phase) { _, value in
                if value == .active { store.refresh(); if UserDefaults.standard.bool(forKey: "visits.notifications.permissionSetup.v1") { store.advancePermissionSetup() } else { store.prepareFirstLaunch() }; Task { await store.refreshNotificationStatus(); await store.resolveUnknown() } }
                if value == .background { store.persist() }
            }
    }
}
func duration(_ seconds: Double) -> String {
    let minutes = max(0, Int(seconds) / 60)
    return minutes < 60 ? "\(minutes) m" : "\(minutes / 60) h \(minutes % 60) m"
}
func detailPercent(_ seconds: Double, total: Double) -> String {
    (total > 0 ? seconds / total : 0).formatted(.percent.precision(.fractionLength(2)))
}
struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var grain: PeriodGrain = .day
    @State private var selectedDate = Date()
    @State private var replay = 0
    @State private var includeTravel = false
    @State private var selectedTab = 0
    var body: some View {
        TabView(selection: $selectedTab) {
            Dashboard(grain: $grain, selectedDate: $selectedDate, replay: $replay, includeTravel: $includeTravel).tabItem { Label("Recap", systemImage: "chart.bar.fill") }.tag(0)
            VisitList().tabItem { Label("Visits", systemImage: "mappin.and.ellipse") }.tag(1)
                .badge(PendingVisits.count(store.data.visits, places: store.data.places))
            SettingsView().tabItem { Label("Capture", systemImage: "location.fill") }.tag(2)
        }.tint(.teal)
            .task { store.prepareFirstLaunch() }
            .onChange(of: store.notificationVisitID) { _, id in if id != nil { selectedTab = 1 } }
            .sheet(isPresented: Binding(get: { store.notificationVisitID != nil }, set: { if !$0 { store.notificationVisitID = nil } })) {
                NavigationStack {
                    if let id = store.notificationVisitID, store.data.visits.contains(where: { $0.id == id }) {
                        VisitDetail(id: id).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { store.notificationVisitID = nil } } }
                    } else { ContentUnavailableView("Visit unavailable", systemImage: "mappin.slash") }
                }.tint(.teal)
            }
    }
}
struct Dashboard: View {
    @EnvironmentObject var store: Store
    @Binding var grain: PeriodGrain
    @Binding var selectedDate: Date
    @Binding var replay: Int
    @Binding var includeTravel: Bool
    @State private var settingHome = false
    @State private var editingLayout = false
    @State private var choosingPeriod = false
    @State private var showingInfo = false
    @State private var showingMap = false
    @AppStorage("map.showTravelPath") private var showTravelPath = true
    @State private var showAllPlaces = false
    @State private var showAllGeography = false
    @State private var geographyLevel = 0
    @AppStorage("recap.layout.v1") private var previousLayoutValue = ""
    @AppStorage("recap.layout.v2") private var layoutValue = ""
    private var cards: [InsightCard] {
        layoutValue.isEmpty ? InsightCard.addingMapToLayout(previousLayoutValue) : InsightCard.decodeLayout(layoutValue)
    }
    private var layoutBinding: Binding<[InsightCard]> {
        Binding(get: { cards }, set: { layoutValue = InsightCard.encodeLayout($0) })
    }
    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let start = Calendar.current.startOfDay(for: context.date)
                let fixture = Replay.day(start: start)
                let visits = replay == 1 ? fixture.0 : replay == 2 ? Replay.travel(start: start) : store.data.visits
                let places = replay == 1 ? fixture.1 : replay == 2 ? [] : store.data.places
                let window = replay == 0 ? Aggregation.window(containing: selectedDate, grain: grain, now: context.date) : DateInterval(start: start, duration: 86400)
                let t = Aggregation.totals(visits: visits, places: places, window: window, includeTravel: includeTravel, ongoingUntil: replay == 0 ? context.date : nil, samples: replay == 0 ? (store.data.geographySamples ?? []) : [])
                let geography = GeographyTimeline.totals(samples: replay == 0 ? (store.data.geographySamples ?? []) : Replay.geography(start: start), window: window, legacyVisits: replay == 0 ? store.data.visits : [], cutover: replay == 0 ? store.data.geographyStartedAt : nil, stationary: replay == 0 ? (store.data.stationaryStays ?? []) : [], activeSession: replay == 0 ? store.geographySession : nil, backfillThrough: replay == 0 ? store.data.geographyBackfillThrough : nil, ongoingUntil: replay == 0 ? context.date : nil)
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        VStack(spacing: 12) {
                            RecapPeriodControl(grain: $grain, selectedDate: $selectedDate, replay: replay, now: context.date) { choosingPeriod = true }
                            Toggle("Include travel time", isOn: $includeTravel)
                                .font(.subheadline).padding(.horizontal, 2)
                        }
                        if replay == 0 && HomePlace.current(in: store.data.places) == nil {
                            Button { settingHome = true } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "house").font(.title3)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("You haven’t set Home yet").font(.subheadline.weight(.semibold))
                                        Text(HomePlace.suggestion(visits: store.data.visits, places: store.data.places, now: context.date) == nil ? "Choose a recorded visit to set it." : "A possible Home is ready to review.").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                }.foregroundStyle(.primary).padding(16)
                                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                            }.buttonStyle(.plain)
                        }
                        ForEach(cards) { card in
                            insight(card, totals: t, geography: geography, visits: visits, places: places, window: window)
                        }
                        if cards.isEmpty {
                            ContentUnavailableView {
                                Label("Make this recap yours", systemImage: "rectangle.3.group")
                            } description: {
                                Text("Choose the insights you want to see.")
                            } actions: {
                                Button("Add insights") { editingLayout = true }.buttonStyle(.borderedProminent)
                            }
                        }
                    }.padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 32)
                }
                .background(Color(uiColor: .systemBackground))
                .sheet(isPresented: $choosingPeriod) {
                    NavigationStack {
                        List {
                            if replay == 0 {
                                RecapPeriodPicker(grain: $grain, selectedDate: $selectedDate, now: context.date, window: window)
                            } else {
                                Section { Text("Demo data shows a synthetic 24-hour day.") }
                                Section { Button("Show my iPhone history") { replay = 0 } }
                            }
                        }.navigationTitle("Choose period").navigationBarTitleDisplayMode(.inline)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { choosingPeriod = false } } }
                    }.tint(.teal)
                }
            }
            .navigationTitle("Recap")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editingLayout = true } label: { Image(systemName: "rectangle.3.group") }
                        .accessibilityLabel("Edit layout")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Data", selection: $replay) {
                            Text("My iPhone").tag(0)
                            Text("Sample day · demo").tag(1)
                            Text("Travel replay · demo").tag(2)
                        }
                        Button("How time is calculated", systemImage: "info.circle") { showingInfo = true }
                    } label: { Image(systemName: "ellipsis") }
                        .accessibilityLabel("Recap options")
                }
            }
            .sheet(isPresented: $settingHome) { HomeSetupView() }
            .sheet(isPresented: $editingLayout) { LayoutEditor(cards: layoutBinding) }
            .sheet(isPresented: $showingInfo) { RecapCalculationInfo() }
            .fullScreenCover(isPresented: $showingMap) {
                MapDashboard(grain: $grain, selectedDate: $selectedDate, replay: $replay, showsCloseButton: true)
            }
            .onAppear {
                if layoutValue.isEmpty { layoutValue = InsightCard.encodeLayout(InsightCard.addingMapToLayout(previousLayoutValue)) }
            }
        }
    }
    @ViewBuilder private func insight(_ card: InsightCard, totals t: Totals, geography: GeographyTotals, visits: [Visit], places: [SavedPlace], window: DateInterval) -> some View {
        switch card {
        case .placesMap:
            RecapPlacesMap(items: PlaceMapItem.items(places: places, totals: t), total: t.tracked + t.travel,
                trips: showTravelPath ? TravelPath.trips(visits: visits, places: places, samples: replay == 0 ? (store.data.routeSamples ?? store.data.geographySamples ?? []) : Replay.geography(start: window.start), window: window) : [],
                framingKey: "\(replay)-\(grain.rawValue)-\(window.start.timeIntervalSince1970)") { showingMap = true }
        case .summary:
            RecapSummary(totals: t, demo: replay != 0)
        case .visits:
            VStack(alignment: .leading, spacing: 20) {
                sectionHeading("Visits Breakdown", subtitle: includeTravel ? "Share of visit and travel time" : "Share of visit time")
                let keys = rankedKeys(t.places)
                if keys.isEmpty && (!includeTravel || t.travel == 0) {
                    emptyInsight("No visits yet", message: "Your stops will appear here as they’re detected. You can also choose an earlier period.", symbol: "mappin.and.ellipse")
                } else {
                    ForEach(Array((showAllPlaces ? keys : Array(keys.prefix(4))).enumerated()), id: \.element) { index, key in
                        RecapBreakdownRow(name: key, seconds: t.places[key]!, total: t.accounted, color: RecapStyle.series(index), ongoing: t.ongoingPlaces.contains(key))
                    }
                    if keys.count > 4 {
                        Button(showAllPlaces ? "Show fewer places" : "All \(keys.count) places") { showAllPlaces.toggle() }
                            .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    if includeTravel {
                        RecapBreakdownRow(name: "Travel", seconds: t.travel, total: t.accounted, color: .orange, symbol: "arrow.triangle.swap")
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 14) {
                                Text("Estimated from the gaps between recorded stops.").font(.caption).foregroundStyle(.secondary)
                                let intervals = Aggregation.travelIntervals(visits: visits, window: window)
                                if intervals.isEmpty { Text("No travel between recorded stops.").font(.subheadline).foregroundStyle(.secondary) }
                                ForEach(intervals, id: \.start) { interval in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("\(interval.start.formatted(date: .abbreviated, time: .shortened)) → \(interval.end.formatted(date: .abbreviated, time: .shortened))")
                                        Text(duration(interval.duration)).foregroundStyle(.secondary)
                                    }.font(.caption)
                                }
                            }.padding(.top, 12)
                        } label: {
                            Text("Travel intervals").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }.font(.subheadline).tint(.secondary)
                    }
                }
            }.padding(.top, 4)
        case .geography:
            VStack(alignment: .leading, spacing: 20) {
                sectionHeading("Geography Breakdown", subtitle: "Share of location-covered time")
                Picker("Geography level", selection: $geographyLevel) {
                    Text("Cities").tag(0)
                    Text("Regions").tag(1)
                    Text("Countries").tag(2)
                    Text("Continents").tag(3)
                }.pickerStyle(.segmented)
                let values = geographyValues(geography)
                let keys = rankedKeys(values)
                if keys.isEmpty {
                    emptyInsight("Finding your geography", message: "Geography time appears as location readings resolve.", symbol: "globe.americas")
                } else {
                    ForEach(Array((showAllGeography ? keys : Array(keys.prefix(3))).enumerated()), id: \.element) { index, key in
                        RecapBreakdownRow(name: geographyLevel < 2 ? shortGeography(key) : key, seconds: values[key]!, total: geography.covered, color: RecapStyle.series(index), subtitle: geographyLevel < 2 ? geographyContext(key) : nil)
                    }
                    if keys.count > 3 {
                        Button(showAllGeography ? "Show fewer" : "Show all \(keys.count)") { showAllGeography.toggle() }
                            .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    if geography.stationaryEstimated > 0 || geography.visitEstimated > 0 {
                        Label("Includes estimated time", systemImage: "clock").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.padding(.top, 4)
        case .tags:
            VStack(alignment: .leading, spacing: 20) {
                sectionHeading("Tags Breakdown", subtitle: "A bigger picture of your places")
                if t.tags.isEmpty {
                    emptyInsight("Connect your places", message: "Add tags like Campus or Restaurants to saved places in Capture.", symbol: "tag")
                }
                ForEach(Array(rankedKeys(t.tags).enumerated()), id: \.element) { index, tag in
                    NavigationLink {
                        TagBreakdownDetail(tag: tag, totals: t, places: places)
                    } label: {
                        HStack(spacing: 16) {
                            RecapBreakdownRow(name: tag, seconds: t.tags[tag]!, total: t.accounted, color: RecapStyle.series(index))
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if !t.tags.isEmpty { Text("Tags can overlap. A place may belong to more than one.").font(.caption).foregroundStyle(.secondary) }
            }.padding(.top, 4)
        }
    }
    private func geographyValues(_ geography: GeographyTotals) -> [String: Double] {
        switch geographyLevel {
        case 1: return geography.regions
        case 2: return geography.countries
        case 3: return geography.continents
        default: return geography.cities
        }
    }
    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.semibold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }
    private func emptyInsight(_ title: String, message: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).frame(width: 32)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.vertical, 12)
    }
    private func rankedKeys(_ values: [String: Double]) -> [String] {
        values.keys.sorted { values[$0] == values[$1] ? $0 < $1 : values[$0]! > values[$1]! }
    }
    private func shortGeography(_ value: String) -> String { value.components(separatedBy: ", ").first ?? value }
    private func geographyContext(_ value: String) -> String? {
        let rest = value.components(separatedBy: ", ").dropFirst().joined(separator: ", ")
        return rest.isEmpty ? nil : rest
    }
}

enum RecapStyle {
    static func series(_ index: Int) -> Color {
        [Color.teal, .blue, .indigo, .purple][index % 4]
    }
}

struct RecapPeriodControl: View {
    @Binding var grain: PeriodGrain
    @Binding var selectedDate: Date
    let replay: Int
    let now: Date
    var compact = false
    var choose: () -> Void
    var body: some View {
        HStack(spacing: 4) {
            Button { selectedDate = grain.shifted(from: selectedDate, by: -1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }.disabled(replay != 0).accessibilityLabel("Previous \(grain.rawValue.lowercased())")
            Button(action: choose) {
                HStack(spacing: 8) {
                    Text(replay == 0 ? (compact && grain == .day ? selectedDate.formatted(.dateTime.month(.abbreviated).day().year()) : RecapPeriodPicker.label(grain: grain, date: selectedDate)) : replay == 1 ? "Sample day · demo" : "Travel replay · demo")
                        .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }.frame(maxWidth: .infinity, minHeight: 44)
            }.accessibilityHint("Choose a day, week, month or year")
            Button { selectedDate = grain.shifted(from: selectedDate, by: 1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }.disabled(replay != 0 || grain.interval(containing: selectedDate).end > now)
                .accessibilityLabel("Next \(grain.rawValue.lowercased())")
        }.buttonStyle(.plain)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.08)) }
    }
}

struct RecapBreakdownRow: View {
    let name: String
    let seconds: Double
    let total: Double
    let color: Color
    var ongoing = false
    var symbol: String? = nil
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    rowTitle.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 4)
                    Text(duration(seconds)).font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize()
                    Text(detailPercent(seconds, total: total)).font(.caption).foregroundStyle(.secondary).monospacedDigit().fixedSize()
                }
                VStack(alignment: .leading, spacing: 5) {
                    rowTitle
                    Text("\(duration(seconds)) · \(detailPercent(seconds, total: total))").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            GeometryReader { proxy in
                Capsule().fill(color.opacity(0.12))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: proxy.size.width * min(1, max(0, total > 0 ? seconds / total : 0)))
                    }
            }.frame(height: 5).accessibilityHidden(true)
            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
        }.accessibilityElement(children: .combine)
    }
    private var rowTitle: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
            Text(name).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            if ongoing { Image(systemName: "clock").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Includes ongoing estimate") }
        }
    }
}

struct RecapSummary: View {
    let totals: Totals
    let demo: Bool
    @State private var showDetails = false
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize = 46
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your time, accounted for").font(.title3.weight(.medium))
                Text(duration(totals.accounted)).font(.system(size: timeSize, weight: .semibold, design: .rounded))
                    .monospacedDigit().contentTransition(.numericText())
                Text("of \(duration(totals.elapsed)) \(demo ? "in this sample day" : "elapsed")")
                    .font(.subheadline).foregroundStyle(.secondary)
                if totals.ongoing > 0 {
                    Label("Includes \(duration(totals.ongoing)) ongoing · estimated", systemImage: "clock")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            GeometryReader { proxy in
                HStack(spacing: 0) {
                    Rectangle().fill(Color.teal).frame(width: width(totals.tracked, in: proxy.size.width))
                    Rectangle().fill(Color.orange).frame(width: width(totals.travel, in: proxy.size.width))
                    Rectangle().fill(Color(uiColor: .systemGray4)).frame(maxWidth: .infinity)
                }.clipShape(RoundedRectangle(cornerRadius: 5))
            }.frame(height: 14).accessibilityLabel("Time coverage")
                .accessibilityValue("\(duration(totals.tracked)) visits, \(duration(totals.travel)) travel, \(duration(totals.missing)) unaccounted for")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { legend("Visits", color: .teal); legend("Travel", color: .orange); legend("Unaccounted", color: Color(uiColor: .systemGray4)) }
                VStack(alignment: .leading, spacing: 8) { legend("Visits", color: .teal); legend("Travel", color: .orange); legend("Unaccounted", color: Color(uiColor: .systemGray4)) }
            }
            DisclosureGroup(isExpanded: $showDetails) {
                VStack(spacing: 12) {
                    LabeledContent("Visit time", value: duration(totals.tracked))
                    LabeledContent(totals.includesTravel ? "Included travel" : "Travel excluded", value: duration(totals.travel))
                    LabeledContent("Unaccounted for", value: duration(totals.missing))
                    if totals.ongoing > 0 {
                        Label("\(duration(totals.ongoing)) ongoing · estimated", systemImage: "clock")
                            .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.secondary)
                    }
                }.font(.subheadline).padding(.top, 14)
            } label: {
                HStack {
                    Text("Time details").font(.subheadline.weight(.medium))
                    Spacer()
                    Text("\(duration(totals.missing)) unaccounted").font(.caption).foregroundStyle(.secondary)
                }.frame(minHeight: 44)
            }.tint(.secondary)
        }.padding(.vertical, 8)
    }
    private func width(_ seconds: Double, in available: CGFloat) -> CGFloat {
        available * min(1, max(0, totals.elapsed > 0 ? seconds / totals.elapsed : 0))
    }
    private func legend(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct RecapCalculationInfo: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Visits and travel") {
                    Text("Visit time includes the current stay estimate, updated every minute. Apple’s departure update replaces that estimate when it arrives.")
                    Text("Include travel time adds estimated time between recorded stops to the main total and place percentages. Travel stays separate from genuine missing data, even with the toggle off.")
                }
                Section("Geography") {
                    Text("Cities and regions use an independent timeline of location readings and monitored-area estimates. Their percentages use location-covered time, so they are not added to visit totals.")
                    Text("Earlier history may include time estimated from recorded visits. Gaps, delayed readings and unresolved locations can affect coverage.")
                }
                Section("Calendar") {
                    Text("Periods use the current device time zone: \(TimeZone.current.identifier). Weeks begin on Monday. The current period ends at now.")
                }
                Section("Tags") {
                    Text("Tags group saved places and apply to their past and future visits. A place can have multiple tags, so tag percentages can add up to more than 100%.")
                }
            }.navigationTitle("About your recap").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct RecapPeriodPicker: View {
    @Binding var grain: PeriodGrain
    @Binding var selectedDate: Date
    let now: Date
    let window: DateInterval
    var body: some View {
        Section("Period") {
            Picker("Group by", selection: $grain) {
                ForEach(PeriodGrain.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            HStack {
                Button { selectedDate = grain.shifted(from: selectedDate, by: -1) } label: {
                    Image(systemName: "chevron.left").padding(8)
                }.buttonStyle(.borderless).accessibilityLabel("Previous \(grain.rawValue.lowercased())")
                Spacer()
                Text(periodLabel).font(.headline).multilineTextAlignment(.center)
                Spacer()
                Button { selectedDate = grain.shifted(from: selectedDate, by: 1) } label: {
                    Image(systemName: "chevron.right").padding(8)
                }.buttonStyle(.borderless)
                    .accessibilityLabel("Next \(grain.rawValue.lowercased())")
                    .disabled(grain.interval(containing: selectedDate).end > now)
            }
            DatePicker(grain == .day ? "Choose day" : "Choose date in \(grain.rawValue.lowercased())", selection: $selectedDate, in: ...now, displayedComponents: .date)
            Button("Go to current \(grain.rawValue.lowercased())") { selectedDate = now }
                .disabled(grain.interval(containing: selectedDate).start == grain.interval(containing: now).start)
            Text("\(window.start.formatted(date: .abbreviated, time: .shortened)) → \(window.end.formatted(date: .abbreviated, time: .shortened)) · \(TimeZone.current.identifier)")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private var periodLabel: String { Self.label(grain: grain, date: selectedDate) }
    static func label(grain: PeriodGrain, date: Date) -> String {
        let period = grain.interval(containing: date)
        let lastDay = PeriodGrain.calendar().date(byAdding: .day, value: -1, to: period.end)!
        switch grain {
        case .day: return period.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
        case .week: return "\(period.start.formatted(.dateTime.month(.abbreviated).day().year())) – \(lastDay.formatted(.dateTime.month(.abbreviated).day().year()))"
        case .month: return period.start.formatted(.dateTime.month(.wide).year())
        case .year: return period.start.formatted(.dateTime.year())
        }
    }
}
struct LayoutEditor: View {
    @Binding var cards: [InsightCard]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Period picker and travel toggle stay at the top", systemImage: "pin.fill")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section("Visible insights · drag to reorder") {
                    if cards.isEmpty { Text("Add an insight below to build your layout.").foregroundStyle(.secondary) }
                    ForEach(cards) { card in
                        HStack(alignment: .top, spacing: 12) {
                            Button {
                                withAnimation { cards.removeAll { $0 == card } }
                            } label: {
                                Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(.red)
                            }.buttonStyle(.borderless).accessibilityLabel("Hide \(card.title)")
                            Text(card.title).font(.headline).padding(.top, 3)
                        }.padding(.vertical, 8)
                    }.onMove { from, to in cards.move(fromOffsets: from, toOffset: to) }
                }
                Section("Available insights") {
                    ForEach(InsightCard.allCases.filter { !cards.contains($0) }) { card in
                        HStack(alignment: .top, spacing: 12) {
                            Button {
                                withAnimation { cards.append(card) }
                            } label: {
                                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.teal)
                            }.buttonStyle(.borderless).accessibilityLabel("Add \(card.title)")
                            VStack(alignment: .leading, spacing: 4) {
                                Text(card.title).font(.headline)
                                if card == .tags {
                                    Text("Groups time by saved-place tags").font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.top, 3)
                        }.padding(.vertical, 8)
                    }
                }
                Section { Button("Reset to default layout") { withAnimation { cards = InsightCard.defaults } } }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Edit layout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
struct VisitList: View {
    @EnvironmentObject var store: Store
    private func groupedVisits() -> [(day: Date, visits: [Visit])] {
        let visits = Reconciliation.canonical(store.data.visits)
        let groups = Dictionary(grouping: visits) { visit in
            Calendar.current.startOfDay(for: visit.arrival ?? visit.departure ?? .distantPast)
        }
        return groups.keys.sorted(by: >).map { day in (day, groups[day]!.sorted { ($0.arrival ?? $0.departure ?? .distantPast) > ($1.arrival ?? $1.departure ?? .distantPast) }) }
    }
    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8, pinnedViews: [.sectionHeaders]) {
                        let pending = PendingVisits.count(store.data.visits, places: store.data.places)
                        if pending > 0 {
                            Label("\(pending) \(pending == 1 ? "stop needs" : "stops need") a name", systemImage: "exclamationmark.circle")
                                .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        }
                        if store.data.visits.isEmpty {
                            ContentUnavailableView("Your stops, in order", systemImage: "mappin.and.ellipse", description: Text("When your iPhone detects a visit, you’ll find its arrival and departure here."))
                                .padding(.top, 48)
                        }
                        ForEach(groupedVisits(), id: \.day) { group in
                            Section {
                                ForEach(group.visits) { visit in
                                    NavigationLink { VisitDetail(id: visit.id) } label: {
                                        VisitTimelineRow(visit: visit, places: store.data.places, current: Aggregation.ongoingVisit(visits: store.data.visits, now: context.date, samples: store.data.geographySamples ?? [])?.id == visit.id,
                                            away: Aggregation.departureEvidence(for: visit, samples: store.data.geographySamples ?? [], now: context.date) != nil, now: context.date)
                                    }.buttonStyle(.plain)
                                }
                            } header: {
                                Text(dayLabel(group.day))
                                    .font(.title3.weight(.semibold))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 12)
                                    .background(Color(uiColor: .systemBackground))
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }.padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 32)
                }
                // Keep cards inside the safe-area viewport, including during
                // overscroll, rather than letting them bleed behind the status bar.
                .clipped()
                .background(Color(uiColor: .systemBackground))
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        }
    }
    private func dayLabel(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        if day == Calendar.current.startOfDay(for: .distantPast) { return "Date not reported" }
        return day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year())
    }
}

struct VisitTimelineRow: View {
    let visit: Visit
    let places: [SavedPlace]
    let current: Bool
    let away: Bool
    let now: Date
    private var pending: Bool { PendingVisits.needsName(visit, places: places) }
    private var placeName: String {
        if visit.isMiscellaneous == true { return "Miscellaneous" }
        if case .assigned(let id) = Matching.place(visit, in: places), let place = places.first(where: { $0.id == id }) { return place.name }
        return visit.geography?.city ?? "Unnamed stop"
    }
    private var background: Color {
        if current { return Color(uiColor: .systemGray5) }
        if pending { return Color.orange.opacity(0.08) }
        return Color(uiColor: .secondarySystemBackground)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if case .assigned(let id) = Matching.place(visit, in: places), places.first(where: { $0.id == id })?.isHome == true {
                            Image(systemName: "house.fill").accessibilityLabel("Home")
                        }
                        Text(placeName).fixedSize(horizontal: false, vertical: true)
                    }.font(.headline).foregroundStyle(.primary)
                    if let geo = visit.geography, geo.city != placeName {
                        Text([geo.city, geo.region].compactMap { $0 }.joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).padding(.top, 5)
            }
            if current {
                Label("Latest detected stop", systemImage: "location.fill").font(.caption.weight(.semibold)).foregroundStyle(.teal)
            } else if pending {
                Label("Name this visit", systemImage: "exclamationmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(.orange)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 20) {
                    timeLabel("Arrival", date: visit.arrival, missing: "Not reported")
                    Spacer(minLength: 0)
                    timeLabel("Departure", date: visit.departure, missing: "Not reported yet")
                }
                VStack(alignment: .leading, spacing: 12) {
                    timeLabel("Arrival", date: visit.arrival, missing: "Not reported")
                    timeLabel("Departure", date: visit.departure, missing: "Not reported yet")
                }
            }
            if let arrival = visit.arrival, let departure = visit.departure, departure > arrival {
                Text(duration(departure.timeIntervalSince(arrival))).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            } else if current, let arrival = visit.arrival {
                Text("\(duration(now.timeIntervalSince(arrival))) so far · estimated").font(.caption).foregroundStyle(.secondary)
            } else if visit.departure == nil {
                Text(away ? "Detected elsewhere · awaiting departure" : "Awaiting departure update").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
    }
    private func timeLabel(_ title: String, date: Date?, missing: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title):").font(.caption).foregroundStyle(.secondary)
            if let date {
                Text(date.formatted(date: visit.arrival.map { Calendar.current.isDate($0, inSameDayAs: date) } == true ? .omitted : .abbreviated, time: .shortened))
                    .font(.subheadline.weight(.medium)).foregroundStyle(.primary).monospacedDigit()
            } else {
                Text(missing).font(.subheadline).foregroundStyle(.secondary)
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}

struct VisitDetail: View {
    @EnvironmentObject var store: Store
    let id: UUID
    @State private var name = ""
    @State private var radius = 150.0
    @StateObject private var nearby = NearbyPlaceSearch()
    @State private var pendingSuggestion: PlaceSuggestion?
    @State private var duplicatePlaceID: UUID?
    @State private var placeDraft: NewPlaceDraft?
    @State private var editingPlace: SavedPlace?
    private var assignedPlace: SavedPlace? {
        guard let visit = store.data.visits.first(where: { $0.id == id }),
              case .assigned(let placeID) = Matching.place(visit, in: store.data.places) else { return nil }
        return store.data.places.first { $0.id == placeID }
    }
    private func loadPlaceDraft() {
        radius = assignedPlace?.radius ?? 150
        name = ""
    }
    var body: some View {
        if let index = store.data.visits.firstIndex(where: { $0.id == id }) {
            let v = store.data.visits[index]
            let center = CLLocationCoordinate2D(latitude: v.latitude, longitude: v.longitude)
            let circleCenter = assignedPlace.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) } ?? center
            Form {
                Section {
                    Map(initialPosition: .region(MKCoordinateRegion(center: circleCenter, latitudinalMeters: max(2000, (assignedPlace?.radius ?? 150) * 3), longitudinalMeters: max(2000, (assignedPlace?.radius ?? 150) * 3)))) {
                        if let place = assignedPlace {
                            Marker(place.name, systemImage: place.isHome == true ? "house.fill" : "mappin", coordinate: circleCenter).tint(.teal)
                            if Matching.distance(v.latitude, v.longitude, place.latitude, place.longitude) > 15 {
                                Annotation("Detected visit", coordinate: center) {
                                    Circle().fill(.blue).frame(width: 12, height: 12).overlay { Circle().stroke(.white, lineWidth: 2) }
                                }.annotationTitles(.visible)
                            }
                        } else {
                            Marker("Detected visit", coordinate: center).tint(.blue)
                        }
                        if v.isMiscellaneous != true {
                            MapCircle(center: circleCenter, radius: radius).foregroundStyle(.teal.opacity(0.2))
                        }
                        ForEach(PlaceSuggestions.canSuggest(v, places: store.data.places) ? nearby.suggestions : []) { suggestion in
                            Marker(suggestion.name, coordinate: CLLocationCoordinate2D(latitude: suggestion.latitude, longitude: suggestion.longitude)).tint(.orange)
                        }
                    }.frame(height: 260).id("\(id)-\(circleCenter.latitude)-\(circleCenter.longitude)")
                    if let place = assignedPlace {
                        HStack {
                            Label(place.name, systemImage: place.isHome == true ? "house.fill" : "mappin").foregroundStyle(.teal)
                            if Matching.distance(v.latitude, v.longitude, place.latitude, place.longitude) > 15 {
                                Spacer()
                                Label("Detected visit", systemImage: "circle.fill").foregroundStyle(.blue)
                            }
                        }.font(.caption).accessibilityElement(children: .combine)
                    }
                    Text("Accuracy: ±\(Int(v.accuracy)) m · \(v.latitude), \(v.longitude)").font(.caption)
                }
                Section("Assignment") {
                    Picker("Assign this visit", selection: Binding(get: { assignedPlace?.isHome == true ? VisitAssignment.home : VisitAssignment.selection(for: v) }, set: { value in
                        if value == .home { requestHome(for: v); return }
                        VisitAssignment.apply(value, to: &store.data.visits[index])
                        store.persist()
                    })) {
                        Text("Automatic").tag(VisitAssignment.automatic)
                        Text("Miscellaneous").tag(VisitAssignment.miscellaneous)
                        Text("No saved place").tag(VisitAssignment.unassigned)
                        Label("Home", systemImage: "house.fill").tag(VisitAssignment.home)
                        ForEach(store.data.places.filter { $0.isHome != true }) { Text($0.name).tag(VisitAssignment.place($0.id)) }
                    }
                    Text("Current assignment: \(matchLabel(v))").font(.caption).foregroundStyle(.secondary)
                }
                if PlaceSuggestions.canSuggest(v, places: store.data.places) {
                    Section("Suggested places · Apple Maps") {
                        Text("Nearby options, not a confirmed location. Choose a name to save and assign this visit, or enter your own below.").font(.caption).foregroundStyle(.secondary)
                        if nearby.loading { ProgressView("Finding nearby places…") }
                        ForEach(nearby.suggestions) { suggestion in
                            Button {
                                if PlaceSuggestions.existingPlace(for: suggestion, in: store.data.places) != nil { pendingSuggestion = suggestion }
                                else { placeDraft = NewPlaceDraft(kind: .suggestion(suggestion), name: suggestion.name,
                                    circle: PlaceCircle(latitude: suggestion.latitude, longitude: suggestion.longitude, radius: radius)) }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(suggestion.name).font(.headline)
                                    Text("\(Int(suggestion.distance.rounded())) m from visit · \(suggestion.address)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        if let message = nearby.message { Text(message).font(.caption) }
                        Button("Retry nearby search") { Task { await nearby.load(for: v) } }.disabled(nearby.loading)
                        Text("Search sends this visit’s coordinates to Apple. Saved places change only when you confirm. You can position a new place and adjust its radius before saving.").font(.caption).foregroundStyle(.secondary)
                    }
                    .task(id: id) { await nearby.load(for: v) }
                    .onDisappear { nearby.cancel() }
                }
                if let place = assignedPlace {
                    Section("Saved place") {
                        HStack {
                            if place.isHome == true { Image(systemName: "house.fill") }
                            Text(place.name)
                        }.font(.headline)
                        if HomePlace.current(in: store.data.places) == nil {
                            Button("Set as Home", systemImage: "house") { requestHome(for: v) }
                        }
                        NavigationLink {
                            PlaceTagEditor(placeID: place.id)
                        } label: {
                            LabeledContent("Tags", value: PlaceTags.cleaned(place.tags ?? []).joined(separator: ", ").isEmpty ? "None" : PlaceTags.cleaned(place.tags ?? []).joined(separator: ", "))
                        }
                        Button("Edit location", systemImage: "mappin.and.ellipse") { editingPlace = place }
                        Slider(value: $radius, in: 25...1000, step: 25)
                            .accessibilityLabel("Matching radius")
                            .accessibilityValue("\(Int(radius)) meters")
                        Text("Matching radius: \(Int(radius)) meters")
                        Button("Save changes") {
                            var updated = store.data
                            if PlaceNaming.saveRadius(radius, placeID: place.id, visitID: id, visits: &updated.visits, places: &updated.places) {
                                store.data = updated
                                store.persist()
                            }
                        }.disabled(radius == place.radius)
                    }
                } else if v.isMiscellaneous != true {
                    Section("Save a new place") {
                        TextField("Home, Work, Gym…", text: $name)
                        Slider(value: $radius, in: 25...1000, step: 25)
                            .accessibilityLabel("Matching radius")
                            .accessibilityValue("\(Int(radius)) meters")
                        Text("Matching radius: \(Int(radius)) meters")
                        Button("Position and save") {
                            let key = PlaceNaming.key(name)
                            if key == "home", let home = HomePlace.current(in: store.data.places) { duplicatePlaceID = home.id }
                            else if let existing = store.data.places.first(where: { PlaceNaming.key($0.name) == key }) { duplicatePlaceID = existing.id }
                            else { placeDraft = NewPlaceDraft(kind: .custom(name), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                circle: PlaceCircle(latitude: v.latitude, longitude: v.longitude, radius: radius)) }
                        }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

            }.navigationTitle("Visit details")
                .toolbar(.visible, for: .navigationBar)
                .sheet(item: $placeDraft) { draft in
                    PlaceLocationEditor(name: draft.name, circle: draft.circle, detectedVisit: v,
                        isHome: draft.isHome, saveTitle: draft.isHome ? "Set Home" : "Save and assign") { circle in
                        saveDraft(draft, circle: circle)
                    }
                }
                .sheet(item: $editingPlace) { place in
                    SavedPlaceLocationEditor(placeID: place.id, detectedVisit: v)
                }
                .onAppear { loadPlaceDraft() }
                .onChange(of: assignedPlace?.id) { _, _ in loadPlaceDraft() }
                .onChange(of: assignedPlace?.radius) { _, value in radius = value ?? 150 }
                .alert("Save and assign this place?", isPresented: Binding(get: { pendingSuggestion != nil }, set: { if !$0 { pendingSuggestion = nil } })) {
                    Button("Save and assign") {
                        if let suggestion = pendingSuggestion {
                            var updated = store.data
                            if PlaceSuggestions.confirm(suggestion, visitID: id, radius: radius, visits: &updated.visits, places: &updated.places) {
                                store.data = updated
                                store.persist()
                            }
                        }
                        pendingSuggestion = nil
                    }
                    Button("Cancel", role: .cancel) { pendingSuggestion = nil }
                } message: {
                    Text("\(pendingSuggestion?.name ?? "")\n\(pendingSuggestion?.address ?? "")\nAn existing saved location with this name will be reused; its circle stays unchanged.")
                }
                .alert("Location already exists", isPresented: Binding(get: { duplicatePlaceID != nil }, set: { if !$0 { duplicatePlaceID = nil } })) {
                    Button("Use existing location") {
                        if let placeID = duplicatePlaceID {
                            VisitAssignment.apply(.place(placeID), to: &store.data.visits[index])
                            store.persist()
                            name = ""
                        }
                        duplicatePlaceID = nil
                    }
                    Button("Cancel", role: .cancel) { duplicatePlaceID = nil }
                } message: {
                    Text("A location named \"\(store.data.places.first(where: { $0.id == duplicatePlaceID })?.name ?? name)\" already exists. Use it for this visit or choose a different name.")
                }
        }
    }
    private func requestHome(for visit: Visit) {
        if HomePlace.current(in: store.data.places) != nil { store.assignHome(visitID: visit.id); return }
        let circle = assignedPlace.map(PlaceCircle.init) ?? PlaceCircle(latitude: visit.latitude, longitude: visit.longitude, radius: radius)
        placeDraft = NewPlaceDraft(kind: .home, name: "Home", circle: circle)
    }
    private func saveDraft(_ draft: NewPlaceDraft, circle: PlaceCircle) -> String? {
        if case .home = draft.kind {
            return store.assignHome(visitID: id, circle: circle) ? nil : store.persistenceError ?? "This visit is no longer available."
        }
        var updated = store.data
        switch draft.kind {
        case .custom(let name):
            switch PlaceNaming.saveCustom(name: name, visitID: id, radius: circle.radius, circle: circle, visits: &updated.visits, places: &updated.places) {
            case .saved: break
            case .duplicate: return "A place with this name already exists. Cancel and choose it from Assignment."
            case .invalid: return "Check the name, location and radius, then try again."
            }
        case .suggestion(let suggestion):
            guard PlaceSuggestions.confirm(suggestion, visitID: id, radius: circle.radius, circle: circle, visits: &updated.visits, places: &updated.places) else {
                return "This visit has changed. Cancel and check its assignment."
            }
        case .home: return nil
        }
        store.data = updated; store.persist()
        return store.persistenceError
    }
    func matchLabel(_ v: Visit) -> String {
        switch Matching.place(v, in: store.data.places) {
        case .miscellaneous: return "Miscellaneous"
        case .none: return "No saved place"
        case .ambiguous: return "Ambiguous · confirm below"
        case .assigned(let id): return store.data.places.first(where: { $0.id == id })?.name ?? "Unknown"
        }
    }
}
struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var editingPlace: SavedPlace?
    private var ready: Bool { store.data.enabled && store.authorization == .authorizedAlways && store.precise && store.persistenceError == nil }
    private var permission: String {
        switch store.authorization {
        case .authorizedAlways: return "Always"
        case .authorizedWhenInUse: return "While using the app"
        case .denied: return "Off in Settings"
        case .restricted: return "Restricted"
        default: return "Not requested"
        }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: ready ? "location.circle.fill" : "location.slash.circle.fill")
                            .font(.largeTitle).foregroundStyle(ready ? Color.teal : Color.secondary)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ready ? "Ready to capture" : store.data.enabled ? "Finish setting up" : "Capture is paused")
                                .font(.title3.weight(.bold))
                            Text(ready ? "Go about your day. New stops appear in Visits when your iPhone detects them." : "Allow Always and Precise Location to record your stops in the background.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 8)
                    Toggle("Location capture", isOn: Binding(get: { store.data.enabled }, set: { enabled in
                        if enabled { store.enable() } else { store.disable() }
                    })).tint(.teal)
                    if store.authorization != .authorizedAlways || !store.precise {
                        Button("Set up location access", systemImage: "location.fill", action: store.enable)
                        Link("Open iPhone Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                    DisclosureGroup("Location access") {
                        LabeledContent("Permission", value: permission)
                        LabeledContent("Accuracy", value: store.precise ? "Precise" : "Reduced")
                        Text("Reopen the app after force-quitting it. iOS can delay visit updates, so stops may appear after you leave.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let error = store.persistenceError {
                    Section("Storage needs attention") { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                }
                Section {
                    Toggle(isOn: $store.visitNotificationsEnabled) {
                        Label("Visits to name", systemImage: "bell.badge.fill").foregroundStyle(.primary)
                    }.tint(.teal)
                    LabeledContent("Permission", value: store.notificationStatus)
                    if store.notificationStatus == "Not requested" {
                        Button("Allow notifications") { store.prepareFirstLaunch() }
                    }
                    if store.notificationStatus == "Off in Settings" {
                        Link("Open notification settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                } header: { Text("Notifications") }
                  footer: { Text("A reminder for new stops that need a name. Returning to a saved place stays quiet.") }
                Section {
                    if HomePlace.current(in: store.data.places) == nil {
                        NavigationLink { HomeSetupView() } label: { Label("Set up Home", systemImage: "house.fill").foregroundStyle(Color.primary) }
                    }
                    ForEach(store.data.places) { place in
                        DisclosureGroup {
                            LabeledContent("Matching radius", value: "\(Int(place.radius)) m")
                            Slider(value: Binding(get: { store.data.places.first(where: { $0.id == place.id })?.radius ?? place.radius }, set: { value in
                                if let i = store.data.places.firstIndex(where: { $0.id == place.id }) { store.data.places[i].radius = value; store.persist() }
                            }), in: 25...1000, step: 25).accessibilityLabel("Matching radius for \(place.name)")
                            Button("Edit location", systemImage: "mappin.and.ellipse") { editingPlace = place }
                            NavigationLink { PlaceTagEditor(placeID: place.id) } label: {
                                LabeledContent("Tags", value: (place.tags ?? []).isEmpty ? "Add tags" : (place.tags ?? []).joined(separator: ", "))
                            }
                        } label: {
                            Label(place.name, systemImage: place.isHome == true ? "house.fill" : "mappin.circle.fill").foregroundStyle(.primary)
                        }
                    }
                    if store.data.places.isEmpty { Text("Name a stop in Visits to save your first place.").foregroundStyle(.secondary) }
                } header: { Text("Saved places") }
                Section {
                    DisclosureGroup("Advanced capture details") {
                        LabeledContent("Location status", value: store.geographyStatus)
                        LabeledContent("Location readings", value: "\(store.data.geographySamples?.count ?? 0)")
                        LabeledContent("Route points", value: "\(store.data.routeSamples?.count ?? 0)")
                        if let archived = store.data.supersededVisits, !archived.isEmpty {
                            LabeledContent("Archived duplicate visits", value: "\(archived.count)")
                        }
                        if let sample = store.data.geographySamples?.last {
                            Text("Last reading: \(sample.timestamp.formatted()) · ±\(Int(sample.accuracy)) m").font(.caption)
                        }
                        if let resolved = store.data.geographySamples?.last(where: { $0.geography != nil }) {
                            Text("Last resolved geography: \(resolved.geography!.cityKey) at \(resolved.timestamp.formatted())").font(.caption)
                        }
                        DisclosureGroup("How capture works") {
                            Text("Fresh readings establish a low-power monitored area, so city time can continue while stationary. Area exits and new readings update it. Time is estimated; delayed updates, restarts or unavailable monitoring can leave gaps. Routes use best accuracy while moving, then reduce sampling at stops. Low Power Mode increases the movement filter from 5 m to 10 m.").font(.caption).foregroundStyle(.secondary)
                        }
                        Button(store.resolving ? "Resolving…" : "Retry unknown geography") { Task { await store.resolveUnknown() } }.disabled(store.resolving)
                        DisclosureGroup("Capture log") {
                            ForEach(Array(store.data.diagnostics.reversed().enumerated()), id: \.offset) { _, text in Text(text).font(.caption) }
                        }
                    }
                    NavigationLink("Privacy policy") { PrivacyPolicyView() }
                    LabeledContent("Version", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                } header: { Text("About & support") }
                  footer: { Text("Your history stays on this iPhone. Apple receives coordinates for place searches and geography lookups.") }
            }.navigationTitle("Capture").tint(.teal)
                .sheet(item: $editingPlace) { place in SavedPlaceLocationEditor(placeID: place.id) }
        }
    }
}

struct PlaceTagEditor: View {
    @EnvironmentObject var store: Store
    let placeID: UUID
    @State private var draft = ""
    private var place: SavedPlace? { store.data.places.first { $0.id == placeID } }
    private func selected(_ tag: String) -> Bool {
        (place?.tags ?? []).contains { PlaceNaming.key($0) == PlaceNaming.key(tag) }
    }
    private func save(_ tags: [String]) {
        if PlaceTags.save(tags, placeID: placeID, places: &store.data.places) { store.persist() }
    }
    private func add() {
        guard !PlaceTags.cleaned([draft]).isEmpty else { return }
        save((place?.tags ?? []) + [draft])
        draft = ""
    }
    var body: some View {
        List {
            if let place {
                Section {
                    Text(place.name).font(.headline)
                    Text("Tags apply to every past and future visit assigned to this saved place.").font(.subheadline).foregroundStyle(.secondary)
                }
                Section("Add a tag") {
                    TextField("Tag name", text: $draft)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done).onSubmit(add)
                    Button("Add tag", action: add).disabled(PlaceTags.cleaned([draft]).isEmpty)
                }
                Section("Tags · tap to select or remove") {
                    let tags = PlaceTags.names(in: store.data.places)
                    if tags.isEmpty { Text("Add your first tag above.").foregroundStyle(.secondary) }
                    ForEach(tags, id: \.self) { tag in
                        Button {
                            if selected(tag) { save((place.tags ?? []).filter { PlaceNaming.key($0) != PlaceNaming.key(tag) }) }
                            else { save((place.tags ?? []) + [tag]) }
                        } label: {
                            HStack {
                                Text(tag).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: selected(tag) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected(tag) ? Color.teal : Color.secondary)
                            }.padding(.vertical, 4)
                        }
                        .accessibilityLabel(tag)
                        .accessibilityValue(selected(tag) ? "Selected" : "Not selected")
                    }
                }
            } else { Text("This saved place is no longer available.") }
        }
        .navigationTitle("Place tags")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TagBreakdownDetail: View {
    let tag: String
    let totals: Totals
    let places: [SavedPlace]
    private var contributors: [SavedPlace] {
        places.filter { place in
            (place.tags ?? []).contains { PlaceNaming.key($0) == PlaceNaming.key(tag) } && (totals.savedPlaceSeconds[place.id] ?? 0) > 0
        }.sorted { (totals.savedPlaceSeconds[$0.id] ?? 0) > (totals.savedPlaceSeconds[$1.id] ?? 0) }
    }
    var body: some View {
        List {
            Section {
                LabeledContent("Time", value: duration(totals.tags[tag] ?? 0))
                LabeledContent("Share of \(totals.includesTravel ? "accounted-for time" : "tracked time")", value: detailPercent(totals.tags[tag] ?? 0, total: totals.accounted))
            }
            Section("Contributing saved places") {
                ForEach(contributors) { place in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(place.name)
                        Text("\(duration(totals.savedPlaceSeconds[place.id] ?? 0)) · \(detailPercent(totals.savedPlaceSeconds[place.id] ?? 0, total: totals.tags[tag] ?? 0)) of this tag")
                            .font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 4)
                }
            }
        }
        .navigationTitle(tag)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HomeSetupView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var confirming: Visit?
    private var suggestion: Visit? { HomePlace.suggestion(visits: store.data.visits, places: store.data.places, now: Date()) }
    var body: some View {
        NavigationStack {
            List {
                if let candidate = suggestion {
                    Section("Suggested Home") {
                        Button { confirming = candidate } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Label(candidate.geography?.city ?? "Repeated overnight stop", systemImage: "house")
                                Text("Repeated overnight stays across at least three nights. Confirm if this is Home.").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Choose a visit at Home") {
                    if store.data.visits.isEmpty {
                        Text("Home is ready to set. Once a visit is recorded there, choose it here or select Home in its assignment.").foregroundStyle(.secondary)
                    }
                    ForEach(store.data.visits.sorted { ($0.arrival ?? .distantPast) > ($1.arrival ?? .distantPast) }) { visit in
                        Button { confirming = visit } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                if case .assigned(let id) = Matching.place(visit, in: store.data.places), let place = store.data.places.first(where: { $0.id == id }) {
                                    Text(place.name).font(.headline)
                                } else { Text(visit.geography?.city ?? "Unnamed stop").font(.headline) }
                                Text(visit.arrival?.formatted(date: .abbreviated, time: .shortened) ?? "Arrival not reported").font(.caption).foregroundStyle(.secondary)
                            }
                        }.foregroundStyle(.primary)
                    }
                }
            }.navigationTitle("Set Home").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .sheet(isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } })) {
                    if let visit = confirming {
                        let assigned = store.data.places.first { Matching.place(visit, in: store.data.places) == .assigned($0.id) }
                        PlaceLocationEditor(name: "Home", circle: assigned.map(PlaceCircle.init) ?? PlaceCircle(latitude: visit.latitude, longitude: visit.longitude, radius: max(150, min(1000, visit.accuracy * 2))),
                            detectedVisit: visit, isHome: true, saveTitle: "Set Home") { circle in
                            guard store.assignHome(visitID: visit.id, circle: circle) else { return store.persistenceError ?? "This visit is no longer available." }
                            return nil
                        }
                    }
                }
        }.tint(.teal)
    }
}

private struct NewPlaceDraft: Identifiable {
    enum Kind { case custom(String), suggestion(PlaceSuggestion), home }
    let id = UUID()
    let kind: Kind
    let name: String
    let circle: PlaceCircle
    var isHome: Bool {
        if case .home = kind { return true }
        return PlaceNaming.key(name) == "home"
    }
}

/// Edits a real saved record, never a copy or a visit's raw coordinate.
private struct SavedPlaceLocationEditor: View {
    @EnvironmentObject var store: Store
    let placeID: UUID
    var detectedVisit: Visit? = nil
    var body: some View {
        if let place = store.data.places.first(where: { $0.id == placeID }) {
            PlaceLocationEditor(name: place.name, circle: PlaceCircle(place), detectedVisit: detectedVisit,
                isHome: place.isHome == true, saveTitle: "Save") { circle in
                var updated = store.data
                guard PlaceNaming.saveCircle(circle, placeID: placeID, visits: &updated.visits, places: &updated.places) else {
                    return "This saved place is no longer available."
                }
                store.data = updated; store.persist()
                return store.persistenceError
            }
        } else { ContentUnavailableView("Place unavailable", systemImage: "mappin.slash") }
    }
}

private struct PlaceLocationEditor: View {
    @Environment(\.dismiss) private var dismiss
    let name: String
    let detectedVisit: Visit?
    let isHome: Bool
    let saveTitle: String
    let onSave: (PlaceCircle) -> String?
    private let original: PlaceCircle
    @State private var circle: PlaceCircle
    @State private var resetLocation = UUID()
    @State private var error: String?
    init(name: String, circle: PlaceCircle, detectedVisit: Visit? = nil, isHome: Bool = false,
         saveTitle: String, onSave: @escaping (PlaceCircle) -> String?) {
        self.name = name; self.original = circle; self.detectedVisit = detectedVisit
        self.isHome = isHome; self.saveTitle = saveTitle; self.onSave = onSave
        _circle = State(initialValue: circle)
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text("Touch and hold the pin, then drag it to position \(name).")
                    .font(.subheadline).multilineTextAlignment(.center).padding()
                PlacePinMap(circle: $circle, name: name, isHome: isHome,
                    detectedVisit: detectedVisit, resetLocation: resetLocation)
                    .accessibilityLabel("Place location map for \(name)")
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label(name, systemImage: isHome ? "house.fill" : "mappin").font(.headline).foregroundStyle(.teal)
                        Spacer()
                        Button("Reset location") {
                            circle.latitude = original.latitude; circle.longitude = original.longitude
                            resetLocation = UUID()
                        }.font(.subheadline).frame(minHeight: 44)
                    }
                    HStack {
                        Text("Matching radius").font(.subheadline)
                        Spacer()
                        Text("\(Int(circle.radius)) m").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    Slider(value: $circle.radius, in: 25...1000, step: 25).accessibilityLabel("Matching radius")
                }.padding()
            }.navigationTitle("Position place").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(saveTitle) {
                            if let message = onSave(circle) { error = message }
                            else { dismiss() }
                        }.disabled(!circle.isValid)
                    }
                }
                .alert("Couldn’t save place", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("OK", role: .cancel) { error = nil }
                } message: { Text(error ?? "") }
        }.tint(.teal)
    }
}

/// Camera gestures never edit the saved location; only dropping this pin does.
private struct PlacePinMap: UIViewRepresentable {
    @Binding var circle: PlaceCircle
    let name: String
    let isHome: Bool
    let detectedVisit: Visit?
    let resetLocation: UUID

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat)
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        let coordinator = context.coordinator
        coordinator.pin.title = name
        coordinator.pin.coordinate = .init(latitude: circle.latitude, longitude: circle.longitude)
        map.addAnnotation(coordinator.pin)
        if let visit = detectedVisit {
            coordinator.detected.title = "Detected visit"
            coordinator.detected.coordinate = .init(latitude: visit.latitude, longitude: visit.longitude)
        }
        coordinator.resetLocation = resetLocation
        coordinator.recenter(map)
        coordinator.refreshCircle(map)
        return map
    }
    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard !coordinator.dragging else { return }
        let coordinate = CLLocationCoordinate2D(latitude: circle.latitude, longitude: circle.longitude)
        if coordinator.pin.coordinate.latitude != coordinate.latitude || coordinator.pin.coordinate.longitude != coordinate.longitude {
            coordinator.pin.coordinate = coordinate
        }
        coordinator.refreshCircle(map)
        if coordinator.resetLocation != resetLocation {
            coordinator.resetLocation = resetLocation
            coordinator.recenter(map)
        }
    }
    static func dismantleUIView(_ map: MKMapView, coordinator: Coordinator) { map.delegate = nil }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: PlacePinMap
        let pin = MKPointAnnotation()
        let detected = MKPointAnnotation()
        var overlay: MKCircle?
        var dragging = false
        var resetLocation: UUID?
        init(_ parent: PlacePinMap) { self.parent = parent }
        func recenter(_ map: MKMapView) {
            map.setRegion(MKCoordinateRegion(center: pin.coordinate,
                latitudinalMeters: max(500, parent.circle.radius * 4),
                longitudinalMeters: max(500, parent.circle.radius * 4)), animated: false)
        }
        func refreshCircle(_ map: MKMapView) {
            let circle = parent.circle
            if overlay?.coordinate.latitude != circle.latitude || overlay?.coordinate.longitude != circle.longitude || overlay?.radius != circle.radius {
                if let overlay { map.removeOverlay(overlay) }
                let updated = MKCircle(center: .init(latitude: circle.latitude, longitude: circle.longitude), radius: circle.radius)
                overlay = updated
                map.addOverlay(updated)
            }
            let shouldShow = parent.detectedVisit.map { Matching.distance($0.latitude, $0.longitude, circle.latitude, circle.longitude) > 15 } ?? false
            let showing = map.annotations.contains { $0 === detected }
            if shouldShow && !showing { map.addAnnotation(detected) }
            if !shouldShow && showing { map.removeAnnotation(detected) }
        }
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation === pin {
                let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
                view.markerTintColor = .systemTeal
                view.glyphImage = UIImage(systemName: parent.isHome ? "house.fill" : "mappin")
                view.isDraggable = true
                view.titleVisibility = .visible
                view.displayPriority = .required
                view.accessibilityLabel = "\(parent.name) location pin"
                view.accessibilityHint = "Touch and hold, then drag to move this place."
                return view
            }
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            let configuration = UIImage.SymbolConfiguration(pointSize: 12, weight: .bold)
            view.image = UIImage(systemName: "circle.inset.filled", withConfiguration: configuration)?.withTintColor(.systemBlue, renderingMode: .alwaysOriginal)
            view.accessibilityLabel = "Detected visit"
            return view
        }
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let circle = overlay as? MKCircle else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKCircleRenderer(circle: circle)
            renderer.fillColor = UIColor.systemTeal.withAlphaComponent(0.18)
            renderer.strokeColor = .systemTeal
            renderer.lineWidth = 2
            return renderer
        }
        func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView,
                     didChange newState: MKAnnotationView.DragState, fromOldState oldState: MKAnnotationView.DragState) {
            guard view.annotation === pin else { return }
            switch newState {
            case .starting:
                dragging = true
                UISelectionFeedbackGenerator().selectionChanged()
            case .ending:
                dragging = false
                var updated = parent.circle
                updated.latitude = pin.coordinate.latitude
                updated.longitude = pin.coordinate.longitude
                parent.circle = updated
                refreshCircle(mapView)
                view.setDragState(.none, animated: true)
            case .canceling:
                dragging = false
                pin.coordinate = .init(latitude: parent.circle.latitude, longitude: parent.circle.longitude)
                view.setDragState(.none, animated: true)
            default: break
            }
        }
    }
}
