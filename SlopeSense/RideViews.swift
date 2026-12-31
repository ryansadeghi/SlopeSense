import SwiftUI
import simd

// List rows can swallow preference keys. Read the actual visible map bounds
// when a drag starts, including after scrolling or pushing a ride detail.
@MainActor final class MapTouches: ObservableObject {
  let views = NSHashTable<UIView>.weakObjects()
  func contains(_ point: CGPoint) -> Bool {
    views.allObjects.contains { view in
      guard let window = view.window else { return false }
      return view.bounds.contains(view.convert(point, from: window))
    }
  }
}

struct MountainMap: View {
  let resort: Int
  var points: [TrackPoint] = []
  var live = false
  var paused = false
  var expanded = false
  var dashboard = false
  var mountain: Binding<Int>?
  var bottomInset: CGFloat = 0
  var panelOpen = false
  @State private var legend = false
  var initialSelection: Int?
  var initialStandard = false
  @State private var full = false
  @State private var reset = 0
  @State private var follow = true

  @State private var relief: Relief?
  @State private var selected: Int?
  @State private var standard = false
  @State private var unavailable = false
  @State private var searching = false
  @State private var query = ""
  @State private var grade: String?
  private var following: Bool { live && follow && !points.isEmpty }
  private var outsideTerrain: Bool {
    guard live, let fix = points.last, let relief else { return false }
    let p = relief.point(fix)
    return max(abs(p.x), abs(p.y)) > Float(relief.area.width) * 0.39
  }
  var terrain: Bool { !standard && !unavailable && !(following && outsideTerrain) }
  private func explore() {
    guard live else { return }
    if outsideTerrain && following { standard = true }
    follow = false
  }
  var body: some View {
    VStack(spacing: 8) {
      ZStack {
        if !terrain {
          TrailMap(
            resort: resort, points: points, live: live, recenter: reset, follow: following,
            onPan: explore)
        } else if let relief {
          TerrainView(
            relief: relief, resort: resort, points: points, reset: reset, locate: following,
            onPan: explore,
            selection: $selected, unavailable: $unavailable
          ).id(resort)
        } else {
          mountainRow.overlay { ProgressView() }
        }
      }
      .padding(.top, dashboard ? -72 : 0)
      .overlay(alignment: .top) {
        if dashboard {
          LinearGradient(
            colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom
          )
          .frame(height: 90).offset(y: -72).allowsHitTesting(false)
        }
      }
      .padding(.bottom, dashboard && !terrain ? bottomInset : 0)
      .overlay(alignment: .topLeading) {
        if dashboard, let mountain {
          Menu {
            Picker("Mountain", selection: mountain) {
              ForEach(Resort.all.indices, id: \.self) { i in Text(Resort.all[i].name).tag(i) }
            }
          } label: {
            HStack(spacing: 8) {
              Text(Resort.all[resort].name).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
              if !live { Image(systemName: "chevron.down").font(.caption.bold()) }
            }.padding(.horizontal, 16).frame(height: 44)
              .background(mountainRow.opacity(0.94), in: Capsule())
          }.disabled(live).padding(.leading, 14).padding(.top, 8).padding(.trailing, 72)
        }
      }
      .overlay(alignment: .topLeading) {
        if !unavailable && !panelOpen {
          HStack(spacing: 6) {
            Button {
              selected = nil
              let wasTerrain = terrain
              if outsideTerrain && !wasTerrain { explore() }
              standard = wasTerrain
            } label: {
              Label(terrain ? "3D" : "Map", systemImage: terrain ? "mountain.2.fill" : "map.fill")
                .font(.subheadline.bold()).padding(.horizontal, 15).frame(height: 44)
                .background(mountainRow.opacity(0.91), in: Capsule())
            }.buttonStyle(.plain).accessibilityLabel(
              terrain ? "Switch to Apple Maps" : "Show 3D terrain")
            if terrain && relief != nil {
              action("Find trails and lifts", "magnifyingglass") { searching = true }
            }
          }.padding(10).padding(.top, dashboard ? 50 : 0)
        }
      }
      .overlay(alignment: .topTrailing) {
        VStack(spacing: 6) {
          if !expanded {
            action("Expand trail map", "arrow.up.left.and.arrow.down.right") { full = true }
          }
          action("Fit map", "scope") {
            selected = nil
            explore()
            reset += 1
          }
          if dashboard && !panelOpen {
            action("Map legend", "info.circle") { legend = true }
          }
          if live && !points.isEmpty && !panelOpen {
            action("Show my position", following ? "location.fill" : "location") {
              selected = nil
              follow = true
              reset += 1
            }
            .foregroundStyle(following ? blue : Color.white)
            .accessibilityValue(following ? "Following" : "Explore")
            .accessibilityHint("Zoom to your location and follow the ride")
          }
        }.padding(10)
      }
      .overlay(alignment: .bottom) {
        if let relief, let selected, relief.features.indices.contains(selected) {
          let item = relief.features[selected]
          HStack {
            VStack(alignment: .leading, spacing: 4) {
              Text(item.name).font(.headline).lineLimit(2)
              Text("\(item.level)  ·  \(Int(item.length)) m  ·  \(Int(item.vertical)) m vertical")
                .font(.caption.weight(.medium)).foregroundStyle(muted)
              if expanded {
                ElevationChart(feature: item).frame(height: 56).padding(.vertical, 6)
              }
            }
            Spacer()
            Button {
              self.selected = nil
            } label: {
              Image(systemName: "xmark.circle.fill").font(.title2).frame(width: 44, height: 44)
            }.buttonStyle(.plain).accessibilityLabel("Close details")
          }.padding(.leading, 14).padding(.vertical, 9)
            .background(mountainBackground.opacity(0.94), in: RoundedRectangle(cornerRadius: 16))
            .padding(10).padding(.bottom, bottomInset)
        } else if terrain && !dashboard {
          Text("Tap a trail  ·  Two fingers to tilt or rotate")
            .font(.caption.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 7)
            .background(mountainRow.opacity(0.88), in: Capsule()).padding(.bottom, 10)
            .allowsHitTesting(false)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: dashboard ? 0 : 22).inset(by: dashboard ? -80 : 0))
      if !dashboard { mapKey }
    }
    .onChange(of: live) { active in
      follow = true
      selected = nil
      if !active { reset += 1 }
    }
    .onChange(of: paused) { stopped in
      if !stopped && live {
        selected = nil
        follow = true
        reset += 1
      }
    }
    .onChange(of: selected) { item in
      if live && item != nil { explore() }
    }
    .sheet(isPresented: $legend) {
      VStack(spacing: 20) {
        Text("Trail difficulty").font(.headline)
        mapKey
        Text(
          "Your route is orange. Pan to explore and tap the arrow to follow again. Tap a trail or lift for its profile. Pinch to zoom, twist to rotate, or drag with two fingers to tilt."
        ).font(.subheadline).foregroundStyle(muted)
      }.padding().presentationDetents([.height(285), .large]).presentationDragIndicator(.visible)
    }
    .task(id: resort) {
      relief = nil
      selected = initialSelection
      standard = expanded ? initialStandard : !live && !points.isEmpty
      do {
        let data = try await ReliefCache.shared.load(Resort.all[resort].name)
        try Task.checkCancellation()
        relief = data
      } catch { if !Task.isCancelled { unavailable = true } }
    }
    .sheet(isPresented: $searching) {
      NavigationStack {
        List {
          Picker("Difficulty", selection: $grade) {
            Text("All trails and lifts").tag(nil as String?)
            ForEach(Grade.allCases, id: \.self) { g in Text(g.rawValue).tag(Optional(g.rawValue)) }
            Text("Lift").tag(Optional("Lift"))
          }
          if let relief {
            ForEach(
              relief.features.filter { item in
                (grade == nil || grade == item.level)
                  && (query.isEmpty || item.name.localizedCaseInsensitiveContains(query))
              }.sorted { $0.name < $1.name }
            ) { item in
              Button {
                selected = item.id
                searching = false
              } label: {
                VStack(alignment: .leading) {
                  Text(item.name).font(.headline)
                  Text("\(item.level) · \(Int(item.length)) m · \(Int(item.vertical)) m vertical")
                    .font(.caption).foregroundStyle(muted)
                }
              }
            }
          }
        }.mountainList().navigationTitle("Trails & lifts")
          .searchable(text: $query, prompt: "Search this mountain")
          .toolbar { Button("Done") { searching = false } }
      }
    }
    .fullScreenCover(isPresented: $full) {
      NavigationStack {
        MountainMap(
          resort: resort, points: points, live: live, expanded: true, initialSelection: selected,
          initialStandard: standard
        )
        .padding(.horizontal, 8).background(mountainBackground)
        .navigationTitle(Resort.all[resort].name).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Done") { full = false } }
      }
    }
  }
  private var mapKey: some View {
    VStack(spacing: 10) {
      HStack(spacing: 5) {
        ForEach(Grade.allCases, id: \.self) { grade in
          HStack(spacing: 2) {
            Text(grade.symbol).foregroundColor(Color(grade.color))
              .background(grade == .black ? Color.white.clipShape(Circle()) : nil)
            Text(grade.rawValue)
          }
        }
        if terrain { Text("↟ Lift").foregroundStyle(.orange) }
      }.font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.6)
      HStack(spacing: 5) {
        Link(
          "© OpenStreetMap contributors · OpenSkiMap",
          destination: URL(string: "https://www.openstreetmap.org/copyright")!)
        if terrain {
          Link(
            "Terrain © NRCan",
            destination: URL(
              string: "https://github.com/tilezen/joerd/blob/master/docs/attribution.md")!)
        }
      }.font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
    }
  }
  func action(_ title: String, _ icon: String, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
      Image(systemName: icon).font(.headline).frame(width: 44, height: 44).alpineGlass().background(
        mountainRow.opacity(0.85), in: Circle())
    }.buttonStyle(.plain).accessibilityLabel(title)
  }
}

