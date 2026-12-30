import SwiftUI
import WebKit

// A single renderer for the dashboard, including the full-screen presentation.
// The last frame is keyed by URL, never by a row number shared across resorts.
@MainActor final class CameraSession: NSObject, ObservableObject, WKNavigationDelegate {
  private let frames = NSCache<NSURL, UIImage>()
  private(set) var browser: WKWebView?
  private var current: URL?
  private var retry: UUID?
  private var sampler: Task<Void, Never>?

  private var generation = 0
  private var navigation: WKNavigation?
  private var committed = false

  override init() {
    super.init()
    frames.countLimit = 22
    frames.totalCostLimit = 24 * 1024 * 1024
  }

  func show(_ camera: Camera, retry: UUID, in host: CameraHost) {
    let url = camera.url
    if current == url, self.retry == retry, let browser {
      if browser.superview !== host {
        host.attach(browser, poster: nil)
        if committed { host.reveal() }
      }
      return
    }
    let previous = current
    generation += 1
    let token = generation
    sampler?.cancel()
    let view = browser ?? makeBrowser()
    committed = false
    navigation = nil
    current = url
    self.retry = retry
    browser = view
    let poster = frames.object(forKey: url as NSURL)
    #if targetEnvironment(simulator)
      print("Camera opened", camera.name, "with preview", poster != nil)
    #endif
    host.attach(view, poster: poster)
    // Switch directly inside a ready YouTube player when both feeds have
    // public video IDs. Reload and provider changes always use a new document.
    if let previous, previous != url, previous.host == "www.youtube.com",
      url.host == "www.youtube.com",
      !view.isLoading
    {
      Task { [weak self] in
        guard self?.generation == token else { return }
        let result = try? await view.callAsyncJavaScript(
          """
          if (!window.switchCamera) return false;
          return window.switchCamera(id);
          """, arguments: ["id": url.lastPathComponent], in: nil, contentWorld: .page
        )
        guard let self, self.generation == token else { return }
        if result as? Bool == true {
          self.committed = true
          #if targetEnvironment(simulator)
            print("In-place camera switch confirmed", camera.name)
          #endif
        } else {
          self.load(url, in: view)
        }
      }
    } else {
      load(url, in: view)
    }

    sampler = Task { [weak self, weak view] in
      let start = CACurrentMediaTime()
      var revealed = false
      while !Task.isCancelled {
        let elapsed = CACurrentMediaTime() - start
        let delay: UInt64 = revealed ? 1_000_000_000 : (elapsed < 2 ? 80_000_000 : 200_000_000)
        do { try await Task.sleep(nanoseconds: delay) } catch { return }
        guard let view, let self, self.generation == token else { return }
        if !self.committed {
          if elapsed > 5 { (view.superview as? CameraHost)?.reveal() }
          continue
        }
        let playing = await view.requestMediaPlaybackState() == .playing
        guard self.generation == token else { return }
        let panorama = url.host == "www.skaping.com"
        if !revealed && (playing || (panorama && !view.isLoading) || elapsed >= 4) {
          (view.superview as? CameraHost)?.reveal()
          revealed = true
        }
        guard revealed, !view.isLoading, playing || panorama else { continue }
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = 160
        guard let image = try? await view.takeSnapshot(configuration: config),
          self.generation == token, let cg = image.cgImage, Self.hasPicture(cg)
        else { continue }
        #if targetEnvironment(simulator)
          if self.frames.object(forKey: url as NSURL) == nil {
            print("Captured preview for", camera.name)
          }
        #endif
        self.frames.setObject(image, forKey: url as NSURL, cost: cg.bytesPerRow * cg.height)
      }
    }
  }

