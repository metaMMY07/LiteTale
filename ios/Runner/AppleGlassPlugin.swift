import CoreText
import Flutter
import UIKit

enum AppleGlassIcon {
  static let size: CGFloat = 22
  static let weight: UIImage.SymbolWeight = .regular
  static let inlineSymbolScale: UIImage.SymbolScale = .medium
  // SF Symbols interprets `pointSize` as text size rather than an icon box, so
  // 22pt `.medium` expands glyphs up to ~28-35pt and crowds 44pt capsules.
  // Scaling standalone icon glyphs from 19pt `.regular` `.medium` preserves a
  // uniform 22pt regular stroke weight while fitting comfortably inside the
  // 22-24pt padded slot; rendering to a scaled template image keeps UIButton's
  // `preferredSymbolConfiguration` from re-upscaling icons at layout time.
  private static let standaloneSymbolRatio: CGFloat = 19.0 / size

  private struct CacheKey: Hashable {
    let name: String
    let sizeMilliPoints: Int
    let maxWidthMilliPoints: Int
    let maxHeightMilliPoints: Int
    let scaleMilli: Int
    let inlineWithText: Bool
  }

  private static var cache: [CacheKey: UIImage] = [:]

  static func slotMaxSize(pointSize: CGFloat = size, buttonSize: CGFloat = 44) -> CGSize {
    let resolvedSize = pointSize > 0 ? pointSize : size
    let resolvedButton = buttonSize > 0 ? buttonSize : 44
    let available = max(16, resolvedButton - 20)
    return CGSize(
      width: min(available, max(resolvedSize + 2, 24)),
      height: min(available, max(resolvedSize, 22))
    )
  }

  static func configuration(
    pointSize: CGFloat = size,
    inlineWithText: Bool = false
  ) -> UIImage.SymbolConfiguration {
    let resolvedSize = pointSize > 0 ? pointSize : size
    let symbolSize = inlineWithText ? resolvedSize : resolvedSize * standaloneSymbolRatio
    return UIImage.SymbolConfiguration(
      pointSize: symbolSize,
      weight: weight,
      scale: inlineSymbolScale
    )
  }

  static func image(
    _ name: String,
    pointSize: CGFloat = size,
    maxSize: CGSize? = nil,
    scale: CGFloat = 0,
    inlineWithText: Bool = false
  ) -> UIImage? {
    let resolvedSize = pointSize > 0 ? pointSize : size
    let maxWidth = maxSize.map { max(1, $0.width) } ?? 0
    let maxHeight = maxSize.map { max(1, $0.height) } ?? 0
    let resolvedScale = scale > 0 ? scale : UIScreen.main.scale
    let key = CacheKey(
      name: name,
      sizeMilliPoints: Int((resolvedSize * 1000).rounded()),
      maxWidthMilliPoints: Int((maxWidth * 1000).rounded()),
      maxHeightMilliPoints: Int((maxHeight * 1000).rounded()),
      scaleMilli: Int((resolvedScale * 1000).rounded()),
      inlineWithText: inlineWithText
    )
    if let cached = cache[key] { return cached }

    let configuration = self.configuration(
      pointSize: resolvedSize,
      inlineWithText: inlineWithText
    )
    guard let raw = UIImage(systemName: name, withConfiguration: configuration)?
      .withRenderingMode(.alwaysTemplate) else {
      return nil
    }
    let rawWidth = raw.size.width
    let rawHeight = raw.size.height
    guard rawWidth > 0, rawHeight > 0 else { return raw }

    // Keep text-paired inline symbols as native vector symbols. For icon-only
    // glass buttons/capsules, render at display scale into a bounded template
    // image (`isSymbolImage == false`) so UIButtonConfiguration never applies
    // implicit bar/Dynamic Type upscaling over the padded icon geometry.
    if inlineWithText {
      cache[key] = raw
      return raw
    }

    let fitScale: CGFloat
    if maxWidth > 0 && maxHeight > 0 {
      fitScale = min(1.0, min(maxWidth / rawWidth, maxHeight / rawHeight))
    } else {
      fitScale = 1.0
    }
    let drawSize = CGSize(width: rawWidth * fitScale, height: rawHeight * fitScale)
    let canvasSize = CGSize(width: ceil(drawSize.width), height: ceil(drawSize.height))
    let drawRect = CGRect(
      x: (canvasSize.width - drawSize.width) / 2,
      y: (canvasSize.height - drawSize.height) / 2,
      width: drawSize.width,
      height: drawSize.height
    )

    let format = UIGraphicsImageRendererFormat()
    format.scale = resolvedScale
    format.opaque = false
    let bounded = UIGraphicsImageRenderer(size: canvasSize, format: format).image { _ in
      raw.withTintColor(.black, renderingMode: .alwaysOriginal).draw(in: drawRect)
    }.withRenderingMode(.alwaysTemplate)

    cache[key] = bounded
    return bounded
  }
}

// Native UIKit chrome. The host/controller containment approach is informed by
// native_liquid_glass (MIT); see third_party/licenses/native_liquid_glass.txt.
final class AppleGlassFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  private weak var parent: UIViewController?

  init(messenger: FlutterBinaryMessenger, parent: UIViewController) {
    self.messenger = messenger
    self.parent = parent
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    AppleGlassView(frame: frame, id: viewId,
      config: args as? [String: Any] ?? [:], messenger: messenger, parent: parent)
  }
}

/// Renders bundled Flutter icon-font glyphs (such as CupertinoIcons) with the
/// exact advance-width and even-leading baseline centering used by Flutter's
/// `Icon` widget, so live UIKit Liquid Glass controls match Flutter's preview
/// glyphs without shape, stroke-weight, or size jumps across state changes.
private final class AppleGlassIconGlyphRenderer {
  static let shared = AppleGlassIconGlyphRenderer()

  private struct CacheKey: Hashable {
    let family: String
    let codePoint: Int
    let sizeMilliPoints: Int
    let maxWidthMilliPoints: Int
    let maxHeightMilliPoints: Int
    let scaleMilli: Int
  }

