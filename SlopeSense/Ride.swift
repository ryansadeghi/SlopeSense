import CoreLocation
import Foundation

struct TrackPoint: Codable {
  let lat, lon: Double
  let gap: Bool
  var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

struct Ride: Identifiable, Codable {
  var id = UUID()
  let resort: Int
  var date = Date()
  var seconds = 0.0, distance = 0.0, vertical = 0.0, peak = 0.0
  var runs = 0
  var day: Day { Day(id: id, date: date, resort: resort, runs: runs, vertical: Int(vertical)) }
}

struct RideMeter {
  var ride: Ride
  private(set) var speed = 0.0
  func liveSpeed(at now: Date) -> Double {
    guard let last, now.timeIntervalSince(last.timestamp) < 8 else { return 0 }
    return speed
  }
  private var last: CLLocation?
  private var high: Double?, low: Double?
  private var descending = false

  init(ride: Ride) { self.ride = ride }

  mutating func record(_ fix: CLLocation, now: Date) -> TrackPoint? {
    guard fix.horizontalAccuracy > 0, fix.horizontalAccuracy <= 25,
      CLLocationCoordinate2DIsValid(fix.coordinate),
      abs(now.timeIntervalSince(fix.timestamp)) <= 15,
      fix.timestamp >= ride.date
    else { return nil }
    let elapsed = last.map { fix.timestamp.timeIntervalSince($0.timestamp) } ?? 0
    let gap = last == nil || elapsed > 25
    if let last, !gap {
      let meters = fix.distance(from: last)
      guard elapsed > 0, meters / elapsed < 55 else { return nil }
      let measured = fix.speed >= 0 && fix.speedAccuracy <= 5 ? fix.speed : meters / elapsed
      speed = measured >= 0.8 && measured < 55 ? measured * 3.6 : 0
      if speed == 0 && meters < max(6, fix.horizontalAccuracy) { return nil }
      ride.distance += meters
      ride.peak = max(ride.peak, speed)
    } else {
      high = nil
      low = nil
      descending = false
      speed = 0
    }
    last = fix
    if fix.verticalAccuracy > 0 && fix.verticalAccuracy <= 15 { elevation(fix.altitude) }
    return TrackPoint(lat: fix.coordinate.latitude, lon: fix.coordinate.longitude, gap: gap)
  }

  // Use separate descent and ascent thresholds to avoid counting GPS noise as runs.
  private mutating func elevation(_ altitude: Double) {
    if descending {
      let bottom = low ?? altitude
      if altitude < bottom {
        ride.vertical += bottom - altitude
        low = altitude
      } else if altitude - bottom >= 20 {
        descending = false
        high = altitude
      }
    } else {
      let top = max(high ?? altitude, altitude)
      high = top
      if top - altitude >= 12 {
        ride.vertical += top - altitude
        ride.runs += 1
        low = altitude
        descending = true
      }
    }
  }
}

// Append only new coordinates. History needs just the small summary files.
struct RideFiles {
  let root: URL
  init(root: URL = URL.applicationSupportDirectory.appending(path: "Rides")) {
    self.root = root
  }
  func file(_ id: UUID, _ suffix: String) -> URL {
    root.appending(path: id.uuidString + "." + suffix)
  }
  func history() throws -> [Ride] {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "ride" }
      .map { try JSONDecoder().decode(Ride.self, from: Data(contentsOf: $0)) }
      .sorted { $0.date > $1.date }
  }
  func save(_ ride: Ride, points: [TrackPoint]) throws {
    let url = file(ride.id, "track")
    let previousSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    do {
      try writeCheckpoint(ride, points: points)
    } catch {
      // Preserve the last checkpoint if a partial write fills the disk.
      if !points.isEmpty, let handle = try? FileHandle(forWritingTo: url) {
        try? handle.truncate(atOffset: UInt64(previousSize))
        try? handle.close()
      }
      throw error
    }
  }
  private func writeCheckpoint(_ ride: Ride, points: [TrackPoint]) throws {
    let url = file(ride.id, "track")
    let encoder = JSONEncoder()
    if !points.isEmpty {
      var chunk = try encoder.encode(points)
      chunk.append(10)
      if FileManager.default.fileExists(atPath: url.path) {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: chunk)
      } else {
        try chunk.write(to: url, options: .completeFileProtectionUntilFirstUserAuthentication)
      }
    }
    try encoder.encode(ride).write(
      to: file(ride.id, "ride"),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }
  func route(_ id: UUID) throws -> [TrackPoint] {
    try Data(contentsOf: file(id, "track")).split(separator: 10).flatMap {
      try JSONDecoder().decode([TrackPoint].self, from: $0)
    }
  }
  func delete(_ id: UUID) throws {
    for suffix in ["track", "ride"] {
      let url = file(id, suffix)
      if FileManager.default.fileExists(atPath: url.path) {
        try FileManager.default.removeItem(at: url)
      }
    }
  }
}
