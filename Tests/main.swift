import Foundation

let time = (1...8).flatMap { day in (0..<24).map { String(format: "2026-01-%02dT%02d:00", day, $0) }
}
func fixture(_ n: Int) throws -> Data {
  let current: [String: Any] = ["time": time[167], "temperature_2m": -2.7, "weather_code": 73]
  let hourly: [String: Any] = ["time": time, "snowfall": (0..<n).map { $0 > 167 ? 50.0 : 0.25 }]
  return try JSONSerialization.data(withJSONObject: ["current": current, "hourly": hourly])
}
let r = try Report.parse(fixture(192))
precondition(r.temp == -3 && r.condition.0 == "Snowing")
precondition(r.days == Array(repeating: 6.0, count: 7) && r.snow == 6)
precondition(r.labels.count == 7 && r.labels.last == "Wed")
precondition((try? Report.parse(fixture(120))) == nil)
let directories = Resort.all.map(\.feeds)
precondition(directories.map { $0.cameras.count } == [7, 5, 2, 8])
precondition(Set(directories.map(\.key)).count == 4)
let urls = directories.flatMap { $0.cameras.map(\.url) }
precondition(Set(urls).count == 22 && urls.allSatisfy { $0.scheme == "https" })
let df = ISO8601DateFormatter()
precondition(Day.season(df.date(from: "2026-07-01T06:59:00Z")!) == 2025)
precondition(Day.season(df.date(from: "2026-07-01T07:00:00Z")!) == 2026)
let saved = try JSONEncoder().encode([Day(date: Date(), resort: 0, runs: 8, vertical: 2700)])
let loaded = try JSONDecoder().decode([Day].self, from: saved)
precondition(loaded.first?.vertical == 2700)
print("Weather, camera and ski log checks passed")
for tab in 0...2 {
  precondition(PageDrag.destination(tab: tab, delta: 0.1, projected: 0.11) == tab)
  for direction: CGFloat in [-1, 1] {
    let next = min(2, max(0, tab + Int(direction)))
    precondition(
      PageDrag.destination(tab: tab, delta: 0.08 * direction, projected: direction) == next)
    precondition(
      PageDrag.destination(tab: tab, delta: 0.65 * direction, projected: direction) == next)
    let offset = PageDrag.travel(tab: tab, delta: direction * 0.5, reduced: false)
    if next == tab {
      precondition(offset * direction > 0 && abs(offset) < 0.16)
      precondition(PageDrag.travel(tab: tab, delta: direction, reduced: true) == 0)
    } else {
      precondition(offset == direction * 0.5)
    }
  }
}
print("Paging checks passed")
