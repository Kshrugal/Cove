import SwiftUI

struct Frost: NSViewRepresentable {
  let strength: Double
  func makeNSView(context: Context) -> NSVisualEffectView {
    let v = NSVisualEffectView()
    v.material = .headerView
    v.state = .active
    v.blendingMode = .behindWindow

    return v
  }
  func updateNSView(_ view: NSVisualEffectView, context: Context) {
    view.alphaValue = min(1, strength * 3.2)
  }
}
struct Sea: View {
  @Environment(\.accessibilityReduceTransparency) var solid
  @AppStorage("density") var density = 0.23
  @Environment(\.colorScheme) var scheme
  var body: some View {
    ZStack {
      if solid {
        Color(nsColor: .windowBackgroundColor)
      } else {
        Frost(strength: density)
        (scheme == .dark ? Color.black : Color.white).opacity(density)
      }
    }.ignoresSafeArea()
  }
}
extension View {
  @ViewBuilder func glass(_ radius: CGFloat = 18, _ tint: Color = .clear) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    if #available(macOS 26, *) {
      self.background(tint, in: shape).glassEffect(.clear, in: shape)
        .overlay(shape.strokeBorder(.white.opacity(0.17), lineWidth: 0.7).allowsHitTesting(false))
    } else {
      self.background(.primary.opacity(0.045), in: shape).overlay(
        shape.strokeBorder(.white.opacity(0.18)).allowsHitTesting(false))
    }
  }
  func lift(_ scale: CGFloat = 1.04) -> some View { modifier(Lift(scale: scale)) }
}
struct Lift: ViewModifier {
  @Environment(\.accessibilityReduceMotion) var reduced
  @LocalState var over = false
  let scale: CGFloat
  func body(content: Content) -> some View {
    content.background(
      Color.primary.opacity(over ? 0.075 : 0), in: RoundedRectangle(cornerRadius: 9)
    )
    .scaleEffect(over && !reduced ? scale : 1)
    .animation(reduced ? nil : .spring(duration: 0.19, bounce: 0.25), value: over)
    .onHover { over = $0 }
  }
}
struct Storage: View {
  @LocalState var free: Int64 = 0
  @LocalState var total: Int64 = 0
  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Image(systemName: "internaldrive")
        Text("Local storage").fontWeight(.medium)
      }
      ProgressView(value: Double(max(0, total - free)), total: Double(max(total, 1))).tint(teal)
      Text(ByteCountFormatter.string(fromByteCount: free, countStyle: .file) + " available").font(
        .caption
      ).foregroundStyle(.secondary)
    }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
      .primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14)
    )
    .task {
      let v = try? home.resourceValues(forKeys: [
        .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey,
      ])
      total = Int64(v?.volumeTotalCapacity ?? 0)
      free = v?.volumeAvailableCapacityForImportantUsage ?? 0
    }
  }
}
@MainActor enum Icons {
  static let cache: NSCache<NSURL, NSImage> = {
    let c = NSCache<NSURL, NSImage>()
    c.countLimit = 384
    return c
  }()
  static func image(_ url: URL) -> NSImage {
    if let hit = cache.object(forKey: url as NSURL) { return hit }
    let image = NSWorkspace.shared.icon(forFile: url.path)
    cache.setObject(image, forKey: url as NSURL)
    return image
  }
}
typealias LocalState<T> = State<T>
struct GlassControls: View {
  @AppStorage("countHomeChildren") var countHomeChildren = false
  @LocalState var show = false
  @AppStorage("density") var density = 0.23
  @AppStorage("thumbnails") var thumbs = true
  var body: some View {
    tool("circle.lefthalf.filled", "Glass and thumbnails") { show.toggle() }.popover(
      isPresented: $show
    ) {
      VStack(alignment: .leading, spacing: 12) {
        Text("Glass").font(.headline)
        HStack {
          Text("Clear")
          Slider(value: $density, in: 0...0.85)
          Text("Frosted")
        }.font(.caption)
        Toggle("Show thumbnails", isOn: $thumbs)
        Toggle("Count items in Home folders", isOn: $countHomeChildren)
          .help("Counting protected folders can trigger macOS access prompts.")
        Button("Reset appearance") {
          countHomeChildren = false
          density = 0.23
          thumbs = true
        }
      }.padding(18).frame(width: 244)
    }
  }
}
