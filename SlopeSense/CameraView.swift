import SwiftUI
import WebKit

struct Player: UIViewRepresentable {
  let camera: Camera
  func makeUIView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.allowsInlineMediaPlayback = true
    config.mediaTypesRequiringUserActionForPlayback = []
    let view = WKWebView(frame: .zero, configuration: config)
    view.scrollView.isScrollEnabled = false
    view.isOpaque = false
    view.backgroundColor = .black
    let source = camera.url.absoluteString.replacingOccurrences(of: "&", with: "&amp;")
    let html = """
      <meta name="viewport" content="width=device-width,initial-scale=1">
      <style>html,body{height:100%}body{margin:0;background:black}iframe{border:0;width:100%;height:100%}</style>
      <iframe allow="autoplay; encrypted-media; fullscreen; picture-in-picture" allowfullscreen src="\(source)"></iframe>
      """
    view.loadHTMLString(html, baseURL: URL(string: "https://\(Bundle.main.bundleIdentifier!)/"))
    return view
  }
  func updateUIView(_ view: WKWebView, context: Context) {}
}
struct CameraView: View {
  let resort: Resort
  @AppStorage private var saved: Int
  var cameras: [Camera] { resort.feeds.cameras }
  var index: Int { cameras.indices.contains(saved) ? saved : 0 }
  init(resort: Resort, demo: Bool) {
    self.resort = resort
    self.demo = demo && resort.feeds.key == CameraDirectory.cypress.key
    _saved = AppStorage(wrappedValue: 0, resort.feeds.key)
  }
  @State var expanded = false
  @State var retry = UUID()
  let demo: Bool
  var chooser: some View {
    Menu {
      Picker("Camera", selection: Binding(get: { index }, set: { saved = $0 })) {
        ForEach(cameras.indices, id: \.self) { i in Text(cameras[i].name).tag(i) }
      }
      Button("Reload camera") { retry = UUID() }
      Link("\(resort.name) webcams", destination: resort.feeds.page)
    } label: {
      HStack(spacing: 5) {
        Text(cameras[index].name).lineLimit(1).minimumScaleFactor(0.75)
        Image(systemName: "chevron.down")
      }.font(.subheadline.weight(.medium)).foregroundStyle(.white)
        .padding(.horizontal, 12).frame(minHeight: 31).alpineGlass().frame(minHeight: 44)
        .contentShape(Rectangle())
    }.accessibilityIdentifier("cameraMenu")
  }
  var player: some View { Player(camera: cameras[index]).id("\(index)\(retry)") }
  var body: some View {
    Color.black.aspectRatio(1.61, contentMode: .fit).overlay {
      GeometryReader { g in
        if demo && index == 0 {
          // Display only the supplied poster region in the design preview.
          if let path = Bundle.main.path(forResource: "Reference", ofType: "png"),
            let poster = UIImage(contentsOfFile: path)
          {
            Image(uiImage: poster).renderingMode(.original).resizable()
              .frame(width: g.size.width * 899 / 535, height: g.size.height * 1750 / 333)
              .offset(x: -g.size.width * 114 / 535, y: -g.size.height * 514 / 333)
              .accessibilityHidden(true)
          }
        } else if !expanded {
          player
        }
        VStack {
          HStack {
            HStack(spacing: 5) {
              Circle().fill(Color(red: 1, green: 0.46, blue: 0.42)).frame(width: 8, height: 8)
              Text(demo && index == 0 ? "PREVIEW" : "CAM").font(.caption.bold())
            }.padding(.horizontal, 9).padding(.vertical, 5).alpineGlass(.badge).padding(4)
              .allowsHitTesting(false)
            Spacer()
          }
          Spacer()
          HStack {
            chooser
            Spacer()
            Button {
              expanded = true
            } label: {
              Image(systemName: "arrow.down.left.and.arrow.up.right").font(.headline).frame(
                width: 36, height: 36
              ).alpineGlass()
                .frame(width: 44, height: 44).contentShape(
                  Rectangle())
            }.accessibilityLabel("Expand camera")
          }
        }.padding(7)
      }
    }.clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
      .fullScreenCover(isPresented: $expanded) {
        VStack {
          HStack {
            chooser
            Spacer()
            Button("Done") { expanded = false }
          }.padding(.horizontal)
          player
          Link(
            "Open \(resort.name) webcams",
            destination: resort.feeds.page
          ).padding(8)
        }.background(Color.black)
      }
  }
}
