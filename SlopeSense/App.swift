import SwiftUI

@main struct SlopeSenseApp: App {
  private let store: UserDefaults = {
    #if targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("-isolatedUITest") {
        let suite = "SlopeSense.UITests"
        let testStore = UserDefaults(suiteName: suite)!
        testStore.removePersistentDomain(forName: suite)
        return testStore
      }
    #endif
    return .standard
  }()
  var body: some Scene {
    WindowGroup { Dashboard().defaultAppStorage(store).preferredColorScheme(.dark) }
  }
}
let blue = Color(red: 0.38, green: 0.7, blue: 1)
let muted = Color(red: 0.77, green: 0.79, blue: 0.85)

enum Panel: String, Identifiable {
  case favourites = "Favourites"
  case log = "Log a day"
  case weather = "Conditions"
  var id: String { rawValue }
}
struct Dashboard: View {
  @AppStorage("demo") var preview = false
  @AppStorage("selected") var selected = 0
  @AppStorage("favourites") var favourites = 15
  @AppStorage("journal") var journal = Data()
  @AppStorage("cache") var cache = Data()
  @State var reports = [Int: Report]()
  @StateObject private var session = CameraSession()
  @StateObject private var recorder = Recorder()
  @State var tab = ProcessInfo.processInfo.arguments.contains("-openSlopes") ? 1 : 0
  @State var panel: Panel?
  @State var loading = false
  @State var failed = Set<Int>()
  @Environment(\.scenePhase) var phase
  @Environment(\.accessibilityReduceMotion) var reduced
  var demo: Bool { preview || ProcessInfo.processInfo.arguments.contains("-designPreview") }
  var entries: [Day] { (try? JSONDecoder().decode([Day].self, from: journal)) ?? [] }
  var season: [Day] {
    (entries + recorder.history.map(\.day)).filter { Day.season($0.date) == Day.season(Date()) }
  }
  var mountain: Resort { Resort.all[selected] }
  var others: [Int] { Resort.all.indices.filter { $0 != selected && favourites & (1 << $0) != 0 } }
  func weather(_ i: Int) -> Report? { demo ? Report.samples[i] : reports[i] }
  func refresh() async {
    guard !loading else { return }
    loading = true
    defer { loading = false }
    await withTaskGroup(of: (Int, Report?).self) { group in
      for i in Resort.all.indices {
        group.addTask {
          do {
            let (data, _) = try await URLSession.shared.data(
              for: URLRequest(url: Resort.all[i].url, timeoutInterval: 15))
            return (i, try Report.parse(data))
          } catch { return (i, nil) }
        }
      }
      for await (i, result) in group {
        if let result {
          reports[i] = result
          failed.remove(i)
        } else if !Task.isCancelled {
          failed.insert(i)
        }
      }
    }
    if let data = try? JSONEncoder().encode(reports) { cache = data }
  }
  var body: some View {
    ZStack {
      mountainBackground.ignoresSafeArea()
      MountainPager(tab: $tab, home: home, slopes: slopes, profile: profile)
    }.environmentObject(session).foregroundStyle(.white).tint(blue)
      .alert(
        "Ride tracking",
        isPresented: Binding(
          get: { recorder.problem != nil },
          set: { if !$0 { recorder.problem = nil } })
      ) {
        Button("OK") { recorder.problem = nil }
        Button("Settings") {
          UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
        }
      } message: {
        Text(recorder.problem ?? "")
      }
      .sheet(item: $panel) { p in
        NavigationStack {
          switch p {
          case .log:
            DayEditor(resort: selected) { day in
              journal =
                (try? JSONEncoder().encode(([day] + entries).sorted { $0.date > $1.date }))
                ?? journal
              panel = nil
            }
          case .favourites:
            List(Resort.all.indices, id: \.self) { i in
              Button {
                favourites ^= 1 << i
              } label: {
                HStack {
                  Text(Resort.all[i].name)
                  Spacer()
                  Image(systemName: favourites & (1 << i) > 0 ? "star.fill" : "star")
                }
              }
            }.mountainList().navigationTitle(p.rawValue).toolbar { Button("Done") { panel = nil } }
          case .weather:
            details.mountainList().navigationTitle(p.rawValue).toolbar {
              Button("Done") { panel = nil }
            }
          }
        }.presentationDetents([.medium, .large])
      }
      .task {
        reports = (try? JSONDecoder().decode([Int: Report].self, from: cache)) ?? [:]
        await refresh()
      }.onChange(of: phase) { state in
        if state == .active { Task { await refresh() } } else { recorder.checkpoint() }
      }
  }
  var home: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Menu {
            Picker("Resort", selection: $selected) {
              ForEach(Resort.all.indices, id: \.self) { i in Text(Resort.all[i].name).tag(i) }
            }
          } label: {
            HStack(spacing: 7) {
              Text(Resort.all[selected].name).font(.title2.bold())
              Image(systemName: "chevron.down").font(.subheadline.bold()).foregroundStyle(muted)
            }.frame(minHeight: 44)
          }
          Spacer()
          if demo {
            HStack(spacing: 6) {
              Circle().fill(.mint).frame(width: 7, height: 7)
              Text("Open").font(.subheadline).foregroundStyle(muted)
            }
          } else {
            Link("Report ↗", destination: mountain.feeds.report).font(.subheadline)
          }
        }.lineLimit(1).minimumScaleFactor(0.72)
        Button {
          panel = .weather
        } label: {
          forecast
        }.buttonStyle(.plain).padding(.top, 5)
        if !demo && !failed.isEmpty {
          Button("Offline or incomplete data · Retry") { Task { await refresh() } }.font(.caption)
            .padding(.top, 5)
        }
        CameraView(
          resort: mountain, demo: demo, active: tab == 0 && phase == .active && panel == nil
        ).id(mountain.feeds.key).padding(.horizontal, -4)
          .padding(.top, 17)
        HStack {
          Text("Favourites").font(.title2.bold())
          Spacer()
          Button {
            panel = .favourites
          } label: {
            Image(systemName: "plus").font(.headline).frame(width: 30, height: 30).alpineGlass()
              .frame(
                width: 44, height: 44)
          }.padding(.trailing, -7).accessibilityLabel("Edit favourites")
        }.padding(.top, 7)
        HStack {
          Text("Resort")
          Spacer()
          Text("Now")
          Text("24h snow").frame(width: 80, alignment: .trailing)
        }.font(.caption).foregroundStyle(muted).padding(.bottom, 4)
        ForEach(others, id: \.self) { i in
          let r = weather(i)
          Button {
            selected = i
          } label: {
            HStack(spacing: 4) {
              Text(Resort.all[i].name).font(.callout).lineLimit(1).minimumScaleFactor(0.7)
              Spacer(minLength: 0)
              Image(systemName: r?.condition.1 ?? "minus").foregroundStyle(
                r?.condition.1 == "snowflake" ? blue : .white)
              Text(r.map { "\($0.temp)°" } ?? "–").frame(width: 55, alignment: .trailing)
              HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(r.map { "\(Int($0.snow.rounded()))" } ?? "–")
                Text("cm").font(.subheadline).foregroundStyle(muted)
              }.frame(width: 80, alignment: .trailing)
            }.font(.headline).frame(minHeight: 34).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityIdentifier("resort-\(i)")
          if i != others.last { Divider() }
        }
        if others.isEmpty {
          Button("Add favourite resorts") { panel = .favourites }.padding(.vertical)
        }
        Button {
          withAnimation(reduced ? nil : MountainMotion.snap) { tab = 1 }
        } label: {
          HStack {
            Text("This season").font(.title2.bold())
            Image(systemName: "chevron.right").foregroundStyle(muted)
          }.frame(minHeight: 44)
        }.padding(.top, 6)
        stats
        if !demo {
          Link(
            "Weather estimates by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!
          ).font(.caption2).foregroundStyle(muted).padding(.top, 5)
        }
      }.frame(maxWidth: 540).padding(.horizontal, 18).padding(.bottom, 16).frame(
        maxWidth: .infinity)
    }.refreshable { await refresh() }.id(selected)
  }
  var forecast: some View {
    let r = weather(selected)
    let amounts = r?.days ?? Array(repeating: 0, count: 7)
    return HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 4) {
        Image(systemName: demo ? "cloud" : r?.condition.1 ?? "cloud").font(.title)
        Text(r?.condition.0 ?? (loading ? "Updating" : "No data")).font(.subheadline)
          .foregroundStyle(muted)
        Text(r.map { "\($0.temp)°" } ?? "–°").font(.system(size: 39, weight: .semibold))
      }.frame(width: 108, alignment: .leading)
      VStack(spacing: 5) {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
          Text("7-day snowfall").font(.subheadline).foregroundStyle(muted)
          Spacer(minLength: 1)
          Text(r == nil ? "–" : "\(Int(amounts.reduce(0,+).rounded()))").font(.title2.bold())
          Text("cm").font(.callout).foregroundStyle(muted)
        }
        HStack(alignment: .bottom, spacing: 5) {
          ForEach(0..<7, id: \.self) { i in
            VStack(spacing: 3) {
              RoundedRectangle(cornerRadius: 5).fill(
                i == 6 ? blue : Color(red: 0.3, green: 0.4, blue: 0.54)
              ).frame(maxWidth: 22).frame(
                height: max(2, 52 * amounts[i] / max(1, amounts.max() ?? 1)))
              Text(r?.labels[i] ?? "–").font(.caption).foregroundStyle(i == 6 ? blue : muted)
            }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
              .accessibilityValue("\(amounts[i],specifier:"%.1f") centimetres")
          }
        }.frame(height: 70, alignment: .bottom)
      }.frame(maxWidth: .infinity).layoutPriority(1)
    }.lineLimit(1).minimumScaleFactor(0.65).contentShape(Rectangle())
  }
  var stats: some View {
    HStack {
      metric(
        demo
          ? 12
          : Set(
            season.map { day in
              var calendar = Calendar(identifier: .gregorian)
              calendar.timeZone = TimeZone(identifier: "America/Vancouver")!
              return calendar.startOfDay(for: day.date)
            }
          ).count, "Days")
      Spacer()
      metric(demo ? 86 : season.reduce(0) { $0 + $1.runs }, "Runs")
      Spacer()
      metric(demo ? 24810 : season.reduce(0) { $0 + $1.vertical }, "Vertical")
    }.padding(.trailing, 11)
  }
  func metric(_ n: Int, _ title: String) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      HStack(alignment: .firstTextBaseline, spacing: 3) {
        Text(n, format: .number).font(.title.bold())
        if title == "Vertical" { Text("m").font(.title3).foregroundStyle(muted) }
      }
      Text(title).font(.subheadline).foregroundStyle(muted)
    }.lineLimit(1).minimumScaleFactor(0.6)
  }
  var details: some View {
    List {
      Text(Resort.all[selected].name).font(.headline)
      if let r = weather(selected) {
        Text(demo ? "Sample data" : "Updated \(r.date.formatted())")
        ForEach(0..<7, id: \.self) { i in
          LabeledContent(r.labels[i], value: String(format: "%.1f cm", r.days[i]))
        }
      }
      Text(
        "Estimated snowfall in 24-hour periods ending at the latest whole hour, Pacific time. Resort measurements may differ."
      )
      Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
      Button("Refresh") { Task { await refresh() } }
    }
  }
  var slopes: some View {
    NavigationStack {
      List {
        Section {
          VStack(spacing: 12) {
            if let meter = recorder.meter {
              Text(Resort.all[meter.ride.resort].name).font(.headline)
            } else {
              Picker("Mountain", selection: $selected) {
                ForEach(Resort.all.indices, id: \.self) { i in Text(Resort.all[i].name).tag(i) }
              }.pickerStyle(.menu).labelsHidden().font(.headline)
            }
            Group {
              if tab == 1 {
                MountainMap(
                  resort: recorder.meter?.ride.resort ?? selected, points: recorder.points,
                  live: recorder.meter != nil
                )
              } else {
                Color.clear
              }
            }.frame(height: recorder.meter == nil ? 448 : 330)
            if !demo || recorder.meter != nil {
              RecordingControls(recorder: recorder, resort: selected)
            }
          }.buttonStyle(.borderless)
        }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        if !demo && !recorder.history.isEmpty {
          Section("Recorded rides") {
            ForEach(recorder.history) { ride in
              NavigationLink {
                RideReview(ride: ride, files: recorder.files)
              } label: {
                VStack(alignment: .leading, spacing: 5) {
                  Text(Resort.all[ride.resort].name).font(.headline)
                  Text(ride.date.formatted()).font(.subheadline).foregroundStyle(muted)
                  Text(
                    String(
                      format: "%.2f km · %d m vertical · %.1f km/h top",
                      ride.distance / 1000, Int(ride.vertical), ride.peak)
                  ).font(.footnote)
                }
              }
            }.onDelete { indices in
              indices.map { recorder.history[$0] }.forEach(recorder.delete)
            }
          }.listRowBackground(mountainRow)
        }
        Section("This season") {
          stats.padding(.vertical, 6)
          Button("Log a day") { panel = .log }.disabled(demo)
        }.listRowBackground(mountainRow)
        if demo {
          Text("Turn off Design preview in Profile to log your own days.").listRowBackground(
            mountainRow)
        } else {
          Section("Ski days") {
            if entries.isEmpty {
              Text("Add a ski day to start your season totals.").foregroundStyle(muted)
            }
            ForEach(entries) { day in
              VStack(alignment: .leading) {
                Text(Resort.all[day.resort].name).font(.headline)
                Text(day.date, style: .date)
                Text("\(day.runs) runs · \(day.vertical) m vertical").foregroundStyle(muted)
              }
            }.onDelete { indices in
              var items = entries
              items.remove(atOffsets: indices)
              journal = (try? JSONEncoder().encode(items)) ?? journal
            }
          }.listRowBackground(mountainRow)
        }
        Section(mountain.name) {
          Link("Mountain report", destination: mountain.feeds.report)
          Button("View cameras") {
            withAnimation(reduced ? nil : MountainMotion.snap) { tab = 0 }
          }
        }.listRowBackground(mountainRow)
      }.mountainList().navigationTitle("Slopes").navigationBarTitleDisplayMode(.inline)
    }
  }
  var profile: some View {
    NavigationStack {
      Form {
        Section("Dashboard") {
          Picker("Mountain", selection: $selected) {
            ForEach(Resort.all.indices, id: \.self) { i in Text(Resort.all[i].name).tag(i) }
          }
          Button("Edit favourites") { panel = .favourites }
          Toggle("Design preview", isOn: $preview).onChange(of: preview) { on in
            if on {
              selected = 0
              UserDefaults.standard.set(0, forKey: "camera")
            }
          }
          Text(
            "Preview uses sample conditions, camera artwork and season totals. Expand the camera to open the real feed."
          ).font(.footnote).foregroundStyle(muted)
        }.listRowBackground(mountainRow)
        Section("SlopeSense") {
          Text(
            "Ride routes stay on this iPhone. GPS estimates include lifts and traverses. Other trails include unrated and freeride terrain. Check posted signs and resort reports for closures."
          )
          Text(
            "Terrain via Mapzen and Natural Resources Canada. Contains information licensed under the Open Government Licence – Canada. Distances and elevation profiles are estimates for mapped segments."
          )
          Link("Trail data · OpenSkiMap", destination: URL(string: "https://openskimap.org/")!)
          Text("Ski days are stored on this iPhone. The season starts July 1.")
          Link("Weather data by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
          Link(
            "\(mountain.name) webcams", destination: mountain.feeds.page)
        }.listRowBackground(mountainRow)
      }.mountainList().navigationTitle("Profile")
    }
  }
}
struct DayEditor: View {
  @State var resort: Int
  var save: (Day) -> Void
  @State var date = Date()
  @State var runs = ""
  @State var vertical = ""
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Picker("Resort", selection: $resort) {
        ForEach(Resort.all.indices, id: \.self) { i in Text(Resort.all[i].name).tag(i) }
      }
      DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
      TextField("Runs", text: $runs).keyboardType(.numberPad)
      TextField("Vertical metres", text: $vertical).keyboardType(.numberPad)
    }.mountainList().navigationTitle("Log a day").navigationBarTitleDisplayMode(.inline).toolbar {
      ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
      ToolbarItem(placement: .confirmationAction) {
        Button("Save") {
          save(Day(date: date, resort: resort, runs: Int(runs) ?? 0, vertical: Int(vertical) ?? 0))
        }.disabled(
          !(1...999).contains(Int(runs) ?? 0) || !(0...999999).contains(Int(vertical) ?? -1))
      }
    }
  }
}
