import SwiftUI

enum LensKind { case dock, control, selection, badge }
let mountainBackground = Color(red: 0.057, green: 0.063, blue: 0.10)
let mountainRow = Color(red: 0.102, green: 0.115, blue: 0.16)

private struct AlpineGlass: ViewModifier {
  @Environment(\.accessibilityReduceTransparency) private var solid
  let kind: LensKind

  @ViewBuilder func body(content: Content) -> some View {
    if kind == .selection {
      // A single sheet of glass carries a flat moving selection.
      content.background(Color.white.opacity(solid ? 0.19 : 0.115), in: Capsule())
    } else if solid {
      content.background(mountainRow, in: Capsule())
    } else if #available(iOS 26.0, *) {
      if kind == .control {
        content.glassEffect(.regular.interactive(), in: Capsule())
      } else {
        content.glassEffect(.regular, in: Capsule())
      }
    } else {
      content.background(.regularMaterial, in: Capsule())
    }
  }
}
extension View {
  func alpineGlass(_ kind: LensKind = .control) -> some View {
    modifier(AlpineGlass(kind: kind))
  }

  func mountainList() -> some View {
    scrollContentBackground(.hidden)
      .background(mountainBackground.ignoresSafeArea())
      .toolbarBackground(mountainBackground, for: .navigationBar)
      .tint(blue)
  }
}
