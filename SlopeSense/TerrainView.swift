import MetalKit
import SwiftUI

private struct Projection {
  let x, y, z, screen: Quad
  func project(_ p: Vector) -> CGPoint {
    let v = Quad(p, 1)
    return CGPoint(
      x: CGFloat((1 + simd_dot(v, x)) * screen.x), y: CGFloat((1 - simd_dot(v, y)) * screen.y))
  }
}

// Share immutable GPU resources between the embedded and full-screen maps.
@MainActor private final class TerrainGPU {
  static let shared = try? TerrainGPU()
  let device: MTLDevice
  let queue: MTLCommandQueue
  let surface, path: MTLRenderPipelineState
  let depth, overlay, routeOverlay: MTLDepthStencilState
  let indices: MTLBuffer
  private var lastTexture: (URL, MTLTexture)?
  func reliefTexture(_ url: URL) throws -> MTLTexture {
    if let (cached, texture) = lastTexture, cached == url { return texture }
    let texture = try MTKTextureLoader(device: device).newTexture(URL: url, options: [.SRGB: false])
    lastTexture = (url, texture)
    return texture
  }

  init() throws {
    guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
      let url = Bundle.main.url(forResource: "MountainShaders", withExtension: "txt")
    else {
      throw CocoaError(.featureUnsupported)
    }
    self.device = device
    self.queue = queue
    let lib = try device.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
    func pipeline(_ vertex: String, _ fragment: String) throws -> MTLRenderPipelineState {
      let d = MTLRenderPipelineDescriptor()
      d.vertexFunction = lib.makeFunction(name: vertex)
      d.fragmentFunction = lib.makeFunction(name: fragment)
      d.depthAttachmentPixelFormat = .depth32Float
      let c = d.colorAttachments[0]!
      c.pixelFormat = .bgra8Unorm
      c.isBlendingEnabled = true
      c.sourceRGBBlendFactor = .sourceAlpha
      c.destinationRGBBlendFactor = .oneMinusSourceAlpha
      return try device.makeRenderPipelineState(descriptor: d)
    }
    surface = try pipeline("mountain", "snow")
    path = try pipeline("path", "stroke")
    let state = MTLDepthStencilDescriptor()
    state.depthCompareFunction = .lessEqual
    state.isDepthWriteEnabled = true
    depth = device.makeDepthStencilState(descriptor: state)!
    state.isDepthWriteEnabled = false
    overlay = device.makeDepthStencilState(descriptor: state)!
    state.depthCompareFunction = .always
    routeOverlay = device.makeDepthStencilState(descriptor: state)!
    var triangles = [UInt32]()
    for y in 0..<256 {
      for x in 0..<256 {
        let i = UInt32(y * 257 + x)
        triangles += [i, i + 1, i + 257, i + 257, i + 1, i + 258]
      }
    }
    indices = device.makeBuffer(bytes: triangles, length: triangles.count * 4)!
  }
}

struct TerrainView: UIViewRepresentable {
  @EnvironmentObject var touches: MapTouches
  let relief: Relief
  let resort: Int
  let points: [TrackPoint]
  let reset: Int
  let locate: Bool
  let onPan: () -> Void
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @Binding var selection: Int?
  @Binding var unavailable: Bool

  func makeUIView(context: Context) -> TerrainCanvas {
    let canvas = TerrainCanvas(frame: .zero, device: TerrainGPU.shared?.device)
    touches.views.add(canvas)
    canvas.selected = { selection = $0 }
    do { try canvas.configure(relief, name: Resort.all[resort].name) } catch {
      DispatchQueue.main.async { unavailable = true }
    }
    return canvas
  }
  func updateUIView(_ canvas: TerrainCanvas, context: Context) {
    canvas.onPan = onPan
    canvas.update(
      points, reset: reset, locate: locate, selection: selection, reduceMotion: reduceMotion)
  }
}

