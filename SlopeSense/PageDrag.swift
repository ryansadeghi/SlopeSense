import Foundation

struct PageDrag {
  var horizontal: Bool?
  var offset: CGFloat = 0

  static func travel(tab: Int, delta: CGFloat, reduced: Bool) -> CGFloat {
    let low = tab == 0 ? 0.0 : -1.0
    let high = tab == 2 ? 0.0 : 1.0
    let bounded = min(high, max(low, delta))
    let excess = delta - bounded
    // Increase resistance with distance and cap the stretch at 16% of a screen.
    return reduced ? bounded : bounded + 0.16 * excess / (abs(excess) + 0.36)
  }

  static func destination(tab: Int, delta: CGFloat, projected: CGFloat) -> Int {
    let intent = delta + min(0.4, max(-0.4, (projected - delta) * 0.55))
    guard abs(intent) >= 0.32 else { return tab }
    return min(2, max(0, tab + (intent > 0 ? 1 : -1)))
  }
}
