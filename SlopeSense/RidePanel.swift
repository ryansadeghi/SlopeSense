import SwiftUI

// Keep the map mounted at a fixed size as the drawer moves.
struct RidePanel<History: View>: View {
  @ObservedObject var recorder: Recorder
  let resort: Int
  let demo: Bool
  let totals: SeasonTotals
  let available: CGFloat
  @Binding var expanded: Bool
  @Binding var headerHeight: CGFloat
  @ViewBuilder let history: () -> History
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.accessibilityReduceTransparency) private var solid
  @GestureState private var drag: CGFloat = 0

  var body: some View {
    let short = available < 470
    let maximum = max(headerHeight, available - MountainMotion.dockHeight - (short ? 0 : 58))
    let layout = short ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 12))
    let height = min(maximum, max(headerHeight, (expanded ? maximum : headerHeight) - drag))
    VStack(spacing: 0) {
      VStack(spacing: 0) {
        Capsule().fill(muted.opacity(0.65)).frame(width: 39, height: 5)
          .frame(maxWidth: .infinity).frame(height: 26).contentShape(Rectangle())
          .onTapGesture { settle(!expanded) }
          .accessibilityAddTraits(.isButton)
          .accessibilityAction { settle(!expanded) }
          .accessibilityLabel(expanded ? "Collapse ride panel" : "Expand ride panel")
        layout {
          if recorder.meter == nil { seasonRow }
          if !demo || recorder.meter != nil {
            RecordingControls(recorder: recorder, resort: resort, compact: !expanded)
          } else {
            Text("Design preview").font(.caption).foregroundStyle(muted)
          }
        }
      }
      .padding(.horizontal, 18).padding(.bottom, 10)
      .fixedSize(horizontal: false, vertical: true)
      .background(
        GeometryReader { proxy in
          Color.clear.onAppear { headerHeight = proxy.size.height }
            .onChange(of: proxy.size.height) { headerHeight = $0 }
        }
      )
      .contentShape(Rectangle())
      .highPriorityGesture(
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
          .updating($drag) { value, state, _ in
            if abs(value.translation.height) > abs(value.translation.width) {
              state = value.translation.height
            }
          }
          .onEnded { value in
            let dy = value.translation.height
            guard abs(dy) > abs(value.translation.width) else { return }
            let forecast = value.predictedEndTranslation.height
            if abs(dy) > 38 || abs(forecast) > 95 { settle(dy < 0) }
          })
      if expanded || drag < 0 {
        history().frame(height: max(0, maximum - headerHeight))
      }
    }
    .frame(height: height, alignment: .top)
    .clipped()
    .background {
      ZStack {
        if !solid { Rectangle().fill(.ultraThinMaterial) }
        mountainBackground.opacity(solid ? 1 : 0.91)
      }
      .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
      .padding(.bottom, -160)
      .shadow(color: .black.opacity(0.28), radius: 14, y: -4)
    }
    .animation(reduced ? nil : MountainMotion.snap, value: expanded)
  }

  private func settle(_ open: Bool) {
    withAnimation(reduced ? nil : MountainMotion.snap) { expanded = open }
  }

  private var seasonRow: some View {
    return HStack(spacing: 0) {
      number(totals.days, "Days")
      Divider().frame(height: 30)
      number(totals.runs, "Runs")
      Divider().frame(height: 30)
      number(totals.vertical, "Vertical (m)")
    }.accessibilityLabel("This season").accessibilityElement(children: .contain)
  }
  private func number(_ value: Int, _ label: String) -> some View {
    VStack(spacing: 2) {
      Text(value, format: .number).font(.title3.bold().monospacedDigit())
      Text(label).font(.caption).foregroundStyle(muted)
    }.lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
  }
}

struct SeasonTotals {
  let days, runs, vertical: Int
  init(_ season: [Day], preview: Bool) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Vancouver")!
    days = preview ? 12 : Set(season.map { calendar.startOfDay(for: $0.date) }).count
    runs = preview ? 86 : season.reduce(0) { $0 + $1.runs }
    vertical = preview ? 24810 : season.reduce(0) { $0 + $1.vertical }
  }
}