  private lazy var fontAssetsByFamily: [String: String] = {
    var mapping: [String: String] = [
      "packages/cupertino_icons/CupertinoIcons": "packages/cupertino_icons/assets/CupertinoIcons.ttf",
      "CupertinoIcons": "packages/cupertino_icons/assets/CupertinoIcons.ttf",
      "MaterialIcons": "fonts/MaterialIcons-Regular.otf",
    ]
    let manifestKey = FlutterDartProject.lookupKey(forAsset: "FontManifest.json")
    if let path = Bundle.main.path(forResource: manifestKey, ofType: nil),
       let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
       let entries = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
      for entry in entries {
        if let family = entry["family"] as? String,
           let fonts = entry["fonts"] as? [[String: Any]],
           let asset = fonts.first?["asset"] as? String {
          mapping[family] = asset
        }
      }
    }
    return mapping
  }()

  private var cgFonts: [String: CGFont] = [:]
  private var images: [CacheKey: UIImage] = [:]

  private func cgFont(forFamily family: String) -> CGFont? {
    if let cached = cgFonts[family] { return cached }
    guard let asset = fontAssetsByFamily[family] else { return nil }
    let resourceKey = FlutterDartProject.lookupKey(forAsset: asset)
    guard let path = Bundle.main.path(forResource: resourceKey, ofType: nil),
          let provider = CGDataProvider(url: URL(fileURLWithPath: path) as CFURL),
          let font = CGFont(provider) else {
      return nil
    }
    cgFonts[family] = font
    return font
  }

  func image(
    family: String?,
    codePoint: Int?,
    pointSize: CGFloat,
    maxSize: CGSize? = nil,
    scale: CGFloat
  ) -> UIImage? {
    guard let family, !family.isEmpty,
          let codePoint, codePoint > 0,
          pointSize > 0,
          let scalar = UnicodeScalar(codePoint) else {
      return nil
    }
    let maxWidth = maxSize.map { max(1, $0.width) } ?? 0
    let maxHeight = maxSize.map { max(1, $0.height) } ?? 0
    let resolvedScale = scale > 0 ? scale : UIScreen.main.scale
    let key = CacheKey(
      family: family,
      codePoint: codePoint,
      sizeMilliPoints: Int((pointSize * 1000).rounded()),
      maxWidthMilliPoints: Int((maxWidth * 1000).rounded()),
      maxHeightMilliPoints: Int((maxHeight * 1000).rounded()),
      scaleMilli: Int((resolvedScale * 1000).rounded())
    )
    if let cached = images[key] { return cached }
    guard let baseFont = cgFont(forFamily: family) else { return nil }

    let ctFont = CTFontCreateWithGraphicsFont(baseFont, pointSize, nil, nil)
    let characters = Array(String(scalar).utf16)
    var glyphs = [CGGlyph](repeating: 0, count: characters.count)
    guard CTFontGetGlyphsForCharacters(ctFont, characters, &glyphs, characters.count),
          var glyph = glyphs.first, glyph != 0 else {
      return nil
    }

    let ascent = CTFontGetAscent(ctFont)
    let descent = CTFontGetDescent(ctFont)
    var advance = CGSize.zero
    CTFontGetAdvancesForGlyphs(ctFont, .horizontal, &glyph, &advance, 1)
    var boundingRect = CGRect.zero
    CTFontGetBoundingRectsForGlyphs(ctFont, .horizontal, &glyph, &boundingRect, 1)

    let advanceWidth = advance.width
    let midX = advanceWidth / 2
    let midY = (ascent - descent) / 2
    let naturalHalfX = max(
      pointSize / 2,
      max(abs(boundingRect.minX - midX), abs(boundingRect.maxX - midX)) + 1
    )
    let naturalHalfY = max(
      pointSize / 2,
      max(abs(boundingRect.minY - midY), abs(boundingRect.maxY - midY)) + 1
    )
    let defaultMaxHalfSpan = max(pointSize * 0.55, 11)
    let maxHalfX = maxWidth > 0 ? maxWidth / 2 : defaultMaxHalfSpan
    let maxHalfY = maxHeight > 0 ? maxHeight / 2 : defaultMaxHalfSpan
    let fitScale = min(1.0, min(maxHalfX / naturalHalfX, maxHalfY / naturalHalfY))
    let canvasSize = CGSize(
      width: ceil(naturalHalfX * fitScale * 2),
      height: ceil(naturalHalfY * fitScale * 2)
    )

    let format = UIGraphicsImageRendererFormat()
    format.scale = resolvedScale
    format.opaque = false
    let rendered = UIGraphicsImageRenderer(size: canvasSize, format: format).image { context in
      let cg = context.cgContext
      cg.translateBy(x: canvasSize.width / 2, y: canvasSize.height / 2)
      cg.scaleBy(x: fitScale, y: -fitScale)
      cg.setFillColor(UIColor.black.cgColor)
      var position = CGPoint(x: -midX, y: -midY)
      CTFontDrawGlyphs(ctFont, &glyph, &position, 1, cg)
    }.withRenderingMode(.alwaysTemplate)

    images[key] = rendered
    return rendered
  }
}

private final class AppleGlassView: UIView, FlutterPlatformView, UITabBarControllerDelegate {
  private let channel: FlutterMethodChannel
  private let kind: String
  private weak var parentController: UIViewController?
  private var tabs: UITabBarController?
  private var segments: UISegmentedControl?
  private var slider: UISlider?
  private var sliderInitialized = false
  private var sliderEditing = false
  private var sliderDiscardTouch = false
  private var sliderAnimateUpdates = true
  private var sliderRevision = 0
  private var sliderGestureRevision = 0
  private var sliderRestingValue: Float = 0
  private var surface: UIVisualEffectView?
  private var surfaceTint: UInt32?
  private var surfaceCapsule = false
  private var keepGlassInSheets = false
  private var isDark = false
  // Every native chrome view is composited while its Flutter page remains
  // visible, including behind a modal barrier. Keep the effect inside the
  // control's actual area so the barrier can dim it without square spill.
  private var clipsGlassToHostBounds: Bool {
    switch kind {
    case "surface", "actions", "button", "menu", "segments", "toolbar":
      return true
    default:
      return false
    }
  }
  @available(iOS 14.0, *)
  private func buildSelectionMenu(
    items: [[String: String]],
    selected: String?,
    action: String
  ) -> UIMenu {
    let groups = Array(NSOrderedSet(array: items.map { $0["group"] ?? "" })) as? [String] ?? []
    return UIMenu(children: groups.map { group in
      UIMenu(
        title: group,
        options: .displayInline,
        children: items.filter { ($0["group"] ?? "") == group }.map { item in
          UIAction(
            title: item["label"] ?? "",
            attributes: item["disabled"] == "true" ? .disabled : [],
            state: item["value"] == selected ? .on : .off
          ) { [weak self] _ in
            self?.channel.invokeMethod(
              "action",
              arguments: ["action": action, "value": item["value"] ?? ""]
            )
          }
        }
      )
    })
  }

