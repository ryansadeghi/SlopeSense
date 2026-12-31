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

private struct Trail: Decodable {
  let name, grade: String
  let points: [[Double]]
}

private actor TrailCache {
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

struct TrailMap: UIViewRepresentable {
  @EnvironmentObject var touches: MapTouches
  let resort: Int
  var points: [TrackPoint] = []
  var live = false
  var recenter = 0
  var follow = false
  @Environment(\.accessibilityReduceMotion) var reduced

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeUIView(context: Context) -> MKMapView {
    let map = MKMapView()
    touches.views.add(map)
    map.delegate = context.coordinator
    let config = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted)
    config.pointOfInterestFilter = .excludingAll
    map.preferredConfiguration = config
    map.overrideUserInterfaceStyle = .light
    map.showsScale = true
    map.isPitchEnabled = false
    map.isRotateEnabled = false
    return map
  }
  func updateUIView(_ map: MKMapView, context: Context) {
    let owner = context.coordinator
    if owner.resort != resort {
      owner.load(resort, on: map)
    }
    owner.draw(points, on: map, live: live)
    if owner.recenter != recenter {
      owner.recenter = recenter
      if follow, let point = points.last {
        map.setRegion(
          .init(center: point.coordinate, latitudinalMeters: 850, longitudinalMeters: 850),
          animated: !reduced)
      } else {
        owner.fit(map, animated: !reduced)
      }
    }
  }

  final class Coordinator: NSObject, MKMapViewDelegate {
    var resort = -1, recenter = 0
    private var labels = [MKPointAnnotation]()
    private var bounds = MKMapRect.null
    private var track = [MKPolyline]()
    private var drawn = 0
    private let dot = MKPointAnnotation()
    private var routeBounds = MKMapRect.null
    private var reviewing = false

    func load(_ index: Int, on map: MKMapView) {
      resort = index
      map.removeOverlays(map.overlays)
      map.removeAnnotations(map.annotations)
      labels = []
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
        self.fit(map, animated: false)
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
      if show { map.addAnnotations(labels) } else { map.removeAnnotations(labels) }
    }
    func mapView(_ map: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
      if annotation === dot {
        let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
        view.image = UIImage(systemName: "circle.inset.filled")?.withTintColor(
          .systemOrange, renderingMode: .alwaysOriginal)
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
