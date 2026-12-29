import SwiftUI

@main
struct SlopeSenseApp: App {
    @AppStorage("testCount") private var count = 0
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 24) {
                Image(systemName: "mountain.2.fill").font(.system(size: 64)).foregroundStyle(.cyan)
                Text("SlopeSense").font(.largeTitle.bold())
                Text("Saved count: \(count)").font(.title2.monospacedDigit())
                Button("Increase count") { count += 1 }.buttonStyle(.borderedProminent)
                Text("Increase the count before a renewal. Check that it stays the same when you reopen the app.").foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.padding(32)
        }
    }
}
