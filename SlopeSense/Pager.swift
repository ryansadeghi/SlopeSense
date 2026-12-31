import SwiftUI

enum MountainMotion {
  static let dockHeight: CGFloat = 68
  static let snap = Animation.interactiveSpring(
    response: 0.34, dampingFraction: 0.88, blendDuration: 0.1)
}

// A single fractional page drives both the screen and the selection lens.
struct MountainPager<Home: View, Slopes: View, Profile: View>: View {
  @Binding var tab: Int
  let home: Home
  let slopes: Slopes
  let profile: Profile
  @Environment(\.accessibilityReduceMotion) private var reduced
  @StateObject private var mapTouches = MapTouches()
  @State private var drag = PageDrag()
  @GestureState private var tracking = false

  private var position: CGFloat { CGFloat(tab) + drag.offset }

  var body: some View {
    GeometryReader { proxy in
      let width = max(1, proxy.size.width)
      HStack(spacing: 0) {
        home.frame(width: width).accessibilityHidden(tab != 0)
        slopes.frame(width: width).accessibilityHidden(tab != 1)
        profile.frame(width: width).accessibilityHidden(tab != 2)
      }
      .frame(height: proxy.size.height)
      .offset(x: -width * position)
      .frame(width: width, alignment: .leading)
      .clipShape(PageBounds())
      .contentShape(Rectangle())
      .environmentObject(mapTouches)
      .simultaneousGesture(pan(span: width, page: true))
    }
    .safeAreaInset(edge: .bottom, spacing: 0) { dock }
    .onChange(of: tracking) { active in
      if !active && drag.horizontal != nil {
        withAnimation(reduced ? nil : MountainMotion.snap) { drag = PageDrag() }
      }
    }
  }

  private func pan(span: CGFloat, page: Bool = false) -> some Gesture {
    DragGesture(minimumDistance: 12, coordinateSpace: .global)
      .updating($tracking) { _, active, _ in active = true }
      .onChanged { value in
        if page && tab == 1 && mapTouches.contains(value.startLocation) { return }
        if drag.horizontal == nil {
          drag.horizontal = abs(value.translation.width) > abs(value.translation.height) * 1.2
        }
        guard drag.horizontal == true else { return }
        drag.offset = PageDrag.travel(
          tab: tab, delta: -value.translation.width / span, reduced: reduced)
      }
      .onEnded { value in
        if page && tab == 1 && mapTouches.contains(value.startLocation) { return }
        guard abs(value.translation.width) > abs(value.translation.height) * 1.2 else {
          withAnimation(reduced ? nil : MountainMotion.snap) { drag = PageDrag() }
          return
        }
        let target = PageDrag.destination(
          tab: tab, delta: -value.translation.width / span,
          projected: -value.predictedEndTranslation.width / span)
        withAnimation(reduced ? nil : MountainMotion.snap) {
          drag = PageDrag()
          tab = target
        }
      }
  }

  private var dock: some View {
    GeometryReader { proxy in
      let step = max(1, proxy.size.width / 3)
      let highlight = min(2, max(0, Int(position.rounded())))
      ZStack(alignment: .leading) {
        Color.clear.alpineGlass(.selection)
          .frame(width: step)
          .offset(x: step * min(2.03, max(-0.03, position)))
          .allowsHitTesting(false)
        HStack(spacing: 0) {
          ForEach(0..<3, id: \.self) { i in
            Button {
              withAnimation(reduced ? nil : MountainMotion.snap) { tab = i }
            } label: {
              VStack(spacing: 2) {
                Image(systemName: ["house", "mountain.2", "person"][i])
                  .symbolVariant(highlight == i ? .fill : .none)
                  .font(.system(size: 21, weight: .medium))
                Text(["Home", "Slopes", "Profile"][i]).font(.caption)
                  .fontWeight(highlight == i ? .semibold : .regular)
              }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(highlight == i ? blue : muted).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(tab == i ? .isSelected : [])
          }
        }
      }.contentShape(Rectangle()).highPriorityGesture(pan(span: step))
    }.frame(height: MountainMotion.dockHeight - 20).padding(5).alpineGlass(.dock).padding(
      .horizontal, 21
    )
    .padding(.vertical, 5).frame(maxWidth: 540)
  }
}

// Allow the terrain and panel background to extend under the status bar and dock.
struct PageBounds: Shape {
  func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -180)) }
}
