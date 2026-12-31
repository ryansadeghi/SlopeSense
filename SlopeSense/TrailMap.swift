import MapKit
import SwiftUI

enum Grade: String, CaseIterable {
  case green = "Easy"
  case blue = "Intermediate"
  case black = "Advanced"
  case double = "Expert"
  case other = "Other"
  init(_ value: String) {
    switch value {
    case "easy", "novice": self = .green
    case "intermediate": self = .blue
    case "advanced": self = .black
    case "expert": self = .double
    default: self = .other
    }
  }
  var color: UIColor {
    switch self {
    case .green: return .systemGreen
    case .blue: return .systemBlue
    case .black: return .black
    case .double: return .systemPurple
    case .other: return .systemGray
    }
  }
  var symbol: String {
    switch self {
    case .green: return "●"
    case .blue: return "■"
    case .black: return "◆"
    case .double: return "◆◆"
    case .other: return "–"
    }
  }
}

struct Trail: Decodable {
  let name, grade: String
  let points: [[Double]]
}

actor TrailCache {
  static let shared = TrailCache()
  private var cache = [String: [Trail]]()
  func load(_ name: String) throws -> [Trail] {
    if let cached = cache[name] { return cached }
    guard let url = Bundle.main.url(forResource: name, withExtension: "json")
    else { throw CocoaError(.fileNoSuchFile) }
    let trails = try JSONDecoder().decode([Trail].self, from: Data(contentsOf: url))
    cache[name] = trails
    return trails
  }
}

// Use the same accepted GPS point for the marker, camera and recorded line.
// A separate MapKit location feed could lead or lag the saved route.
@MainActor func rideMarker() -> UIView {
  let halo = UIView(frame: CGRect(x: 0, y: 0, width: 36, height: 36))
  halo.isUserInteractionEnabled = false
  halo.isAccessibilityElement = true
  halo.accessibilityLabel = "Ride position"
  halo.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.22)
  halo.layer.cornerRadius = 18
  let core = UIView(frame: halo.bounds.insetBy(dx: 7, dy: 7))
  core.layer.cornerRadius = 11
  core.layer.borderWidth = 3
  core.layer.borderColor = UIColor.white.cgColor
  core.layer.shadowOpacity = 0.32
  core.layer.shadowRadius = 3
  core.layer.shadowOffset = CGSize(width: 0, height: 1)
  core.backgroundColor = .systemBlue
  halo.addSubview(core)
  return halo
}

struct TrailMap: UIViewRepresentable {
  @EnvironmentObject var touches: MapTouches
  let resort: Int
  var points: [TrackPoint] = []
  var live = false
  var recenter = 0
  var follow = false
  var onPan: () -> Void = {}
  @Environment(\.accessibilityReduceMotion) var reduced

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeUIView(context: Context) -> MKMapView {
    let map = MKMapView()
    touches.views.add(map)
    map.delegate = context.coordinator
    let pan = UIPanGestureRecognizer(
      target: context.coordinator, action: #selector(Coordinator.pan(_:)))
    pan.delegate = context.coordinator
    pan.cancelsTouchesInView = false
    pan.maximumNumberOfTouches = 1
    map.addGestureRecognizer(pan)
    let config = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted)
    config.pointOfInterestFilter = .excludingAll
    map.preferredConfiguration = config
    map.overrideUserInterfaceStyle = .light
    map.showsScale = true
    map.isPitchEnabled = true
    map.isRotateEnabled = true
    return map
  }
  func updateUIView(_ map: MKMapView, context: Context) {
    let owner = context.coordinator
    if owner.resort != resort {
      owner.load(resort, on: map)
    }
    owner.onPan = onPan
    let newFix = owner.drawn != points.count
    let reset = owner.recenter != recenter
    let acquire = follow && (!owner.following || reset)
    owner.recenter = recenter
    owner.following = follow
    owner.draw(points, on: map, live: live)
    if follow, let point = points.last {
      if acquire {
        map.setRegion(
          .init(center: point.coordinate, latitudinalMeters: 480, longitudinalMeters: 480),
          animated: !reduced && map.window != nil)
      } else if newFix {
        map.setCenter(point.coordinate, animated: !reduced && !point.gap)
      }
    } else if reset {
      owner.fit(map, animated: !reduced)
    }
  }

