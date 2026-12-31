import SwiftUI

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
  var expanded = false
  @State private var full = false
  @State private var reset = 0
  @State private var follow = false

  var body: some View {
    VStack(spacing: 8) {
      TrailMap(resort: resort, points: points, live: live, recenter: reset, follow: follow)
        .overlay(alignment: .topTrailing) {
          VStack(spacing: 6) {
            if !expanded {
              action("Expand trail map", "arrow.up.left.and.arrow.down.right") { full = true }
            }
            action("Fit map", "scope") {
              follow = false
              reset += 1
            }
            if live && !points.isEmpty {
              action("Show my position", "location.fill") {
                follow = true
                reset += 1
              }
            }
          }.padding(9)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
      HStack(spacing: 5) {
        ForEach(Grade.allCases, id: \.self) { grade in
          HStack(spacing: 2) {
            Text(grade.symbol).foregroundColor(Color(grade.color))
              .background(grade == .black ? Color.white.clipShape(Circle()) : nil)
            Text(grade.rawValue)
          }
        }
      }.font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
      Link(
        "© OpenStreetMap contributors · OpenSkiMap",
        destination: URL(string: "https://www.openstreetmap.org/copyright")!
      ).font(.caption2)
    }
    .sheet(isPresented: $full) {
      NavigationStack {
        MountainMap(resort: resort, points: points, live: live, expanded: true)
          .padding(.horizontal, 8).background(mountainBackground)
          .navigationTitle(Resort.all[resort].name).navigationBarTitleDisplayMode(.inline)
          .toolbar { Button("Done") { full = false } }
      }.presentationDragIndicator(.hidden)
    }
  }
  func action(_ title: String, _ icon: String, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
      Image(systemName: icon).font(.headline).frame(width: 44, height: 44).alpineGlass().background(
        mountainRow.opacity(0.85), in: Circle())
    }.buttonStyle(.plain).accessibilityLabel(title)
  }
}

struct RideNumbers: View {
  let ride: Ride
  var current: Double?
  var seconds: Double
  var body: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
      metric(
        current == nil ? "Avg km/h" : "Live km/h",
        String(format: "%.1f", current ?? ride.distance * 3.6 / max(1, seconds)))
      metric("Top km/h", String(format: "%.1f", ride.peak))
      metric("Vertical", "\(Int(ride.vertical)) m")
      metric("Distance", String(format: "%.2f km", ride.distance / 1000))
      metric("Time", Duration.seconds(Int(seconds)).formatted(.time(pattern: .hourMinuteSecond)))
      metric("Runs", "\(ride.runs)")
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
  @State private var ending = false
  var body: some View {
    VStack(spacing: 12) {
      if let meter = recorder.meter {
        Label(
          recorder.paused ? "Paused" : recorder.locating ? "Waiting for GPS…" : "Recording",
          systemImage: "record.circle.fill"
        ).foregroundStyle(.orange)
        TimelineView(.periodic(from: .now, by: 1)) { clock in
          RideNumbers(
            ride: meter.ride, current: recorder.paused ? 0 : meter.liveSpeed(at: clock.date),
            seconds: recorder.elapsed(clock.date))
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
      .navigationBarTitleDisplayMode(.inline)
      .task {
        do { route = try await Task.detached { try files.route(ride.id) }.value } catch {
          failed = true
        }
      }
  }
}
