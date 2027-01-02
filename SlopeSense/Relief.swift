import Foundation
import simd

typealias Vector = SIMD3<Float>
typealias Quad = SIMD4<Float>
struct Segment {
  let a, b, color: Quad
  init(_ p: Vector, _ q: Vector, _ color: Quad, _ radius: Float) {
    a = Quad(p, radius)
    b = Quad(q, 0)
    self.color = color
  }
}

struct Feature: Identifiable {
  let id: Int
  let trail: Trail
  let path: [Vector]
  let length: Float
  let vertical: Float
  var lift: Bool { trail.grade == "lift" }
  var name: String { trail.name.isEmpty ? "Unnamed trail" : trail.name }
  var level: String { lift ? "Lift" : Grade(trail.grade).rawValue }
  var color: Quad {
    if lift { return Quad(0.68, 0.16, 0.09, 1) }
    switch Grade(trail.grade) {
    case .green: return Quad(0, 0.71, 0.31, 1)
    case .blue: return Quad(0.01, 0.39, 0.99, 1)
    case .black: return Quad(0.04, 0.08, 0.15, 1)
    case .double: return Quad(0.57, 0.11, 0.81, 1)
    case .other: return Quad(0.41, 0.48, 0.56, 1)
    }
  }
}

struct Relief {
  struct Area: Decodable {
    let lat, lon, width: Double
    let lifts: [Trail]
  }
  let area: Area
  let grid: [Quad]
  let features: [Feature]
  let segments: [Segment]
  let center: Vector
  let span: Float

  static func load(_ name: String) async throws -> Relief {
    guard let meta = Bundle.main.url(forResource: name + "-terrain", withExtension: "json"),
      let dem = Bundle.main.url(forResource: name, withExtension: "dem")
    else { throw CocoaError(.fileNoSuchFile) }
    let area = try JSONDecoder().decode(Area.self, from: Data(contentsOf: meta))
    let data = try Data(contentsOf: dem)
    guard data.count == 257 * 257 * 2 else { throw CocoaError(.fileReadCorruptFile) }
    let heights = data.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
    let trails = try await TrailCache.shared.load(name)
    return Relief(area: area, heights: heights, trails: trails)
  }

  init(area: Area, heights: [Int16], trails: [Trail]) {
    self.area = area
    let width = Float(area.width)
    var grid = [Quad]()
    for i in heights.indices {
      grid.append(
        Quad(
          Float(i % 257 - 128) * width / 256, Float(i / 257 - 128) * width / 256, Float(heights[i]),
          1))
    }
    self.grid = grid
    var features = [Feature]()
    var lines = [Segment]()
    var low = Vector(repeating: .infinity)
    var high = -low
    for trail in trails + area.lifts where trail.points.count > 1 {
      let path = trail.points.map { Self.point($0[0], $0[1], area, grid) }
      let length = zip(path, path.dropFirst()).reduce(Float.zero) { $0 + simd_distance($1.0, $1.1) }
      let altitudes = path.map(\.z)
      let feature = Feature(
        id: features.count, trail: trail, path: path, length: length,
        vertical: (altitudes.max() ?? 0) - (altitudes.min() ?? 0))
      features.append(feature)
      if !feature.lift {
        for p in path {
          low = simd_min(low, p)
          high = simd_max(high, p)
        }
      }
      for (a, b) in zip(path, path.dropFirst()) {
        lines.append(
          Segment(a, b, feature.color, feature.lift ? 1.05 : (trails.count > 300 ? 1.25 : 1.9)))
      }
    }
    self.features = features
    self.segments = lines
    center = (low + high) / 2
    span = max(high.x - low.x, high.y - low.y)
  }

  func point(_ fix: TrackPoint) -> Vector { Self.point(fix.lat, fix.lon, area, grid) }
  static func point(_ lat: Double, _ lon: Double, _ area: Area, _ grid: [Quad]) -> Vector {
    let x = Float((lon - area.lon) * 111319 * cos(area.lat * .pi / 180))
    let y = Float((area.lat - lat) * 111319)
    let scale = 256 / Float(area.width)
    let u = min(255.999, max(0, x * scale + 128))
    let v = min(255.999, max(0, y * scale + 128))
    let i = Int(v) * 257 + Int(u)
    let dx = u - floor(u)
    let dy = v - floor(v)
    let h0 = grid[i].z * (1 - dx) + grid[i + 1].z * dx
    let h1 = grid[i + 257].z * (1 - dx) + grid[i + 258].z * dx
    return Vector(x, y, h0 * (1 - dy) + h1 * dy)
  }
}

actor ReliefCache {
  static let shared = ReliefCache()
  private var items = [String: Relief]()
  func load(_ name: String) async throws -> Relief {
    if let item = items[name] { return item }
    let item = try await Relief.load(name)
    items[name] = item
    return item
  }
}