  final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
    var resort = -1, recenter = 0
    var following = false
    var onPan: (() -> Void)?
    @objc func pan(_ gesture: UIPanGestureRecognizer) {
      if following && gesture.state == .began { onPan?() }
    }
    func gestureRecognizer(
      _ gestureRecognizer: UIGestureRecognizer,
      shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool { true }
    private var labels = [MKPointAnnotation]()
    private var bounds = MKMapRect.null
    private var track = [MKPolyline]()
    private(set) var drawn = 0
    private var labelsVisible = false
    private let dot = MKPointAnnotation()
    private var routeBounds = MKMapRect.null
    private var reviewing = false

    func load(_ index: Int, on map: MKMapView) {
      resort = index
      map.removeOverlays(map.overlays)
      map.removeAnnotations(map.annotations)
      labels = []
      labelsVisible = false
      bounds = .null
      track = []
      drawn = 0
      routeBounds = .null
      let area = Resort.all[index]
      let span = index == 3 ? 12000.0 : 3000.0
      map.setRegion(
        .init(
          center: .init(latitude: area.lat, longitude: area.lon),
          latitudinalMeters: span, longitudinalMeters: span), animated: false)
      Task { @MainActor [weak self, weak map] in
        guard let trails = try? await TrailCache.shared.load(area.name),
          let self, let map, self.resort == index
        else { return }
        var groups = [Grade: [MKPolyline]]()
        var named = Set<String>()
        for trail in trails {
          let coordinates = trail.points.map {
            CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1])
          }
          let line = MKPolyline(coordinates: coordinates, count: coordinates.count)
          let grade = Grade(trail.grade)
          groups[grade, default: []].append(line)
          self.bounds = self.bounds.union(line.boundingMapRect)
          if !trail.name.isEmpty, named.insert(trail.name).inserted {
            let label = MKPointAnnotation()
            label.title = grade.symbol + " " + trail.name
            label.subtitle = grade.rawValue
            label.coordinate = coordinates[coordinates.count / 2]
            self.labels.append(label)
          }
        }
        for grade in Grade.allCases {
          guard let lines = groups[grade] else { continue }
          let layer = MKMultiPolyline(lines)
          layer.title = grade.rawValue
          map.insertOverlay(layer, at: 0)
        }
        if self.drawn == 0 { self.fit(map, animated: false) }
        self.updateLabels(map)
      }
    }

    func draw(_ points: [TrackPoint], on map: MKMapView, live: Bool) {
      reviewing = !live && !points.isEmpty
      if points.count < drawn {
        map.removeOverlays(track)
        map.removeAnnotation(dot)
        track = []
        routeBounds = .null
        drawn = 0
        fit(map, animated: false)
      }
      guard points.count > drawn, let last = points.last else { return }
      // Only replace the final small polyline while recording.
      var start = drawn
      if let tail = track.last, !points[drawn - 1].gap, tail.pointCount < 128, !points[drawn].gap {
        start -= tail.pointCount
        map.removeOverlay(tail)
        track.removeLast()
      } else if drawn > 0 && !points[drawn].gap {
        start -= 1
      }
      for i in start..<points.count {
        let p = MKMapPoint(points[i].coordinate)
        routeBounds = routeBounds.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1))
        if points[i].gap { start = i }
        if i == points.count - 1 || points[i + 1].gap || i - start == 127 {
          let coords = points[start...i].map(\.coordinate)
          if coords.count > 1 {
            let line = MKPolyline(coordinates: coords, count: coords.count)
            track.append(line)
            map.addOverlay(line)
          }
          start = i
        }
      }
      dot.coordinate = last.coordinate
      if drawn == 0 {
        map.addAnnotation(dot)
        if reviewing { fit(map, animated: false) }
      }
      drawn = points.count
    }

    func fit(_ map: MKMapView, animated: Bool) {
      let rect = reviewing ? routeBounds : bounds
      guard !rect.isNull else { return }
      let pad = MKMapPointsPerMeterAtLatitude(rect.origin.coordinate.latitude) * 70
      map.setVisibleMapRect(
        rect.insetBy(dx: -pad, dy: -pad),
        edgePadding: .init(top: 30, left: 22, bottom: 34, right: 22), animated: animated)
    }
    func mapView(_ map: MKMapView, regionDidChangeAnimated animated: Bool) { updateLabels(map) }
    private func updateLabels(_ map: MKMapView) {
      let show = map.region.span.latitudeDelta < 0.015
      guard !labels.isEmpty, show != labelsVisible else { return }
      labelsVisible = show
      if show { map.addAnnotations(labels) } else { map.removeAnnotations(labels) }
    }
    func mapView(_ map: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
      if annotation === dot {
        let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
        let marker = rideMarker()
        view.bounds = marker.bounds
        view.addSubview(marker)
        view.zPriority = .max
        view.accessibilityLabel = reviewing ? "Route end" : "Ride position"
        marker.accessibilityLabel = view.accessibilityLabel
        view.displayPriority = .required
        return view
      }
      let label = UILabel()
      label.text = "  " + ((annotation.title ?? nil) ?? "") + "  "
      label.font = .systemFont(ofSize: 12, weight: .semibold)
      label.textColor = .black
      label.backgroundColor = UIColor.white.withAlphaComponent(0.92)
      label.layer.cornerRadius = 7
      label.clipsToBounds = true
      label.sizeToFit()
      let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
      view.frame.size = label.bounds.size
      view.addSubview(label)
      view.displayPriority = .defaultLow
      view.centerOffset = CGPoint(x: 0, y: -13)
      return view
    }
    func mapView(_ map: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
      if let group = overlay as? MKMultiPolyline {
        let renderer = MKMultiPolylineRenderer(multiPolyline: group)
        let grade = Grade(rawValue: group.title ?? "") ?? .other
        renderer.strokeColor = grade.color
        renderer.lineWidth = grade == .other ? 2 : 3.2
        renderer.lineJoin = .round
        renderer.lineCap = .round
        return renderer
      }
      let renderer = MKPolylineRenderer(overlay: overlay)
      renderer.strokeColor = .systemOrange
      renderer.lineWidth = 5
      renderer.lineCap = .round
      renderer.lineJoin = .round
      return renderer
    }
  }
}
