import Foundation

struct Resort {
  let name: String, lat: Double, lon: Double, alt: Int
  static let all = [
    Resort(name: "Cypress Mountain", lat: 49.39, lon: -123.20, alt: 1100),
    Resort(name: "Grouse Mountain", lat: 49.38, lon: -123.08, alt: 1120),
    Resort(name: "Mt Seymour", lat: 49.37, lon: -122.95, alt: 1100),
    Resort(name: "Whistler Blackcomb", lat: 50.09, lon: -122.95, alt: 1650),
  ]
  var url: URL {
    URL(
      string:
        "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&elevation=\(alt)&current=temperature_2m,weather_code&hourly=snowfall&past_days=7&forecast_days=1&timezone=America%2FVancouver"
    )!
  }
}
struct Report: Codable {
  var temp: Int, code: Int, days: [Double], snow: Double, labels: [String], date: Date
  var condition: (String, String) {
    switch code {
    case 0: return ("Clear", "sun.max")
    case 1, 2: return ("Partly cloudy", "cloud.sun")
    case 3: return ("Cloudy", "cloud")
    case 45, 48: return ("Fog", "cloud.fog")
    case 71...77, 85, 86: return ("Snowing", "snowflake")
    case 95...99: return ("Thunder", "cloud.bolt")
    default: return ("Rain", "cloud.rain")
    }
  }
  static func parse(_ data: Data) throws -> Report {
    struct Response: Decodable {
      struct Current: Decodable { let temperature_2m: Double, weather_code: Int, time: String }
      struct Hourly: Decodable { let snowfall: [Double?], time: [String] }
      let current: Current, hourly: Hourly
    }
    let r = try JSONDecoder().decode(Response.self, from: data)
    let h = r.hourly
    guard let end = h.time.lastIndex(where: { $0 <= r.current.time }), end >= 167,
      h.snowfall.count == h.time.count
    else { throw URLError(.cannotParseResponse) }
    let values = h.snowfall[(end - 167)...end].compactMap { $0 }
    guard values.count == 168 else { throw URLError(.badServerResponse) }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_CA")
    formatter.timeZone = TimeZone(identifier: "America/Vancouver")
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
    guard let date = formatter.date(from: r.current.time) else {
      throw URLError(.cannotParseResponse)
    }
    formatter.dateFormat = "EEE"
    var totals = [Double]()
    var labels = [String]()
    // Seven periods of 24 hours ending at the latest completed hour.
    for i in 0..<7 {
      let start = i * 24
      totals.append(values[start..<(start + 24)].reduce(0, +))
      labels.append(formatter.string(from: date.addingTimeInterval(Double(i - 6) * 86400)))
    }
    return Report(
      temp: Int(r.current.temperature_2m.rounded()), code: r.current.weather_code, days: totals,
      snow: totals.last!, labels: labels, date: date)
  }
  static let samples = (0..<4).map { i in
    Report(
      temp: [-3, -2, -4, -6][i], code: i == 3 ? 3 : 71, days: [4.5, 7, 2, 8, 5.5, 5, 10],
      snow: [8, 8, 12, 6][i], labels: ["Wed", "Thu", "Fri", "Sat", "Sun", "Mon", "Tue"],
      date: Date())
  }
}
struct Day: Codable, Identifiable {
  var id = UUID()
  var date: Date, resort: Int, runs: Int, vertical: Int
  static func season(_ date: Date) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Vancouver")!
    return calendar.component(.year, from: date)
      - (calendar.component(.month, from: date) < 7 ? 1 : 0)
  }
}
struct Camera {
  let name: String, path: String
  var url: URL {
    URL(
      string: path.hasPrefix("https")
        ? path : "https://camstreamer.com/embed/" + path + "?playsinline=1&mute=1")!
  }
  static let all = [
    Camera(name: "Eagle Express", path: "5e01894243e8115/S-54381"),
    Camera(name: "Lions Express", path: "Vf8AZVPtzF736tOXxigre1rnVW0GmuzWRx68mvgS"),
    Camera(name: "Sky Chair", path: "https://www.skaping.com/cypress-mountain/mount-strachan"),
    Camera(name: "Plaza", path: "eRzI4m4I7DVVaPqHWCVvlHERvHviYEmqOI3yXz3Q"),
    Camera(name: "Mid-Mountain", path: "T1H8pfEMeTU3MRL2eVrf9tbrNhIEpJ7XWX5hTkhi"),
    Camera(name: "Base Area", path: "32464c428262159/S-47477"),
    Camera(name: "Nordic", path: "640e2ad0d403ee0/S-47753"),
  ]
}
