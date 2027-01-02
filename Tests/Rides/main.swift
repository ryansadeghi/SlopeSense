import CoreLocation
import Foundation

let start = Date()
var meter = RideMeter(ride: Ride(resort: 0, date: start))
func fix(_ t: Double, _ altitude: Double, accuracy: Double = 4, offset: Double = 0) -> TrackPoint? {
  let date = start.addingTimeInterval(t)
  let location = CLLocation(
    coordinate: .init(latitude: 49.39 + t * 0.00008 + offset, longitude: -123.2),
    altitude: altitude, horizontalAccuracy: accuracy, verticalAccuracy: 5,
    course: 0, speed: 9, timestamp: date)
  return meter.record(location, now: date)
}
let a = fix(0, 1200)!
precondition(a.gap)
precondition(fix(1, 1100, accuracy: 50) == nil)
precondition(fix(1, 1100, offset: 1) == nil)
let b = fix(2, 1195)!
precondition(!b.gap && meter.ride.runs == 0)
let c = fix(4, 1150)!
precondition(meter.ride.vertical == 50 && meter.ride.runs == 1)
_ = fix(6, 1154)
_ = fix(8, 1140)
_ = fix(10, 1200)
_ = fix(12, 1180)
precondition(meter.ride.vertical == 80 && meter.ride.runs == 2)
precondition(abs(meter.ride.peak - 32.4) < 0.01)
let distance = meter.ride.distance
precondition(fix(50, 900)!.gap && meter.ride.distance == distance && meter.ride.vertical == 80)
let files = RideFiles(
  root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
defer { try? FileManager.default.removeItem(at: files.root) }
let empty = try files.history()
precondition(empty.isEmpty)
try files.save(meter.ride, points: [a, b])
try files.save(meter.ride, points: [c])
let restored = try files.history()
let points = try files.route(meter.ride.id)
precondition(restored.count == 1 && restored[0].runs == 2 && points.count == 3)
try files.delete(meter.ride.id)
let deleted = try files.history()
precondition(
  deleted.isEmpty
    && !FileManager.default.fileExists(atPath: files.file(meter.ride.id, "track").path))
print("GPS, descent, gap and file checks passed")