  private func presentLegacyMenu(
    title: String,
    items: [[String: String]],
    sourceView: UIButton?,
    action: String
  ) {
    let sheet = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
    for item in items {
      let alertAction = UIAlertAction(title: item["label"], style: .default) { [weak self] _ in
        self?.channel.invokeMethod(
          "action",
          arguments: ["action": action, "value": item["value"] ?? ""]
        )
      }
      alertAction.isEnabled = item["disabled"] != "true"
      sheet.addAction(alertAction)
    }
    sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
    sheet.popoverPresentationController?.sourceView = sourceView
    parentController?.present(sheet, animated: true)
  }

  private var actionBar: UIStackView?
  private var outgoingActionBar: UIStackView?
  private var actionIds: [String] = []
  private var actionBarTargetWidth: CGFloat = 0
  private var outgoingActionWidth: CGFloat = 0
  private var actionTransitionActive = false
  private var actionTransitionGeneration = 0
  private var glassButton: UIButton?
  private var menuButton: UIButton?
  private var menuItems: [[String: String]] = []
  private var menuTextOnly = false
  private var toolbarSourceItems: [[String: String]] = []
  private var toolbarUsesSourceMenu = false
  private var toolbarSourceWidth: CGFloat?
  private var applyingSelection = false
  private let sourceButton = UIButton(type: .system)
  private let themeButton = UIButton(type: .system)
  private let searchButton = UIButton(type: .system)
  private let titleLabel = UILabel()