private struct ElevationChart: View {
  let feature: Feature
  var body: some View {
    Canvas { context, size in
      let points = feature.path
      guard let first = points.first, feature.length > 0 else { return }
      let bottom = points.map(\.z).min() ?? first.z
      var distance: Float = 0
      var previous = first
      var path = Path()
      for (index, p) in points.enumerated() {
        distance += simd_distance(previous, p)
        let x = size.width * CGFloat(distance / feature.length)
        let y = size.height * (1 - CGFloat((p.z - bottom) / max(1, feature.vertical)))
        if index == 0 {
          path.move(to: CGPoint(x: x, y: y))
        } else {
          path.addLine(to: CGPoint(x: x, y: y))
        }
        previous = p
      }
      context.stroke(path, with: .color(blue), lineWidth: 2)
      path.addLine(to: CGPoint(x: size.width, y: size.height))
      path.addLine(to: CGPoint(x: 0, y: size.height))
      path.closeSubpath()
      context.fill(
        path,
        with: .linearGradient(
          Gradient(colors: [blue.opacity(0.55), blue.opacity(0.04)]),
          startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }.accessibilityLabel("Estimated elevation profile")
  }
}

struct RideNumbers: View {
  let ride: Ride
  var current: Double?
  var seconds: Double
  var compact = false
  var body: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
      metric(
        current == nil ? "Avg km/h" : "Live km/h",
        String(format: "%.1f", current ?? ride.distance * 3.6 / max(1, seconds)))
      metric("Top km/h", String(format: "%.1f", ride.peak))
      metric("Vertical", "\(Int(ride.vertical)) m")
      if !compact {
        metric("Distance", String(format: "%.2f km", ride.distance / 1000))
        metric("Time", Duration.seconds(Int(seconds)).formatted(.time(pattern: .hourMinuteSecond)))
        metric("Runs", "\(ride.runs)")
      }
    }
  }
  func metric(_ name: String, _ value: String) -> some View {
    VStack(spacing: 3) {
      Text(value).font(.title3.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.65)
      Text(name).font(.caption).foregroundStyle(muted)
    }
  }
}

