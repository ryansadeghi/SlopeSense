import SwiftUI

enum LensKind { case dock, control, selection, badge }

/// The system material refracts the scene. Edge lighting stays local to each
/// capsule so a pale snow field and the dark home background share a silhouette.
private struct AlpineGlass: ViewModifier {
  @Environment(\.accessibilityReduceTransparency) private var solid
  let kind: LensKind
  private let ink = Color(red: 0.065, green: 0.105, blue: 0.18)
  private let ice = Color(red: 0.64, green: 0.82, blue: 1)
  private let sun = Color(red: 1, green: 0.85, blue: 0.73)

  @ViewBuilder private func surface(_ content: Content) -> some View {
    if solid {
      content.background(
        kind == .selection ? Color(red: 0.19, green: 0.27, blue: 0.38) : ink, in: Capsule())
    } else if kind == .selection {
      content.background(ice.opacity(0.11), in: Capsule())
    } else if #available(iOS 26.0, *) {
      let glass = Glass.regular.tint(ink.opacity(kind == .dock ? 0.22 : 0.38))
      content.glassEffect(kind == .control ? glass.interactive() : glass, in: Capsule())
    } else {
      content.background(ink.opacity(0.36), in: Capsule()).background(
        .ultraThinMaterial, in: Capsule())
    }
  }

  func body(content: Content) -> some View {
    surface(content)
      .overlay {
        if !solid {
          GeometryReader { geometry in
            let h = geometry.size.height
            let w = geometry.size.width
            let inset = min(0.5, 0.24 * h / max(w, 1))
            ZStack {
              LinearGradient(
                colors: [
                  ice.opacity(kind == .selection ? 0.32 : 0.12),
                  .clear, .clear, ice.opacity(0.13),
                ], startPoint: .top, endPoint: .bottom)
              RadialGradient(
                colors: [.white.opacity(0.85), ice.opacity(0.33), .clear],
                center: UnitPoint(x: inset, y: 0.035), startRadius: 0, endRadius: h * 0.53)
              RadialGradient(
                colors: [sun.opacity(0.86), sun.opacity(0.29), .clear],
                center: UnitPoint(x: 1 - inset, y: 0.97), startRadius: 0, endRadius: h * 0.47)
            }
            .clipShape(Capsule())
            .overlay(
              Capsule().strokeBorder(
                LinearGradient(
                  colors: [
                    .white.opacity(0.92), ice.opacity(0.32), ice.opacity(0.17),
                    .white.opacity(0.76),
                  ],
                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.85))
          }.allowsHitTesting(false)
        }
      }
      .shadow(
        color: .black.opacity(kind == .dock ? 0.32 : 0.19), radius: kind == .dock ? 10 : 4, y: 3)
  }
}
extension View {
  func alpineGlass(_ kind: LensKind = .control) -> some View {
    modifier(AlpineGlass(kind: kind))
  }
}