  init(frame: CGRect, id: Int64, config: [String: Any],
       messenger: FlutterBinaryMessenger, parent: UIViewController?) {
    channel = FlutterMethodChannel(name: "litetale/apple_glass/\(id)", binaryMessenger: messenger)
    kind = config["kind"] as? String ?? "tabs"
    parentController = parent
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    clipsToBounds = false
    if kind == "tabs" {
      makeTabs()
    } else if kind == "segments" {
      let control = UISegmentedControl(items: ["推荐", "分类", "排行", "全部"])
      control.addTarget(self, action: #selector(selectSegment), for: .valueChanged)
      segments = control
      addSubview(control)
    } else if kind == "slider" {
      let control = UISlider()
      control.isContinuous = true
      control.addTarget(self, action: #selector(sliderStart), for: .touchDown)
      control.addTarget(self, action: #selector(sliderChange), for: .valueChanged)
      control.addTarget(self, action: #selector(sliderEnd), for: [.touchUpInside, .touchUpOutside])
      control.addTarget(self, action: #selector(sliderCancel), for: .touchCancel)
      // UIKit owns the iOS 26 glass thumb, stretch and release behavior.
      // A thumb image or thumbTintColor would override the system material.
      slider = control
      addSubview(control)
    } else if kind == "surface" || kind == "actions" {
      surfaceCapsule = config["capsule"] as? Bool ?? false
      let effect: UIVisualEffect
      if #available(iOS 26.0, *) {
        let glass = UIGlassEffect(style: .regular)
        glass.isInteractive = kind == "actions"
        effect = glass
      }
      else { effect = UIBlurEffect(style: .systemMaterial) }
      let view = UIVisualEffectView(effect: effect)
      view.isUserInteractionEnabled = kind == "actions"
      surface = view; addSubview(view)
      layer.cornerRadius = 20
      if kind == "actions" {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .fill
        stack.distribution = .fillEqually
        stack.spacing = 0
        stack.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        actionBar = stack
        view.contentView.addSubview(stack)
      }
    } else if kind == "button" {
      let button = UIButton(type: .system)
      button.addTarget(self, action: #selector(pressGlassButton), for: .touchUpInside)
      glassButton = button
    } else if kind == "menu" {
      let button = UIButton(type: .system)
      prepare(button, symbol: "line.3.horizontal.decrease", title: "分类")
      menuButton = button; addSubview(button)
      if #available(iOS 14.0, *) { button.showsMenuAsPrimaryAction = true }
      else { button.addTarget(self, action: #selector(openLegacyMenu), for: .touchUpInside) }
    } else {
      makeToolbar()
    }
    update(config)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      if call.method == "update", let config = call.arguments as? [String: Any] {
        self.update(config)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  required init?(coder: NSCoder) { fatalError("Use the Flutter platform-view factory") }
  func view() -> UIView { self }

  private func makeTabs() {
    let controller = UITabBarController()
    let labels = ["发现", "书架", "历史", "我的"]
    let symbols = ["safari", "book.closed", "clock", "person.crop.circle"]
    controller.viewControllers = labels.enumerated().map { index, label in
      let content = UIViewController()
      content.view.backgroundColor = .clear
      content.tabBarItem = UITabBarItem(title: label,
        image: UIImage(systemName: symbols[index]),
        selectedImage: UIImage(systemName: symbols[index] + ".fill"))
      return content
    }
    if #available(iOS 18.0, *) { controller.mode = .tabBar }
    if #available(iOS 17.0, *) { controller.traitOverrides.horizontalSizeClass = .compact }
    controller.view.backgroundColor = .clear
    controller.view.isOpaque = false
    controller.view.clipsToBounds = false
    controller.tabBar.isTranslucent = true
    // Keep iOS 26's system material and selection physics intact.
    controller.delegate = self
    tabs = controller
    addSubview(controller.view)
  }

  private func prepare(
    _ button: UIButton,
    symbol: String? = nil,
    icon: UIImage? = nil,
    pointSize: CGFloat? = nil,
    title: String? = nil,
    tint: UIColor? = nil,
    foreground: UIColor = .label,
    solid: Bool = false
  ) {
    let hasTitle = title != nil
    let resolvedPointSize = pointSize ?? (hasTitle ? 16 : AppleGlassIcon.size)
    let symbolConfig = AppleGlassIcon.configuration(
      pointSize: resolvedPointSize,
      inlineWithText: hasTitle
    )
    let traits = UITraitCollection(traitsFrom: [
      traitCollection,
      UITraitCollection(userInterfaceStyle: isDark ? .dark : .light),
    ])
    let displayScale = window?.screen.scale ?? UIScreen.main.scale
    let effectiveForeground = (button.isEnabled ? foreground : foreground.withAlphaComponent(0.38))
      .resolvedColor(with: traits)
    let slotMaxSize = hasTitle
      ? nil
      : AppleGlassIcon.slotMaxSize(
          pointSize: resolvedPointSize,
          buttonSize: max(bounds.height, 44)
        )
    let templateImage = icon ?? symbol.flatMap {
      AppleGlassIcon.image(
        $0,
        pointSize: resolvedPointSize,
        maxSize: slotMaxSize,
        scale: displayScale,
        inlineWithText: hasTitle
      )
    }
    let resolvedSymbolConfig: UIImage.SymbolConfiguration? =
      templateImage?.isSymbolImage == true ? symbolConfig : nil
    let resolvedTint = tint
    let tintedImage = resolvedImageColoring(
      templateImage,
      tint: resolvedTint,
      foreground: effectiveForeground
    )
    button.tintColor = resolvedTint == nil ? nil : effectiveForeground
    button.adjustsImageSizeForAccessibilityContentSizeCategory = false
    button.contentHorizontalAlignment = .center
    button.contentVerticalAlignment = .center
    if #available(iOS 15.0, *) {
      var style: UIButton.Configuration
      if solid {
        style = .filled()
      } else if #available(iOS 26.0, *) {
        style = resolvedTint == nil ? .glass() : .prominentGlass()
      } else {
        style = .tinted()
      }
      style.image = tintedImage
      style.preferredSymbolConfigurationForImage = resolvedSymbolConfig
      style.title = title
      style.imagePadding = hasTitle ? 4 : 0
      if let slotMaxSize, !hasTitle {
        let hostHeight = bounds.height > 0 ? bounds.height : 44
        let hostWidth = bounds.width > 0 ? bounds.width : hostHeight
        let insetX = max(8, (hostWidth - slotMaxSize.width) / 2)
        let insetY = max(8, (hostHeight - slotMaxSize.height) / 2)
        style.contentInsets = NSDirectionalEdgeInsets(
          top: insetY,
          leading: insetX,
          bottom: insetY,
          trailing: insetX
        )
      }
      style.titleLineBreakMode = .byTruncatingTail
      if hasTitle {
        style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
          var output = input
          output.font = UIFont.preferredFont(forTextStyle: .subheadline)
          return output
        }
      }
      style.cornerStyle = .capsule
      style.baseForegroundColor = effectiveForeground
      style.imageColorTransformer = UIConfigurationColorTransformer { _ in effectiveForeground }
      if let resolvedTint {
        style.baseBackgroundColor = resolvedTint
      }
      button.configuration = style
      if resolvedTint != nil {
        button.configurationUpdateHandler = { button in
          guard var updated = button.configuration else { return }
          updated.baseForegroundColor = effectiveForeground
          updated.preferredSymbolConfigurationForImage = resolvedSymbolConfig
          updated.image = templateImage?.withTintColor(
            effectiveForeground,
            renderingMode: .alwaysOriginal
          )
          updated.imageColorTransformer = UIConfigurationColorTransformer { _ in effectiveForeground }
          button.configuration = updated
        }
      } else {
        button.configurationUpdateHandler = nil
      }
    } else {
      button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .normal)
      button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .highlighted)
      button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .selected)
      button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .disabled)
      button.setImage(templateImage?.withTintColor(effectiveForeground, renderingMode: .alwaysOriginal), for: .normal)
      button.setTitle(title, for: .normal)
      if solid {
        button.backgroundColor = resolvedTint
        button.setTitleColor(effectiveForeground, for: .normal)
      }
    }
    button.imageView?.contentMode = .center
    if button.superview !== self { addSubview(button) }
  }

  private func resolvedImageColoring(
    _ templateImage: UIImage?,
    tint: UIColor?,
    foreground: UIColor
  ) -> UIImage? {
    // Keep neutral transparent glass icons as template images, while baking
    // prominent tinted buttons (such as solid bookmark) as alwaysOriginal so
    // iOS 26 prominentGlass vibrancy does not blend white icons toward cyan.
    guard tint != nil else { return templateImage }
    return templateImage?.withTintColor(foreground, renderingMode: .alwaysOriginal)
  }

  private func colorFromARGB(_ value: Any?) -> UIColor? {
    guard let argb = (value as? NSNumber)?.uint32Value else { return nil }
    return UIColor(red: CGFloat((argb >> 16) & 255) / 255,
      green: CGFloat((argb >> 8) & 255) / 255, blue: CGFloat(argb & 255) / 255,
      alpha: CGFloat((argb >> 24) & 255) / 255)
  }

  @objc private func pressGlassButton() {
    channel.invokeMethod("action", arguments: ["action": "press"])
  }

  // Both source entry points use exactly the same neutral glass button setup.
  private func prepareSourceButton(_ button: UIButton, title: String) {
    prepare(button, symbol: "books.vertical", title: title)
    button.layer.cornerRadius = 22
    button.layer.cornerCurve = .circular
    button.clipsToBounds = true
  }

  private func makeToolbar() {
    AppleThemeReveal.shared.button = themeButton
    prepareSourceButton(sourceButton, title: "书源")
    prepare(themeButton, symbol: "moon")
    prepare(searchButton, symbol: "magnifyingglass")
    sourceButton.addTarget(self, action: #selector(openSources), for: .touchUpInside)
    themeButton.addTarget(self, action: #selector(changeTheme), for: .touchUpInside)
    searchButton.addTarget(self, action: #selector(openSearch), for: .touchUpInside)
    titleLabel.text = "发现"
    titleLabel.textAlignment = .center
    let semiboldTitle = UIFont.systemFont(ofSize: 17, weight: .semibold)
    titleLabel.font = UIFontMetrics(forTextStyle: .headline).scaledFont(for: semiboldTitle)
    titleLabel.adjustsFontForContentSizeCategory = true
    titleLabel.textColor = .label
    addSubview(titleLabel)
    themeButton.accessibilityLabel = "切换深浅色模式"
    searchButton.accessibilityLabel = "搜索"
  }

  private func update(_ config: [String: Any]) {
    keepGlassInSheets = config["keepGlassInSheets"] as? Bool ?? false
    // Keep the effect inside Flutter's composited rectangle, including while a
    // Flutter sheet paints its barrier above the view.
    clipsToBounds = clipsGlassToHostBounds || keepGlassInSheets
    let dark = config["dark"] as? Bool ?? false
    let appearanceChanged = dark != isDark
    isDark = dark
    overrideUserInterfaceStyle = dark ? .dark : .light
    let argb = (config["accent"] as? NSNumber)?.uint32Value ?? 0xFFFF2D55
    let color = UIColor(red: CGFloat((argb >> 16) & 255) / 255,
      green: CGFloat((argb >> 8) & 255) / 255, blue: CGFloat(argb & 255) / 255, alpha: 1)
    tintColor = color
    if let button = glassButton {
      button.accessibilityLabel = config["label"] as? String
      button.isEnabled = config["enabled"] as? Bool ?? false
      if config["selected"] as? Bool == true {
        button.accessibilityTraits.insert(.selected)
      } else {
        button.accessibilityTraits.remove(.selected)
      }
      let resolvedTint = colorFromARGB(config["tint"])
      let displayScale = window?.screen.scale ?? UIScreen.main.scale
      let requestedSize = CGFloat((config["iconSize"] as? NSNumber)?.doubleValue ?? Double(AppleGlassIcon.size))
      let symbol = config["symbol"] as? String
      let slotMaxSize = AppleGlassIcon.slotMaxSize(
        pointSize: requestedSize,
        buttonSize: max(bounds.height, 44)
      )
      let icon = symbol.flatMap {
        AppleGlassIcon.image(
          $0,
          pointSize: requestedSize,
          maxSize: slotMaxSize,
          scale: displayScale,
          inlineWithText: false
        )
      } ?? AppleGlassIconGlyphRenderer.shared.image(
          family: config["iconFontFamily"] as? String,
          codePoint: (config["iconCodePoint"] as? NSNumber)?.intValue,
          pointSize: requestedSize,
          maxSize: slotMaxSize,
          scale: displayScale
        )
      prepare(
        button,
        icon: icon,
        pointSize: requestedSize,
        tint: resolvedTint,
        foreground: colorFromARGB(config["foreground"]) ?? .label
      )
      return
    }
    if let slider {
      let low = (config["min"] as? NSNumber)?.floatValue ?? 0
      let high = (config["max"] as? NSNumber)?.floatValue ?? 1
      let value = (config["value"] as? NSNumber)?.floatValue ?? low
      guard low.isFinite, high.isFinite, value.isFinite, high > low else { return }
      let revision = config["revision"] as? Int ?? 0
      let enabled = config["enabled"] as? Bool ?? true
      let animateUpdates = config["animateUpdates"] as? Bool ?? true
      sliderAnimateUpdates = animateUpdates
      let revisionChanged = revision != sliderRevision
      if sliderEditing && (revisionChanged || !enabled) {
        sliderDiscardTouch = true
        sliderCancel()
      }
      sliderRevision = revision
      if slider.minimumValue != low { slider.minimumValue = low }
      if slider.maximumValue != high { slider.maximumValue = high }
      sliderRestingValue = min(high, max(low, value))
      if slider.isEnabled != enabled { slider.isEnabled = enabled }
      if slider.tintColor != color { slider.tintColor = color }
      if slider.minimumTrackTintColor != color { slider.minimumTrackTintColor = color }
      // Flutter echoes drag values to update the label. Feeding these back
      // into a tracking UIKit control interrupts its own presentation physics.
      if !sliderEditing && !slider.isTracking {
        let shouldAnimate =
          animateUpdates &&
          sliderInitialized &&
          !revisionChanged &&
          slider.window != nil &&
          abs(slider.value - sliderRestingValue) > 0.0001
        slider.setValue(sliderRestingValue, animated: shouldAnimate)
      }
      sliderInitialized = true
      return
    }
    if let surface {
      if let actionBar { updateActions(actionBar, config: config) }
      surfaceCapsule = config["capsule"] as? Bool ?? false
      setNeedsLayout()
      let argb = (config["tint"] as? NSNumber)?.uint32Value
      if #available(iOS 26.0, *), surfaceTint != argb {
        let glass = UIGlassEffect(style: .regular)
        glass.isInteractive = actionBar != nil
        if let argb {
          glass.tintColor = UIColor(red: CGFloat((argb >> 16) & 255) / 255,
            green: CGFloat((argb >> 8) & 255) / 255, blue: CGFloat(argb & 255) / 255,
            alpha: CGFloat((argb >> 24) & 255) / 255)
        }
        surface.effect = glass
        surfaceTint = argb
      }
      return
    }
    if let button = menuButton {
      menuItems = config["items"] as? [[String: String]] ?? []
      let label = config["label"] as? String ?? "分类"
      let textOnly = config["textOnly"] as? Bool ?? false
      let modeChanged = textOnly != menuTextOnly
      menuTextOnly = textOnly
      if modeChanged {
        // A platform view may be reconfigured in place. Never leave the other
        // mode's radius or button clip behind.
        resetMenuHostShape()
        setNeedsLayout()
      }
      if textOnly {
        button.contentHorizontalAlignment = .trailing
        if #available(iOS 15.0, *) {
          var style = UIButton.Configuration.plain()
          style.title = label
          style.titleLineBreakMode = .byTruncatingTail
          style.contentInsets = .zero
          style.baseForegroundColor = color
          style.background.backgroundColor = .clear
          style.background.backgroundColorTransformer = UIConfigurationColorTransformer { _ in .clear }
          button.configuration = style
        } else {
          button.setImage(nil, for: .normal)
          button.setTitle(label, for: .normal)
        }
      } else {
        button.contentHorizontalAlignment = .center
        let filled = config["filled"] as? Bool == true
        if config["sourceStyle"] as? Bool == true {
          prepareSourceButton(button, title: label)
        } else {
          prepare(button,
            symbol: config["symbol"] as? String ?? "line.3.horizontal.decrease",
            pointSize: filled ? 14 : nil, title: label, tint: filled ? color : nil,
            foreground: filled ? .white : .label, solid: filled)
        }
        if #available(iOS 15.0, *), filled, var style = button.configuration {
          style.imagePlacement = .trailing
          button.configuration = style
        }
      }
      button.accessibilityLabel = config["semanticsLabel"] as? String ?? label
      button.isEnabled = config["enabled"] as? Bool ?? true
      if #available(iOS 14.0, *) {
        button.menu = buildSelectionMenu(
          items: menuItems,
          selected: config["selected"] as? String,
          action: "select"
        )
      }
      return
    }
    if let tabs {
      tabs.overrideUserInterfaceStyle = overrideUserInterfaceStyle
      tabs.view.tintColor = color
      tabs.tabBar.tintColor = color
      let index = config["index"] as? Int ?? 0
      if (0..<4).contains(index) {
        applyingSelection = true
        tabs.selectedIndex = index
        applyingSelection = false
      }
    } else if let segments {
      let labels = config["labels"] as? [String] ?? ["推荐", "分类", "排行", config["lastLabel"] as? String ?? "全部"]
      if (0..<segments.numberOfSegments).map({ segments.titleForSegment(at: $0) ?? "" }) != labels {
        segments.removeAllSegments()
        for (index, title) in labels.enumerated() { segments.insertSegment(withTitle: title, at: index, animated: false) }
      }
      segments.selectedSegmentIndex = config["index"] as? Int ?? 0
      let enabled = config["enabled"] as? [Bool] ?? []
      for index in 0..<segments.numberOfSegments {
        segments.setEnabled(index >= enabled.count || enabled[index], forSegmentAt: index)
      }
    } else {
      let source = config["source"] as? String ?? "书源"
      if let width = config["sourceButtonWidth"] as? NSNumber {
        toolbarSourceWidth = CGFloat(width.doubleValue)
      }
      sourceButton.accessibilityLabel = "切换书源，当前\(source)"
      if #available(iOS 15.0, *) {
        if var style = sourceButton.configuration, style.title != source {
          style.title = source
          sourceButton.configuration = style
        }
      } else {
        sourceButton.setTitle(source, for: .normal)
      }
      if appearanceChanged {
        prepareSourceButton(sourceButton, title: source)
        prepare(themeButton, symbol: dark ? "sun.max" : "moon")
        prepare(searchButton, symbol: "magnifyingglass")
      }
      let sourceItems = config["sourceItems"] as? [[String: String]] ?? []
      toolbarSourceItems = sourceItems
      let usesMenu = !sourceItems.isEmpty
      if usesMenu != toolbarUsesSourceMenu {
        toolbarUsesSourceMenu = usesMenu
        sourceButton.removeTarget(self, action: #selector(openSources), for: .touchUpInside)
        sourceButton.removeTarget(self, action: #selector(openLegacySourceMenu), for: .touchUpInside)
        if usesMenu {
          if #available(iOS 14.0, *) {
            sourceButton.showsMenuAsPrimaryAction = true
          } else {
            sourceButton.addTarget(self, action: #selector(openLegacySourceMenu), for: .touchUpInside)
          }
        } else {
          if #available(iOS 14.0, *) {
            sourceButton.showsMenuAsPrimaryAction = false
            sourceButton.menu = nil
          }
          sourceButton.addTarget(self, action: #selector(openSources), for: .touchUpInside)
        }
      }
      if usesMenu, #available(iOS 14.0, *) {
        sourceButton.menu = buildSelectionMenu(
          items: sourceItems,
          selected: config["sourceSelected"] as? String,
          action: "selectSource"
        )
      }
    }
  }

  private func updateActions(_ stack: UIStackView, config: [String: Any]) {
    let actions = config["actions"] as? [[String: Any]] ?? []
    let nextIds = actions.map { $0["id"] as? String ?? "" }
    let buttonSize = CGFloat((config["buttonSize"] as? NSNumber)?.doubleValue ?? 44)
    let nextWidth = CGFloat(actions.count) * buttonSize
    let animate = config["animateActions"] as? Bool ?? false
    let idsChanged = !actionIds.isEmpty && nextIds != actionIds
    let previousWidth = actionBarTargetWidth > 0 ? actionBarTargetWidth : bounds.width
    actionIds = nextIds
    actionBarTargetWidth = nextWidth

    if animate && idsChanged && window != nil && !UIAccessibility.isReduceMotionEnabled {
      actionTransitionGeneration += 1
      let generation = actionTransitionGeneration
      actionTransitionActive = true

      outgoingActionBar?.removeFromSuperview()
      outgoingActionBar = nil

      // Retire old buttons from hit-testing and VoiceOver immediately while fading out.
      stack.isUserInteractionEnabled = false
      stack.accessibilityElementsHidden = true
      for case let button as UIButton in stack.arrangedSubviews {
        button.isEnabled = false
      }
      outgoingActionBar = stack
      outgoingActionWidth = previousWidth

      let incoming = UIStackView()
      incoming.axis = .horizontal
      incoming.alignment = .fill
      incoming.distribution = .fillEqually
      incoming.spacing = 0
      incoming.autoresizingMask = []
      configureActionButtons(incoming, actions: actions, config: config)
      incoming.alpha = 0
      incoming.transform = CGAffineTransform(scaleX: 0.88, y: 0.88)
      actionBar = incoming
      if let contentView = surface?.contentView {
        contentView.addSubview(incoming)
        layoutActionBars(in: contentView.bounds)
      }

      UIView.animate(
        withDuration: 0.16,
        delay: 0,
        options: [.curveEaseOut, .beginFromCurrentState]
      ) {
        stack.alpha = 0
        stack.transform = CGAffineTransform(scaleX: 0.86, y: 0.86)
      } completion: { [weak self] _ in
        guard let self else { return }
        if self.outgoingActionBar === stack {
          stack.removeFromSuperview()
          self.outgoingActionBar = nil
        }
      }

      UIView.animate(
        withDuration: 0.28,
        delay: 0.05,
        options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]
      ) {
        incoming.alpha = 1
        incoming.transform = .identity
      } completion: { [weak self] _ in
        guard let self, self.actionTransitionGeneration == generation else { return }
        self.actionTransitionActive = false
        self.setNeedsLayout()
      }
      return
    }

    actionTransitionGeneration += 1
    actionTransitionActive = false
    outgoingActionBar?.removeFromSuperview()
    outgoingActionBar = nil
    stack.isUserInteractionEnabled = true
    stack.accessibilityElementsHidden = false
    stack.alpha = 1
    stack.transform = .identity
    configureActionButtons(stack, actions: actions, config: config)
    stack.setNeedsLayout()
    setNeedsLayout()
  }