struct RecordingControls: View {
  @ObservedObject var recorder: Recorder
  let resort: Int
  var compact = false
  @State private var ending = false
  @Environment(\.verticalSizeClass) private var sizeClass
  var body: some View {
    let layout =
      sizeClass == .compact
      ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 12))
    layout {
      if let meter = recorder.meter {
        Label(
          recorder.paused ? "Paused" : recorder.locating ? "Waiting for GPS…" : "Recording",
          systemImage: "record.circle.fill"
        ).foregroundStyle(.orange)
        TimelineView(.periodic(from: .now, by: 1)) { clock in
          RideNumbers(
            ride: meter.ride, current: recorder.paused ? 0 : meter.liveSpeed(at: clock.date),
            seconds: recorder.elapsed(clock.date), compact: compact)
        }
        HStack {
          Button(recorder.paused ? "Resume" : "Pause") {
            if recorder.paused { recorder.start(meter.ride.resort) } else { recorder.pause() }
          }.frame(maxWidth: .infinity)
          Button("Finish") { ending = true }.tint(.orange).frame(maxWidth: .infinity)
        }.buttonStyle(.bordered).controlSize(.large)
          .confirmationDialog("Finish ride?", isPresented: $ending) {
            Button(recorder.points.isEmpty ? "End without GPS data" : "Finish & save") {
              recorder.finish()
            }
          }
      } else {
        Button {
          recorder.start(resort)
        } label: {
          Label("Start ride", systemImage: "figure.skiing.downhill").font(.headline)
            .frame(maxWidth: .infinity).padding(.vertical, 4)
        }.buttonStyle(.borderedProminent).foregroundStyle(mountainBackground)
          .buttonBorderShape(.capsule).controlSize(.large)
      }
    }
  }
}

struct RideReview: View {
  let ride: Ride
  let files: RideFiles
  @State private var route = [TrackPoint]()
  @State private var failed = false
  var body: some View {
    ScrollView {
      VStack(spacing: 20) {
        Text(ride.date.formatted()).foregroundStyle(muted)
        RideNumbers(ride: ride, seconds: ride.seconds)
        if failed {
          Text("Route unavailable")
        } else if route.isEmpty {
          ProgressView()
        } else {
          MountainMap(resort: ride.resort, points: route).frame(height: 420)
          Label("Recorded route", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            .foregroundStyle(.orange)
        }
      }.padding()
    }.background(mountainBackground).navigationTitle(Resort.all[ride.resort].name)
      .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
      .task {
        do { route = try await Task.detached { try files.route(ride.id) }.value } catch {
          failed = true
        }
      }
  }
}