  private func makeBrowser() -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.allowsInlineMediaPlayback = true
    config.allowsPictureInPictureMediaPlayback = false
    config.mediaTypesRequiringUserActionForPlayback = []
    let view = WKWebView(frame: .zero, configuration: config)
    view.scrollView.isScrollEnabled = false
    view.accessibilityIdentifier = "currentPlayer"
    view.isOpaque = false
    view.backgroundColor = .black
    view.navigationDelegate = self
    return view
  }

  private func load(_ url: URL, in view: WKWebView) {
    view.pauseAllMediaPlayback()
    view.stopLoading()
    let youtube = url.host == "www.youtube.com"
    let src = (url.absoluteString + (youtube ? "&enablejsapi=1" : "")).replacingOccurrences(
      of: "&", with: "&amp;")
    let api =
      youtube
      ? """
      <script>
        function onYouTubeIframeAPIReady() {
          new YT.Player('cam', {events: { onReady: ({target}) => {
            window.switchCamera = id => {
              target.mute();
              target.loadVideoById(id);
              // Do not reveal the previous stream during the handoff.
              return new Promise(resolve => {
                const start = performance.now();
                const timer = setInterval(() => {
                  const ready = target.getPlayerState() === YT.PlayerState.PLAYING
                    && target.getVideoUrl().includes(id);
                  if (ready || performance.now() - start > 4500) {
                    clearInterval(timer);
                    resolve(ready);
                  }
                }, 50);
              });
            };
          }}});
        }
      </script>
      <script async src="https://www.youtube.com/iframe_api"></script>
      """ : ""
    let html = """
      <meta name="viewport" content="width=device-width,initial-scale=1">
      <style>html,body{height:100%;margin:0;background:black}iframe{border:0;width:100%;height:100%}</style>
      <iframe id="cam" allow="autoplay; encrypted-media; fullscreen" allowfullscreen src="\(src)"></iframe>
      \(api)
      """
    navigation = view.loadHTMLString(
      html, baseURL: URL(string: "https://\(Bundle.main.bundleIdentifier!)/"))
  }

  func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
    guard navigation === self.navigation else { return }
    committed = true
  }

  // Some players return a black rectangle for hardware video. Keep an earlier
  // good frame instead of replacing it with a blank or a player control strip.
  static func hasPicture(_ image: CGImage) -> Bool {
    guard
      let center = image.cropping(
        to: CGRect(
          x: image.width / 5, y: image.height / 3,
          width: image.width * 3 / 5, height: image.height / 3))
    else { return false }
    var pixels = [UInt8](repeating: 0, count: 64)
    return pixels.withUnsafeMutableBytes { bytes in
      guard
        let context = CGContext(
          data: bytes.baseAddress, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 8,
          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)
      else { return false }
      context.draw(center, in: CGRect(x: 0, y: 0, width: 8, height: 8))
      return Int(bytes.max() ?? 0) - Int(bytes.min() ?? 0) > 5
    }
  }

  func stop() {
    generation += 1
    committed = false
    navigation = nil
    #if targetEnvironment(simulator)
      if browser != nil { print("Closed active camera") }
    #endif
    sampler?.cancel()
    sampler = nil
    browser?.pauseAllMediaPlayback()
    browser?.stopLoading()
    browser?.removeFromSuperview()
    browser?.loadHTMLString("", baseURL: nil)
    current = nil
  }
}

final class CameraHost: UIView {
  private let preview = UIImageView()
  private let spinner = UIActivityIndicatorView(style: .medium)
  private let caption = UILabel()
  func attach(_ view: WKWebView, poster: UIImage?) {
    reveal()
    view.frame = bounds
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    if view.superview !== self { addSubview(view) }
    preview.frame = bounds
    preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    preview.backgroundColor = .black
    preview.clipsToBounds = true
    preview.contentMode = .scaleAspectFill
    preview.image = poster
    addSubview(preview)
    caption.text = poster == nil ? "Connecting…" : "Last view · Connecting…"
    caption.textColor = .white
    caption.font = .preferredFont(forTextStyle: .caption1)
    let status = UIStackView(arrangedSubviews: [spinner, caption])
    status.spacing = 6
    status.alignment = .center
    status.isLayoutMarginsRelativeArrangement = true
    status.layoutMargins = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
    status.backgroundColor = UIColor.black.withAlphaComponent(0.68)
    status.layer.cornerRadius = 16
    status.translatesAutoresizingMaskIntoConstraints = false
    preview.addSubview(status)
    NSLayoutConstraint.activate([
      status.centerXAnchor.constraint(equalTo: preview.centerXAnchor),
      status.centerYAnchor.constraint(equalTo: preview.centerYAnchor),
    ])
    spinner.startAnimating()
  }
  func reveal() {
    guard preview.superview != nil else { return }
    spinner.stopAnimating()
    preview.removeFromSuperview()
    preview.subviews.forEach { $0.removeFromSuperview() }
    preview.image = nil
  }
}

struct Player: UIViewRepresentable {
  let camera: Camera
  let retry: UUID
  @EnvironmentObject var session: CameraSession
  func makeCoordinator() -> CameraSession { session }
  func makeUIView(context: Context) -> CameraHost { CameraHost() }
  func updateUIView(_ view: CameraHost, context: Context) {
    session.show(camera, retry: retry, in: view)
  }
  static func dismantleUIView(_ view: CameraHost, coordinator: CameraSession) {
    if coordinator.browser?.superview === view { coordinator.stop() }
  }
}