  private func configureActionButtons(
    _ stack: UIStackView,
    actions: [[String: Any]],
    config: [String: Any]
  ) {
    while stack.arrangedSubviews.count > actions.count {
      guard let view = stack.arrangedSubviews.last else { break }
      stack.removeArrangedSubview(view)
      view.removeFromSuperview()
    }
    while stack.arrangedSubviews.count < actions.count {
      let button = UIButton(type: .system)
      button.backgroundColor = .clear
      button.tintColor = .label
      if #available(iOS 13.4, *) { button.isPointerInteractionEnabled = false }
      button.addTarget(self, action: #selector(activateAction(_:)), for: .touchUpInside)
      stack.addArrangedSubview(button)
    }
    let traits = UITraitCollection(traitsFrom: [
      traitCollection,
      UITraitCollection(userInterfaceStyle: isDark ? .dark : .light),
    ])
    let baseForeground = colorFromARGB(config["foreground"]) ?? .label
    let normalColor = baseForeground.resolvedColor(with: traits)
    let disabledColor = baseForeground.withAlphaComponent(0.38).resolvedColor(with: traits)
    let displayScale = window?.screen.scale ?? UIScreen.main.scale
    let buttonSize = CGFloat((config["buttonSize"] as? NSNumber)?.doubleValue ?? 44)
    for (view, action) in zip(stack.arrangedSubviews, actions) {
      guard let button = view as? UIButton else { continue }
      let enabled = action["enabled"] as? Bool ?? false
      button.accessibilityIdentifier = action["id"] as? String
      button.accessibilityLabel = action["label"] as? String
      button.isEnabled = enabled
      let requestedSize = CGFloat((action["iconSize"] as? NSNumber)?.doubleValue ?? Double(AppleGlassIcon.size))
      let symbolConfig = AppleGlassIcon.configuration(
        pointSize: requestedSize,
        inlineWithText: false
      )
      let slotMaxSize = AppleGlassIcon.slotMaxSize(
        pointSize: requestedSize,
        buttonSize: buttonSize
      )
      let image = (action["symbol"] as? String).flatMap {
        AppleGlassIcon.image(
          $0,
          pointSize: requestedSize,
          maxSize: slotMaxSize,
          scale: displayScale,
          inlineWithText: false
        )
      } ?? AppleGlassIconGlyphRenderer.shared.image(
        family: action["iconFontFamily"] as? String,
        codePoint: (action["iconCodePoint"] as? NSNumber)?.intValue,
        pointSize: requestedSize,
        maxSize: slotMaxSize,
        scale: displayScale
      )
      let resolvedSymbolConfig: UIImage.SymbolConfiguration? =
        image?.isSymbolImage == true ? symbolConfig : nil
      let horizontalInset = max(8, (buttonSize - slotMaxSize.width) / 2)
      let verticalInset = max(8, (buttonSize - slotMaxSize.height) / 2)
      let buttonInsets = NSDirectionalEdgeInsets(
        top: verticalInset,
        leading: horizontalInset,
        bottom: verticalInset,
        trailing: horizontalInset
      )
      button.backgroundColor = .clear
      button.adjustsImageSizeForAccessibilityContentSizeCategory = false
      button.contentHorizontalAlignment = .center
      button.contentVerticalAlignment = .center
      if #available(iOS 15.0, *) {
        var style = UIButton.Configuration.plain()
        style.image = image
        style.preferredSymbolConfigurationForImage = resolvedSymbolConfig
        style.contentInsets = buttonInsets
        let resolvedColor = enabled ? normalColor : disabledColor
        style.baseForegroundColor = resolvedColor
        style.imageColorTransformer = UIConfigurationColorTransformer { _ in resolvedColor }
        style.background.backgroundColor = .clear
        style.background.backgroundColorTransformer = UIConfigurationColorTransformer { _ in .clear }
        button.configuration = style
        button.configurationUpdateHandler = { button in
          guard var updated = button.configuration else { return }
          let color: UIColor
          if !button.isEnabled {
            color = disabledColor
          } else if button.isHighlighted {
            color = normalColor.withAlphaComponent(0.6)
          } else {
            color = normalColor
          }
          updated.baseForegroundColor = color
          updated.preferredSymbolConfigurationForImage = resolvedSymbolConfig
          updated.contentInsets = buttonInsets
          updated.imageColorTransformer = UIConfigurationColorTransformer { _ in color }
          button.configuration = updated
        }
      } else {
        button.tintColor = enabled ? normalColor : disabledColor
        button.contentEdgeInsets = UIEdgeInsets(
          top: verticalInset,
          left: horizontalInset,
          bottom: verticalInset,
          right: horizontalInset
        )
        button.imageEdgeInsets = .zero
        button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .normal)
        button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .highlighted)
        button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .selected)
        button.setPreferredSymbolConfiguration(resolvedSymbolConfig, forImageIn: .disabled)
        button.setImage(image?.withTintColor(normalColor, renderingMode: .alwaysOriginal), for: .normal)
        button.setImage(image?.withTintColor(disabledColor, renderingMode: .alwaysOriginal), for: .disabled)
      }
      button.imageView?.contentMode = .center
    }
    stack.setNeedsLayout()
  }

  private func layoutActionBars(in contentBounds: CGRect) {
    let isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft
    let needsTrailingAnchor =
      actionTransitionActive ||
      outgoingActionBar != nil ||
      (actionBarTargetWidth > 0 && abs(contentBounds.width - actionBarTargetWidth) > 0.5)
    if needsTrailingAnchor {
      if let outgoing = outgoingActionBar, outgoingActionWidth > 0 {
        let outX = isRTL ? 0 : contentBounds.width - outgoingActionWidth
        outgoing.bounds = CGRect(x: 0, y: 0, width: outgoingActionWidth, height: contentBounds.height)
        outgoing.center = CGPoint(x: outX + outgoingActionWidth / 2, y: contentBounds.midY)
      }
      if let incoming = actionBar {
        let targetWidth = actionBarTargetWidth > 0 ? actionBarTargetWidth : contentBounds.width
        let inX = isRTL ? 0 : contentBounds.width - targetWidth
        incoming.bounds = CGRect(x: 0, y: 0, width: targetWidth, height: contentBounds.height)
        incoming.center = CGPoint(x: inX + targetWidth / 2, y: contentBounds.midY)
      }
      return
    }
    if let bar = actionBar {
      bar.bounds = CGRect(origin: .zero, size: contentBounds.size)
      bar.center = CGPoint(x: contentBounds.midX, y: contentBounds.midY)
    }
  }

  @objc private func activateAction(_ button: UIButton) {
    guard button.isEnabled, let id = button.accessibilityIdentifier else { return }
    channel.invokeMethod("action", arguments: ["action": id])
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil, let tabs, tabs.parent == nil, let parentController {
      parentController.addChild(tabs)
      tabs.didMove(toParent: parentController)
    }
  }

  private func shapeHostAsCapsule(_ button: UIButton) {
    let radius = min(bounds.width, bounds.height) / 2
    layer.cornerRadius = radius
    layer.cornerCurve = .circular
    button.layer.cornerRadius = radius
    button.layer.cornerCurve = .circular
    button.clipsToBounds = true
  }

  private func resetMenuHostShape() {
    layer.cornerRadius = 0
    menuButton?.layer.cornerRadius = 0
    menuButton?.clipsToBounds = false
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if let surface {
      surface.frame = bounds
      layoutActionBars(in: surface.contentView.bounds)
      if surfaceCapsule {
        // Match Flutter's StadiumBorder on both the glass and its host. An
        // outer clip alone leaves the material using its rectangular outline.
        let radius = min(bounds.width, bounds.height) / 2
        layer.cornerRadius = radius
        layer.cornerCurve = .circular
        surface.layer.cornerRadius = radius
        surface.layer.cornerCurve = .circular
        surface.clipsToBounds = kind == "surface"
        surface.contentView.layer.cornerRadius = radius
        surface.contentView.layer.cornerCurve = .circular
        surface.contentView.clipsToBounds = true
      } else {
        layer.cornerRadius = 20
        surface.layer.cornerRadius = 0
        surface.contentView.layer.cornerRadius = 20
        surface.contentView.layer.cornerCurve = .continuous
        surface.contentView.clipsToBounds = true
      }
    }
    else if let slider {
      slider.frame = bounds.insetBy(dx: 2, dy: 0)
    }
    else if let button = glassButton {
      button.frame = bounds
      // UIButton.Configuration's capsule only shapes the resting glass, not
      // its pressed composition. Shape the host as the same circle.
      shapeHostAsCapsule(button)
    }
    else if let button = menuButton {
      button.frame = bounds
      if menuTextOnly {
        // AppleGlassMenu(textOnly: true) is a transparent trailing label with
        // zero insets, not a glass control. Keep only the rectangular host
        // boundary so a capsule never cuts into the label's trailing edge.
        resetMenuHostShape()
      } else {
        shapeHostAsCapsule(button)
      }
    }
    else if let tabs {
      tabs.view.frame = bounds
    } else if let segments {
      segments.frame = bounds.insetBy(dx: 12, dy: 0)
    } else {
      let sourceWidth = toolbarSourceWidth ?? min(136, bounds.width * 0.34)
      sourceButton.frame = CGRect(x: 8, y: 6, width: sourceWidth, height: 44)
      searchButton.frame = CGRect(x: bounds.width - 52, y: 6, width: 44, height: 44)
      themeButton.frame = CGRect(x: bounds.width - 104, y: 6, width: 44, height: 44)
      let leading = sourceButton.frame.maxX + 8
      let halfWidth = max(0, min(bounds.midX - leading,
        themeButton.frame.minX - 8 - bounds.midX))
      titleLabel.frame = CGRect(x: bounds.midX - halfWidth, y: 6,
        width: halfWidth * 2, height: 44)
    }
  }

  func tabBarController(_ controller: UITabBarController, didSelect viewController: UIViewController) {
    guard !applyingSelection else { return }
    channel.invokeMethod("action", arguments: ["action": "select", "value": controller.selectedIndex])
  }
  @objc private func openSources() { channel.invokeMethod("action", arguments: ["action": "source"]) }
  @objc private func openLegacySourceMenu() {
    presentLegacyMenu(
      title: "书源",
      items: toolbarSourceItems,
      sourceView: sourceButton,
      action: "selectSource"
    )
  }
  @objc private func openLegacyMenu() {
    presentLegacyMenu(
      title: "分类",
      items: menuItems,
      sourceView: menuButton,
      action: "select"
    )
  }
  @objc private func selectSegment() {
    channel.invokeMethod("action", arguments: ["action": "select", "value": segments?.selectedSegmentIndex ?? 0])
  }
  @objc private func changeTheme() { channel.invokeMethod("action", arguments: ["action": "theme"]) }
  @objc private func openSearch() { channel.invokeMethod("action", arguments: ["action": "search"]) }

  private func sliderAction(_ action: String) {
    guard let slider else { return }
    channel.invokeMethod("action", arguments: ["action": action,
      "value": Double(slider.value), "revision": sliderGestureRevision])
  }

  @objc private func sliderStart() {
    guard slider?.isEnabled == true, !sliderEditing else { return }
    sliderDiscardTouch = false
    sliderEditing = true
    sliderGestureRevision = sliderRevision
    sliderAction("start")
  }

  @objc private func sliderChange() {
    guard let slider, slider.isEnabled, !sliderDiscardTouch else { return }
    // VoiceOver adjustments send valueChanged without touchDown/touchUp.
    let accessibilityAdjustment = !sliderEditing && !slider.isTracking
    if !sliderEditing { sliderStart() }
    sliderAction("change")
    if accessibilityAdjustment { sliderEnd() }
  }

  @objc private func sliderEnd() {
    if sliderDiscardTouch {
      sliderDiscardTouch = false
      slider?.setValue(sliderRestingValue, animated: false)
      return
    }
    guard sliderEditing else { return }
    sliderEditing = false
    sliderAction("end")
  }

  @objc private func sliderCancel() {
    guard sliderEditing else { return }
    sliderEditing = false
    sliderAction("cancel")
    if slider?.isTracking == false {
      let shouldAnimate =
        sliderAnimateUpdates && !sliderDiscardTouch && slider?.window != nil
      slider?.setValue(sliderRestingValue, animated: shouldAnimate)
    }
  }

  deinit {
    if kind == "toolbar" { AppleThemeReveal.shared.cancel() }
    channel.setMethodCallHandler(nil)
    if let tabs, tabs.parent != nil {
      tabs.willMove(toParent: nil)
      tabs.removeFromParent()
    }
  }
}
