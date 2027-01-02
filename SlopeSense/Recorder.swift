import CoreLocation
import SwiftUI

@MainActor
final class Recorder: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
  @Published private(set) var history = [Ride]()
  @Published private(set) var meter: RideMeter?
  @Published private(set) var paused = false
  @Published private(set) var points = [TrackPoint]()
  @Published var problem: String?
  @Published var locating = false
  private var pending: Int?
  private var saved = 0
  private var resumed = Date()
  private var accumulated = 0.0
  private let gps = CLLocationManager()
  let files: RideFiles = {
    #if targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("-isolatedUITest") {
        return RideFiles(
          root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
      }
    #endif
    return RideFiles()
  }()

  override init() {
    super.init()
    reload()
    gps.delegate = self
    gps.activityType = .fitness
    gps.desiredAccuracy = kCLLocationAccuracyBest
    gps.distanceFilter = 4
    gps.pausesLocationUpdatesAutomatically = false
    gps.allowsBackgroundLocationUpdates = true
    gps.showsBackgroundLocationIndicator = true
  }

  func reload() {
    do { history = try files.history().filter { $0.id != meter?.ride.id } } catch {
      problem = "Couldn’t read your saved rides."
    }
  }

  func start(_ resort: Int) {
    switch gps.authorizationStatus {
    case .notDetermined:
      pending = resort
      gps.requestWhenInUseAuthorization()
    case .authorizedWhenInUse, .authorizedAlways:
      guard gps.accuracyAuthorization == .fullAccuracy else {
        problem = "Enable Precise Location for SlopeSense in Settings to record your ride."
        return
      }
      meter = RideMeter(ride: meter?.ride ?? Ride(resort: resort))
      accumulated = meter?.ride.seconds ?? 0
      resumed = Date()
      paused = false
      locating = true
      gps.startUpdatingLocation()
    default:
      problem = "Allow location while using SlopeSense in Settings to record a ride."
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard manager.authorizationStatus != .notDetermined else { return }
    if let pending {
      self.pending = nil
      start(pending)
    } else if meter != nil && !paused
      && (manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted
        || manager.accuracyAuthorization != .fullAccuracy)
    {
      pause()
      problem = "Ride paused. Check your location permissions in Settings."
    }
  }
  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    locating = true
    if (error as? CLError)?.code != .locationUnknown {
      pause()
      problem = "Location unavailable. Check Settings and resume when ready."
    }
  }
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard !paused, meter != nil else { return }
    for fix in locations where fix.timestamp >= resumed {
      if let point = meter?.record(fix, now: Date()) {
        locating = false
        points.append(point)
      }
    }
    if saved == 0 || points.count - saved >= 5 { checkpoint() }
  }
  func elapsed(_ now: Date) -> Double {
    paused ? accumulated : accumulated + max(0, now.timeIntervalSince(resumed))
  }
  @discardableResult func checkpoint() -> Bool {
    meter?.ride.seconds = elapsed(Date())
    guard let ride = meter?.ride, !points.isEmpty else { return true }
    do {
      try files.save(ride, points: Array(points.dropFirst(saved)))
      saved = points.count
      return true
    } catch {
      problem = "Couldn’t save the ride. Check available space and try finishing again."
      return false
    }
  }
  func pause() {
    guard !paused else { return }
    gps.stopUpdatingLocation()
    accumulated = elapsed(Date())
    paused = true
    checkpoint()
  }
  func finish() {
    pause()
    guard checkpoint() else { return }
    meter = nil
    points = []
    saved = 0
    accumulated = 0
    paused = false
    reload()
  }
  func delete(_ ride: Ride) {
    do {
      try files.delete(ride.id)
      reload()
    } catch { problem = "Couldn’t delete this ride." }
  }
}