final class TerrainCanvas: MTKView, UIGestureRecognizerDelegate {
  private var model: Relief!
  private var grid, paths, highlight, track: MTLBuffer?
  private var texture: MTLTexture?
  private var focus = Vector.zero
  private var angle: Float = -0.28, pitch: Float = 0.82, zoom: Float = 1
  private var choice: Int?, lastReset = 0, count = 0
  private var labels = [UILabel]()
  private var completed = [MTLBuffer]()
  private var route = [Segment]()
  private let marker = rideMarker()
  private var position: Vector?
  private var following = false
  private var transition: (from: Vector, to: Vector, start: CFTimeInterval)?
  var onPan: (() -> Void)?
  var selected: ((Int?) -> Void)?

  func configure(_ relief: Relief, name: String) throws {
    guard let gpu = TerrainGPU.shared,
      let url = Bundle.main.url(forResource: name + "-snow", withExtension: "jpg")
    else {
      throw CocoaError(.featureUnsupported)
    }
    accessibilityIdentifier = "terrainMap"
    model = relief
    focus = relief.center
    grid = buffer(relief.grid)
    paths = buffer(relief.segments)
    texture = try gpu.reliefTexture(url)
    depthStencilPixelFormat = .depth32Float
    isPaused = true
    enableSetNeedsDisplay = true
    clearColor = MTLClearColorMake(0.51, 0.68, 0.82, 1)
    let pan = UIPanGestureRecognizer(target: self, action: #selector(moveCamera))
    let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinchCamera))
    let turn = UIRotationGestureRecognizer(target: self, action: #selector(rotateCamera))
    let tap = UITapGestureRecognizer(target: self, action: #selector(pick))
    let double = UITapGestureRecognizer(target: self, action: #selector(closer))
    double.numberOfTapsRequired = 2
    tap.require(toFail: double)
    for gesture in [pan, pinch, turn, tap, double] {
      gesture.delegate = self
      addGestureRecognizer(gesture)
    }
    for _ in 0..<12 {
      let label = UILabel()
      label.font = .systemFont(ofSize: 11, weight: .semibold)
      label.textColor = .white
      label.backgroundColor = UIColor(red: 0.03, green: 0.10, blue: 0.19, alpha: 0.84)
      label.layer.cornerRadius = 8
      label.clipsToBounds = true
      label.isHidden = true
      addSubview(label)
      labels.append(label)
    }
    marker.isHidden = true
    addSubview(marker)
    preferredFramesPerSecond = 30
    setNeedsDisplay()
  }
  private func buffer<T>(_ data: [T]) -> MTLBuffer? {
    guard !data.isEmpty else { return nil }
    return data.withUnsafeBytes { device?.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }
  }

  private func stopMotion() {
    transition = nil
    isPaused = true
    enableSetNeedsDisplay = true
  }

  func update(_ points: [TrackPoint], reset: Int, locate: Bool, selection: Int?, reduceMotion: Bool)
  {
    guard model != nil else { return }
    let changed = count != points.count
    let acquire = locate && (!following || reset != lastReset)
    following = locate
    if changed {
      // Keep completed segments on the GPU. Only replace the last chunk at each fix.
      if points.count < count {
        completed.removeAll()
        route.removeAll()
        count = 0
      }
      let tail = points.dropFirst(max(0, count - 1))
      count = points.count
      for (a, b) in zip(tail, tail.dropFirst()) where !b.gap {
        route.append(Segment(model.point(a), model.point(b), Quad(1, 0.31, 0, 1), 3))
        if route.count == 256, let chunk = buffer(route) {
          completed.append(chunk)
          route.removeAll(keepingCapacity: true)
        }
      }
      position = points.last.map(model.point)
      track = buffer(route)
    }
    if !locate || reduceMotion { stopMotion() }
    if lastReset != reset && !locate {
      angle = -0.28
      pitch = 0.82
      focus = model.center
      zoom = 1
    }
    lastReset = reset
    if locate, let position, acquire || changed {
      if acquire { zoom = min(24, max(1, model.span * 1.1 / 480)) }
      if acquire || reduceMotion || points.last?.gap == true || window == nil {
        stopMotion()
        focus = position
      } else {
        transition = (focus, position, CACurrentMediaTime())
        enableSetNeedsDisplay = false
        isPaused = false
      }
    }
    if choice != selection {
      choice = selection
      highlight = nil
      if let selection, model.features.indices.contains(selection) {
        let f = model.features[selection]
        let lower = f.path.reduce(f.path[0], simd_min)
        let upper = f.path.reduce(f.path[0], simd_max)
        focus = (lower + upper) / 2
        zoom = min(15, max(1, model.span / max(220, simd_distance(lower, upper) * 1.25)))
        highlight = buffer(zip(f.path, f.path.dropFirst()).map { Segment($0, $1, f.color, 3.6) })
      }
    }
    setNeedsDisplay()
  }

  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
  ) -> Bool {
    other.view === self
  }
  private var scale: Float { Float(min(bounds.width, bounds.height)) * zoom / (model.span * 1.1) }
  private var right: Vector { Vector(cos(angle), sin(angle), 0) }
  private var south: Vector { Vector(-sin(angle), cos(angle), 0) }
  private func pan(_ dx: Float, _ dy: Float) {
    focus += (right * dx + south * dy / cos(pitch)) / scale
    let limit = Float(model.area.width) * 0.31
    focus.x = min(limit, max(-limit, focus.x))
    focus.y = min(limit, max(-limit, focus.y))
    setNeedsDisplay()
  }
  @objc private func moveCamera(_ g: UIPanGestureRecognizer) {
    guard g.state == .changed else { return }
    let delta = g.translation(in: self)
    g.setTranslation(.zero, in: self)
    if g.numberOfTouches > 1 {
      pitch = min(1.05, max(0, pitch - Float(delta.y) * 0.006))
      setNeedsDisplay()
    } else {
      if following {
        stopMotion()
        following = false
        onPan?()
      }
      pan(-Float(delta.x), -Float(delta.y))
    }
  }
  private func magnify(_ factor: Float, at point: CGPoint) {
    let old = zoom
    zoom = min(24, max(0.85, zoom * factor))
    if following {
      setNeedsDisplay()
      return
    }
    let ratio = zoom / old - 1
    pan(Float(point.x - bounds.midX) * ratio, Float(point.y - bounds.midY) * ratio)
  }
  @objc private func pinchCamera(_ g: UIPinchGestureRecognizer) {
    magnify(Float(g.scale), at: g.location(in: self))
    g.scale = 1
  }
  @objc private func rotateCamera(_ g: UIRotationGestureRecognizer) {
    angle -= Float(g.rotation)
    g.rotation = 0
    setNeedsDisplay()
  }
  @objc private func closer(_ g: UITapGestureRecognizer) {
    magnify(2, at: g.location(in: self))
  }
  @objc private func pick(_ g: UITapGestureRecognizer) {
    let target = g.location(in: self)
    if let label = labels.first(where: { !$0.isHidden && $0.frame.contains(target) }) {
      selected?(label.tag)
      return
    }
    let camera = projection
    var best: CGFloat = 18 * 18
    var result: Int?
    for feature in model.features {
      var a = camera.project(feature.path[0])
      for point in feature.path.dropFirst() {
        let b = camera.project(point)
        let dx = b.x - a.x
        let dy = b.y - a.y
        let t = min(
          1, max(0, ((target.x - a.x) * dx + (target.y - a.y) * dy) / max(0.01, dx * dx + dy * dy)))
        let x = a.x + t * dx - target.x
        let y = a.y + t * dy - target.y
        let distance = x * x + y * y
        if distance < best {
          best = distance
          result = feature.id
        }
        a = b
      }
    }
    selected?(result)
  }
  private var projection: Projection {
    let w = Float(bounds.midX)
    let h = Float(bounds.midY)
    func row(_ v: Vector, _ offset: Float = 0) -> Quad { Quad(v, offset - simd_dot(v, focus)) }
    let up = Vector(0, 0, 1.25)
    return Projection(
      x: row(right * scale / w), y: row((up * sin(pitch) - south * cos(pitch)) * scale / h),
      z: row(-(south * sin(pitch) + up * cos(pitch)) / Float(model.area.width * 2), 0.5),
      screen: Quad(w, h, 0, 0))
  }

  override func draw(_ rect: CGRect) {
    guard let gpu = TerrainGPU.shared, let model, let texture, !bounds.isEmpty,
      let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
      let cmd = gpu.queue.makeCommandBuffer(),
      let encoder = cmd.makeRenderCommandEncoder(descriptor: pass)
    else { return }
    if let motion = transition {
      let t = min(1, Float((CACurrentMediaTime() - motion.start) / 0.42))
      focus = motion.from + (motion.to - motion.from) * (t * t * (3 - 2 * t))
      if t >= 1 { stopMotion() }
    }
    var camera = projection
    encoder.setVertexBytes(&camera, length: MemoryLayout<Projection>.stride, index: 0)
    encoder.setRenderPipelineState(gpu.surface)
    encoder.setDepthStencilState(gpu.depth)
    encoder.setFragmentTexture(texture, index: 0)
    encoder.setVertexBuffer(grid, offset: 0, index: 1)
    encoder.drawIndexedPrimitives(
      type: .triangle, indexCount: gpu.indices.length / 4, indexType: .uint32,
      indexBuffer: gpu.indices, indexBufferOffset: 0)
    encoder.setRenderPipelineState(gpu.path)
    encoder.setDepthStencilState(gpu.overlay)
    func render(_ lines: MTLBuffer) {
      encoder.setVertexBuffer(lines, offset: 0, index: 1)
      for style in [Quad(0.85, 0.87, 0, 0), Quad.zero] {
        var value = style
        encoder.setVertexBytes(&value, length: 16, index: 2)
        encoder.drawPrimitives(
          type: .triangleStrip, vertexStart: 0, vertexCount: 4,
          instanceCount: lines.length / MemoryLayout<Segment>.stride)
      }
    }
    if let paths { render(paths) }
    if let highlight { render(highlight) }
    // Keep the recorded path readable across ridges and sparse GPS samples.
    encoder.setDepthStencilState(gpu.routeOverlay)
    for chunk in completed { render(chunk) }
    if let track { render(track) }
    encoder.endEncoding()
    cmd.present(drawable)
    cmd.commit()
    var frames = [
      CGRect(x: 0, y: 0, width: 165, height: 62),
      CGRect(x: bounds.width - 65, y: 0, width: 65, height: 116),
    ]
    marker.isHidden = position == nil
    if let position {
      marker.center = camera.project(position)
      frames.append(marker.frame)
    }
    var shown = 0
    var names = Set<String>()
    labels.forEach { $0.isHidden = true }
    for f in model.features.reversed() where !f.trail.name.isEmpty {
      if shown == labels.count { break }
      guard f.id == choice || f.length * scale > (f.lift ? 70 : 115),
        !names.contains(f.name)
      else { continue }
      let p = camera.project(f.path[f.path.count / 2])
      guard bounds.contains(p) else { continue }
      let label = labels[shown]
      label.text =
        "  " + (f.lift ? "↟ " : Grade(f.trail.grade).symbol + " ")
        + f.name.components(separatedBy: ",")[0] + "  "
      label.sizeToFit()
      label.frame.size.height = 19
      label.center = CGPoint(x: p.x, y: p.y - 13)
      let frame = label.frame.insetBy(dx: -4, dy: -4)
      guard bounds.insetBy(dx: 4, dy: 4).contains(frame),
        !frames.contains(where: { $0.intersects(frame) })
      else { continue }
      label.tag = f.id
      label.isHidden = false
      names.insert(f.name)
      shown += 1
      frames.append(frame)
    }
  }
}
