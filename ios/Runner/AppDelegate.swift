import Flutter
import UIKit
import Photos
import WebKit

// Rendering stays on the library's serial PDF queue. Work in displayed page
// coordinates so CropBox offsets and /Rotate are applied exactly once.
private enum LocalPDFRenderer {
  static func image(of page: CGPDFPage, thumbnail: Bool) -> CGImage? {
    let box = page.getBoxRect(.cropBox).intersection(page.getBoxRect(.mediaBox))
    guard !box.isNull, box.width.isFinite, box.height.isFinite,
          box.width > 0, box.height > 0 else { return nil }
    let rotated = page.rotationAngle % 180 != 0
    let width = rotated ? box.height : box.width
    let height = rotated ? box.width : box.height
    let scale = 600 / max(width, height)
    guard scale.isFinite, scale > 0 else { return nil }
    let bounds = CGRect(x: 0, y: 0, width: max(1, (width * scale).rounded()),
                        height: max(1, (height * scale).rounded()))
    let transform = page.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true)
    let visible = scanBounds(page, bounds: bounds, transform: transform) ?? bounds
    let zoom = (thumbnail ? CGFloat(600) : 2400) / max(visible.width, visible.height)
    let pixelWidth = max(1, Int((visible.width * zoom).rounded()))
    let pixelHeight = max(1, Int((visible.height * zoom).rounded()))
    guard let context = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: CGFloat(context.width), height: CGFloat(context.height)))
    // Redraw the PDF itself at reader resolution, never stretch the probe.
    context.scaleBy(x: zoom, y: zoom)
    context.translateBy(x: -visible.minX, y: -visible.minY)
    context.concatenate(transform)
    context.drawPDFPage(page)
    return context.makeImage()
  }

  // Some scans occupy only the middle third of a much larger white sheet.
  // Bound the probe to 600 pixels and keep ordinary pages and sparse titles intact.
  private static func scanBounds(_ page: CGPDFPage, bounds: CGRect,
                                 transform: CGAffineTransform) -> CGRect? {
    let width = Int(bounds.width), height = Int(bounds.height)
    guard let probe = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                                bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
    probe.setFillColor(gray: 1, alpha: 1)
    probe.fill(bounds)
    probe.concatenate(transform)
    probe.drawPDFPage(page)
    guard let pixels = probe.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
    var left = width, right = -1, top = height, bottom = -1
    var ink = 0
    withExtendedLifetime(probe) {
      for y in 0..<height {
        let row = pixels.advanced(by: y * probe.bytesPerRow)
        for x in 0..<width where row[x] < 248 {
          left = min(left, x)
          right = max(right, x)
          top = min(top, y)
          bottom = y
          ink += 1
        }
      }
    }
    guard ink > width * height / 500 else { return nil }
    // Bitmap rows start at the top, while PDF drawing starts at the bottom.
    let content = CGRect(x: CGFloat(left), y: CGFloat(height - 1 - bottom),
                         width: CGFloat(right - left + 1), height: CGFloat(bottom - top + 1))
    guard content.width >= bounds.width * 0.15, content.width <= bounds.width * 0.65,
          content.height >= bounds.height * 0.15, content.height <= bounds.height * 0.65 else { return nil }
    let padding = max(3, content.width * 0.035)
    return content.insetBy(dx: -padding, dy: -padding).intersection(bounds)
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate {

  private func systemColors(_ style: UIUserInterfaceStyle) -> [String: Int] {
    let traits = UITraitCollection(traitsFrom: [UIScreen.main.traitCollection, UITraitCollection(userInterfaceStyle: style)])
    let values: [String: UIColor] = [
      "ios-blue": .systemBlue, "ios-indigo": .systemIndigo, "ios-purple": .systemPurple,
      "ios-pink": .systemPink, "ios-red": .systemRed, "ios-orange": .systemOrange,
      "ios-yellow": .systemYellow, "ios-green": .systemGreen, "ios-teal": .systemTeal,
      "background": .systemGroupedBackground, "surface": .secondarySystemGroupedBackground,
      "tertiarySurface": .tertiarySystemGroupedBackground, "label": .label,
      "secondaryLabel": .secondaryLabel, "separator": .separator,
      "opaqueSeparator": .opaqueSeparator, "fill": .tertiarySystemFill,
    ]
    return values.mapValues { color in
      let resolved = color.resolvedColor(with: traits)
      var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
      resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
      func byte(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
      return (byte(alpha) << 24) | (byte(red) << 16) | (byte(green) << 8) | byte(blue)
    }
  }

  private enum LauncherIcon: String, CaseIterable {
    case iris, blue, rose, orange, teal, green

    var assetName: String? {
      self == .iris ? nil : "AppIcon" + rawValue.capitalized
    }

    static func selected(assetName: String?) -> LauncherIcon {
      allCases.first { $0.assetName == assetName } ?? .iris
    }
  }

  private var isChangingLauncherIcon = false
  private var paletteChannel: FlutterMethodChannel?
  private var webSessionChannel: FlutterMethodChannel?
  private var cachedWebUserAgent: String?
  private var uaProbeWebView: WKWebView?
  private var readerImages: ReaderImageChannel?
  private var readerPanel: AppleReaderPanelChannel?
  private var copyImages: CopyImageChannel?

  private let pdfQueue = DispatchQueue(label: "litetale.local-pdf", qos: .userInitiated)

  // Resolve only temporary import probes or publications inside our own library.
  private static func pdfPage(root: String, file: String, page: Int?) -> [String: Any]? {
    guard file.range(of: #"^(?:\.probe_[a-zA-Z0-9_-]+|[a-f0-9]{64}/publication\.epub)$"#,
                     options: .regularExpression) != nil else { return nil }
    let folder = URL(fileURLWithPath: root, isDirectory: true)
      .resolvingSymlinksInPath().appendingPathComponent("local_epub", isDirectory: true)
    let url = folder.appendingPathComponent(file)
    guard url.resolvingSymlinksInPath().path == url.path,
          let document = CGPDFDocument(url as CFURL), !document.isEncrypted,
          (1...10000).contains(document.numberOfPages),
          (0..<document.numberOfPages).contains(page ?? 0),
          let sheet = document.page(at: (page ?? 0) + 1) else { return nil }
    guard let image = LocalPDFRenderer.image(of: sheet, thumbnail: page == nil),
          let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.92) else { return nil }
    return ["count": document.numberOfPages, "image": FlutterStandardTypedData(bytes: data)]
  }

  private var readerSpeech: ReaderSpeechChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    let documentsPath = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true)[0]
    let applicationSupportsPath = NSSearchPathForDirectoriesInDomains(.applicationSupportDirectory, .userDomainMask, true)[0]
    let controller = self.window!.rootViewController as! FlutterViewController
    let palette = FlutterMethodChannel(name: "litetale/apple_palette", binaryMessenger: controller.binaryMessenger)
    palette.setMethodCallHandler { [weak self] call, result in
      guard call.method == "colors", let self else { result(FlutterMethodNotImplemented); return }
      result(["light": self.systemColors(.light), "dark": self.systemColors(.dark)])
    }
    paletteChannel = palette
    readerImages = ReaderImageChannel(parent: controller, messenger: controller.binaryMessenger)
    readerPanel = AppleReaderPanelChannel(parent: controller, messenger: controller.binaryMessenger)
    copyImages = CopyImageChannel(messenger: controller.binaryMessenger)
    readerSpeech = ReaderSpeechChannel(messenger: controller.binaryMessenger)
    AppleThemeReveal.shared.install(messenger: controller.binaryMessenger, window: { [weak self] in self?.window })

    let channel = FlutterMethodChannel(name: "methods", binaryMessenger: controller.binaryMessenger)
    channel.setMethodCallHandler { (call, result) in
            if call.method == "localPdf", let args = call.arguments as? [String: Any],
               let file = args["file"] as? String {
                let page = args["page"] as? Int
                self.pdfQueue.async {
                    let payload = autoreleasepool {
                        AppDelegate.pdfPage(root: applicationSupportsPath, file: file, page: page)
                    }
                    DispatchQueue.main.async {
                        if let payload = payload {
                            result(payload)
                        } else {
                            result(FlutterError(code: "PDF", message: "Cannot read local PDF", details: nil))
                        }
                    }
                }
            } else if call.method == "dataRoot" {
                result(applicationSupportsPath)
            } else if call.method == "documentRoot" {
               result(documentsPath)
            } else if call.method == "iosSystemVersion" {
                result(UIDevice.current.systemVersion)
            } else if call.method == "testSourceDocumentPicker" {
                #if targetEnvironment(simulator)
                // Simulator acceptance drives the real file_selector picker;
                // this bridge is absent from the device IPA.
                guard let picker = controller.presentedViewController as? UIDocumentPickerViewController else {
                    result(false)
                    return
                }
                let args = call.arguments as? [String: Any]
                if let path = args?["selectPath"] as? String {
                    let url = URL(fileURLWithPath: path).standardizedFileURL
                    let root = URL(fileURLWithPath: applicationSupportsPath).standardizedFileURL.path + "/"
                    guard url.path.hasPrefix(root), FileManager.default.fileExists(atPath: url.path) else {
                        result(FlutterError(code: "invalid_fixture", message: "Expected an app-owned source fixture", details: nil))
                        return
                    }
                    picker.delegate?.documentPicker?(picker, didPickDocumentsAt: [url])
                    picker.dismiss(animated: true)
                } else if args?["cancel"] as? Bool == true {
                    picker.delegate?.documentPickerWasCancelled?(picker)
                    picker.dismiss(animated: true)
                }
                result(true)
                #else
                result(FlutterMethodNotImplemented)
                #endif
            } else if call.method == "getKeepScreenOn" {
                result(application.isIdleTimerDisabled)
            }
            else if call.method == "setKeepScreenOn" {
                if let args = call.arguments as? Bool {
                    DispatchQueue.main.async { () -> Void in
                        application.isIdleTimerDisabled = args
                    }
                }
                result(nil as Any?)
            } else {
                result(FlutterMethodNotImplemented)
            }
    }

    let iconChannel = FlutterMethodChannel(
      name: "litetale/launcher_icon", binaryMessenger: controller.binaryMessenger
    )
    iconChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "unavailable", message: "Application is unavailable", details: nil))
        return
      }
      self.handleLauncherIcon(call, result: result)
    }

    let webSession = FlutterMethodChannel(
      name: "litetale/web_session", binaryMessenger: controller.binaryMessenger
    )
    self.webSessionChannel = webSession
    webSession.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      self.handleWebSession(call, result: result)
    }

    if let registrar = registrar(forPlugin: "LiteTaleAppleGlass") {
      registrar.register(
        AppleReaderSettingsFactory(messenger: controller.binaryMessenger, parent: controller),
        withId: "litetale/reader_settings")
      registrar.register(
        AppleGlassFactory(messenger: controller.binaryMessenger, parent: controller),
        withId: "litetale/apple_glass"
      )
    }
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func resolveWebUserAgent(provided: String?, completion: @escaping (String?) -> Void) {
    let trimmed = provided?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !trimmed.isEmpty {
      cachedWebUserAgent = trimmed
      completion(trimmed)
      return
    }
    if let cached = cachedWebUserAgent, !cached.isEmpty {
      completion(cached)
      return
    }
    DispatchQueue.main.async { [weak self] in
      guard let self else {
        completion(nil)
        return
      }
      let probe = self.uaProbeWebView ?? WKWebView(frame: .zero)
      self.uaProbeWebView = probe
      probe.evaluateJavaScript("navigator.userAgent") { [weak self] value, _ in
        let agent = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !agent.isEmpty {
          self?.cachedWebUserAgent = agent
          completion(agent)
        } else {
          completion(nil)
        }
      }
    }
  }

  private static func cookieDomainMatches(requestHost: String, cookieDomain: String) -> Bool {
    let normalized = cookieDomain.lowercased().drop(while: { $0 == "." })
    if normalized.isEmpty { return false }
    let domain = String(normalized)
    return requestHost == domain || requestHost.hasSuffix(".\(domain)")
  }

  private func handleWebSession(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "flushCookies":
      result(nil)
    case "captureScopedSession":
      guard let args = call.arguments as? [String: Any],
            let rawOrigins = args["origins"] as? [String] else {
        result(FlutterError(code: "web_session_scope_denied", message: "缺少合法的来源域参数。", details: nil))
        return
      }
      var approved: [(originKey: String, scheme: String, host: String)] = []
      var seen = Set<String>()
      for entry in rawOrigins {
        guard let url = URL(string: entry),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host?.lowercased(),
              !host.isEmpty,
              url.user == nil,
              url.password == nil else {
          continue
        }
        let port = url.port
        let portSuffix: String
        if let port, !((scheme == "http" && port == 80) || (scheme == "https" && port == 443)) {
          portSuffix = ":\(port)"
        } else {
          portSuffix = ""
        }
        let originKey = "\(scheme)://\(host)\(portSuffix)"
        if seen.insert(originKey).inserted {
          approved.append((originKey: originKey, scheme: scheme, host: host))
        }
      }
      if approved.isEmpty {
        result(FlutterError(code: "web_session_scope_denied", message: "缺少合法的来源域，已拒绝读取会话。", details: nil))
        return
      }
      let providedUa = args["userAgent"] as? String
      resolveWebUserAgent(provided: providedUa) { agent in
        guard let agent, !agent.isEmpty else {
          result(FlutterError(code: "web_session_unavailable", message: "无法获取浏览器 User-Agent。", details: nil))
          return
        }
        DispatchQueue.main.async {
          let now = Date()
          WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            var cookiesByOrigin: [String: [[String: Any]]] = [:]
            for item in approved {
              var matched: [[String: Any]] = []
              for cookie in cookies {
                if cookie.isSecure && item.scheme != "https" { continue }
                if let exp = cookie.expiresDate, exp <= now { continue }
                if !AppDelegate.cookieDomainMatches(requestHost: item.host, cookieDomain: cookie.domain) {
                  continue
                }
                var dict: [String: Any] = [
                  "name": cookie.name,
                  "value": cookie.value,
                  "domain": cookie.domain,
                  "path": cookie.path,
                  "secure": cookie.isSecure,
                  "httpOnly": cookie.isHTTPOnly,
                ]
                if let exp = cookie.expiresDate {
                  dict["expiresAt"] = exp.timeIntervalSince1970
                }
                matched.append(dict)
              }
              cookiesByOrigin[item.originKey] = matched
            }
            result([
              "userAgent": agent,
              "cookiesByOrigin": cookiesByOrigin,
            ])
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleLauncherIcon(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let application = UIApplication.shared
    switch call.method {
    case "getIcon":
      result(LauncherIcon.selected(assetName: application.alternateIconName).rawValue)
    case "setIcon":
      guard let name = call.arguments as? String, let icon = LauncherIcon(rawValue: name) else {
        result(FlutterError(code: "invalid_icon", message: "Unknown launcher icon", details: nil))
        return
      }
      if application.alternateIconName == icon.assetName {
        result(icon.rawValue)
        return
      }
      guard application.supportsAlternateIcons, !isChangingLauncherIcon else {
        result(FlutterError(code: "icon_unavailable", message: "Icon change is unavailable", details: nil))
        return
      }
      isChangingLauncherIcon = true
      application.setAlternateIconName(icon.assetName) { [weak self] error in
        DispatchQueue.main.async {
          self?.isChangingLauncherIcon = false
          if let error {
            result(FlutterError(code: "icon_change_failed", message: error.localizedDescription, details: nil))
          } else {
            result(icon.rawValue)
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

}

/// Public COPY images and reader JSON stay separate from account sessions.
private final class CopyImageChannel {
  private let channel: FlutterMethodChannel
  private var downloads: [Int: CopyImageDownload] = [:]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "litetale/copy_images", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(FlutterMethodNotImplemented) }
      switch call.method {
      case "cancel":
        if let id = call.arguments as? Int { self.downloads[id]?.cancel() }
        result(nil)
      case "get", "reader":
        self.get(call.arguments, reader: call.method == "reader", result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func get(_ arguments: Any?, reader: Bool, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let id = args["id"] as? Int, downloads[id] == nil,
          let rawURL = args["url"] as? String, let url = URL(string: rawURL),
          let scheme = url.scheme, ["http", "https"].contains(scheme),
          url.host != nil, url.user == nil, url.password == nil,
          let headers = args["headers"] as? [String: String],
          let maxBytes = args["maxBytes"] as? Int, (1...20 * 1024 * 1024).contains(maxBytes),
          let timeoutMs = args["timeoutMs"] as? Int, (1...60_000).contains(timeoutMs) else {
      result(FlutterError(code: "invalid_request", message: nil, details: nil))
      return
    }
    var request = URLRequest(url: url, timeoutInterval: Double(timeoutMs) / 1000)
    var allowedHeaders: Set<String> = ["accept", "referer", "user-agent"]
    if reader {
      guard scheme == "https", let host = url.host,
            ["api.copy4000.com", "mapi.hotmangasg.com", "mapi.hotmangasd.com",
             "mapi.hotmangasf.com"].contains(host) else {
        result(FlutterError(code: "invalid_request", message: nil, details: nil))
        return
      }
      allowedHeaders.formUnion(["platform", "version", "webp", "x-requested-with"])
      if host == "api.copy4000.com" {
        // COPY returns 200 with null results if the guest scheme is absent.
        // Only the constant scheme is allowed, never a caller-supplied token.
        request.setValue("Token", forHTTPHeaderField: "Authorization")
        allowedHeaders.formUnion(["source", "versioncode", "region", "device", "deviceinfo",
          "pseudoid", "umstring", "content-type", "dt", "x-auth-timestamp", "x-auth-signature"])
      }
    }
    for (name, value) in headers where allowedHeaders.contains(name.lowercased()) {
      request.setValue(value, forHTTPHeaderField: name)
    }
    let download = CopyImageDownload(maxBytes: maxBytes, followRedirects: !reader) { [weak self] response in
      self?.downloads.removeValue(forKey: id)
      result(response)
    }
    downloads[id] = download
    download.start(request)
  }
}

// Flutter invokes the channel on the main thread. URLSession delivers all
// delegate callbacks on the same queue, including cancellation completion.
private final class CopyImageDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  private let maxBytes: Int
  private let complete: FlutterResult
  private var session: URLSession?
  private var bytes = Data()

  private let followRedirects: Bool

  init(maxBytes: Int, followRedirects: Bool, complete: @escaping FlutterResult) {
    self.followRedirects = followRedirects
    self.maxBytes = maxBytes
    self.complete = complete
  }

  func start(_ request: URLRequest) {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpShouldSetCookies = false
    configuration.httpCookieStorage = nil
    configuration.urlCredentialStorage = nil
    configuration.urlCache = nil
    configuration.timeoutIntervalForResource = request.timeoutInterval
    let session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
    self.session = session
    session.dataTask(with: request).resume()
  }

  func cancel() {
    finish(FlutterError(code: "cancelled", message: nil, details: nil))
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(followRedirects ? request : nil)
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    guard response.expectedContentLength <= Int64(maxBytes) else {
      completionHandler(.cancel)
      finish(FlutterError(code: "response_size", message: nil, details: nil))
      return
    }
    completionHandler(.allow)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    guard self.session != nil else { return }
    guard data.count <= maxBytes - bytes.count else {
      finish(FlutterError(code: "response_size", message: nil, details: nil))
      return
    }
    bytes.append(data)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard error == nil, let response = task.response as? HTTPURLResponse else {
      finish(FlutterError(code: "image_network", message: nil, details: (error as NSError?)?.code))
      return
    }
    var headers: [String: String] = [:]
    for (name, value) in response.allHeaderFields {
      if let name = name as? String { headers[name.lowercased()] = String(describing: value) }
    }
    finish([
      "statusCode": response.statusCode,
      "url": response.url?.absoluteString ?? "",
      "headers": headers,
      "bytes": FlutterStandardTypedData(bytes: bytes),
    ])
  }

  private func finish(_ result: Any) {
    guard let session else { return }
    self.session = nil
    session.invalidateAndCancel()
    complete(result)
  }
}

private final class ReaderImageChannel: NSObject {
  private let channel: FlutterMethodChannel
  private weak var parent: UIViewController?
  private var pending: FlutterResult?

  init(parent: UIViewController, messenger: FlutterBinaryMessenger) {
    self.parent = parent
    channel = FlutterMethodChannel(name: "litetale/reader_images", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(FlutterError(code: "unavailable", message: "图片窗口已关闭", details: nil)); return }
      self.handle(call, result: result)
    }
  }
  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "save" || call.method == "export" else { result(FlutterMethodNotImplemented); return }
    guard pending == nil else { result(FlutterError(code: "image_busy", message: "请先完成当前保存", details: nil)); return }
    guard let args = call.arguments as? [String: Any], let typed = args["bytes"] as? FlutterStandardTypedData,
          !typed.data.isEmpty, typed.data.count <= 20 * 1024 * 1024,
          let name = args["name"] as? String, !name.isEmpty, name.count <= 150,
          !name.contains("/"), !name.contains("\\"),
          let mime = args["mime"] as? String,
          ["image/png", "image/jpeg", "image/gif", "image/webp", "image/bmp", "image/avif"].contains(mime) else {
      result(FlutterError(code: "invalid_image", message: "图片数据无效", details: nil)); return
    }
    pending = result
    if call.method == "export" { export(typed.data, name: name); return }
    guard #available(iOS 14, *) else { finishError("当前系统请使用导出原图"); return }
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
      DispatchQueue.main.async {
        guard let self else { return }
        guard status == .authorized || status == .limited else { self.finishError("未获得添加照片的权限，请使用导出原图"); return }
        PHPhotoLibrary.shared().performChanges({
          let options = PHAssetResourceCreationOptions()
          options.originalFilename = name
          PHAssetCreationRequest.forAsset().addResource(with: .photo, data: typed.data, options: options)
        }) { [weak self] success, _ in
          DispatchQueue.main.async {
            guard let self else { return }
            if success { self.finish("saved") } else { self.finishError("未能保存到相册，请使用导出原图") }
          }
        }
      }
    }
  }
  private func export(_ data: Data, name: String) {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("reader-image-" + UUID().uuidString, isDirectory: true)
    let url = directory.appendingPathComponent(name)
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      do {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        DispatchQueue.main.async {
          guard let self else { return }
          guard let parent = self.parent, parent.presentedViewController == nil else {
            self.removeTemporary(url, directory: directory); self.finishError("请关闭当前系统窗口后重试"); return
          }
          let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
          if let popover = sheet.popoverPresentationController {
            popover.sourceView = parent.view
            popover.sourceRect = CGRect(x: parent.view.bounds.midX, y: parent.view.bounds.maxY - 80, width: 1, height: 1)
            popover.permittedArrowDirections = []
          }
          sheet.completionWithItemsHandler = { [weak self] _, completed, _, error in
            DispatchQueue.main.async {
              guard let self else { return }
              self.removeTemporary(url, directory: directory)
              if error != nil { self.finishError("图片导出失败") }
              else { self.finish(completed ? "exported" : "cancelled") }
            }
          }
          parent.present(sheet, animated: true)
        }
      } catch {
        DispatchQueue.main.async { self?.removeTemporary(url, directory: directory); self?.finishError("无法准备图片文件") }
      }
    }
  }
  private func removeTemporary(_ file: URL, directory: URL) {
    // Only this operation's one temporary file and now-empty directory.
    DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: file); try? FileManager.default.removeItem(at: directory) }
  }
  private func finish(_ status: String) { let result = pending; pending = nil; result?(status) }
  private func finishError(_ message: String) { let result = pending; pending = nil; result?(FlutterError(code: "image_save", message: message, details: nil)) }
}
