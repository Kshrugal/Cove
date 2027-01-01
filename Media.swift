import AVKit
import ImageIO
import QuickLookThumbnailing
import SwiftUI

@MainActor enum Thumbnails {
  static let cache: NSCache<NSString, NSImage> = {
    let cache = NSCache<NSString, NSImage>()
    cache.countLimit = 360
    cache.totalCostLimit = 72 * 1024 * 1024
    return cache
  }()
  static func fetch(_ e: Entry, _ pixels: Int) async -> NSImage? {
    let key = (e.version + "@" + String(pixels)) as NSString
    if let hit = cache.object(forKey: key) { return hit }
    guard !Task.isCancelled else { return nil }
    let req = QLThumbnailGenerator.Request(
      fileAt: e.id, size: CGSize(width: pixels, height: pixels), scale: 1,
      representationTypes: .thumbnail)
    let generator = QLThumbnailGenerator.shared
    return await withTaskCancellationHandler(
      operation: {
        guard let result = try? await generator.generateBestRepresentation(for: req),
          !Task.isCancelled
        else { return nil }
        let image = result.nsImage
        cache.setObject(
          image, forKey: key, cost: result.cgImage.bytesPerRow * result.cgImage.height)
        return image
      }, onCancel: { generator.cancel(req) })
  }
}
struct Thumb: View {
  let e: Entry
  let size: CGFloat
  var height: CGFloat? = nil
  @LocalState var image: NSImage?
  @AppStorage("thumbnails") var enabled = true
  var pixels: Int { size <= 32 ? 72 : size <= 98 ? 196 : size <= 192 ? 384 : 560 }
  var body: some View {
    let media = !e.folder && enabled && [.image, .video, .audio, .pdf].contains(e.kind)
    Image(nsImage: image ?? Icons.image(e.id)).resizable().interpolation(.high).scaledToFit()
      .frame(width: size, height: height ?? size)
      .overlay(alignment: .bottomTrailing) {
        if size > 42 && e.kind == .video {
          Image(systemName: "play.fill").font(.caption2).padding(5).foregroundStyle(.white)
            .background(.black.opacity(0.55), in: Circle()).padding(3)
        }
      }
      .task(id: e.version + String(pixels) + String(media)) {
        image = nil
        if media {
          try? await Task.sleep(nanoseconds: 35_000_000)
          guard !Task.isCancelled else { return }
          let value = await Thumbnails.fetch(e, pixels)
          if !Task.isCancelled { image = value }
        }
      }
  }
}
struct MediaInfo: Sendable {
  var details = [String]()
  var photo: CGImage?
  static func load(_ e: Entry, large: Bool) async -> MediaInfo {
    var info = MediaInfo()
    if e.kind == .image,
      let source = CGImageSourceCreateWithURL(
        e.id as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    {
      if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
        if let w = props[kCGImagePropertyPixelWidth], let h = props[kCGImagePropertyPixelHeight] {
          info.details.append("\(w) × \(h)")
        }
        if let profile = props[kCGImagePropertyProfileName] as? String {
          info.details.append(profile)
        }
        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
          let model = tiff[kCGImagePropertyTIFFModel] as? String
        {
          info.details.append(model)
        }
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
          if let date = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            info.details.append(date)
          }
          if let f = exif[kCGImagePropertyExifFNumber] { info.details.append("ƒ/\(f)") }
          if let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first {
            info.details.append("ISO \(iso)")
          }
        }
      }
      if !Task.isCancelled {
        info.photo = CGImageSourceCreateThumbnailAtIndex(
          source, 0,
          [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: large ? 3072 : 900,
            kCGImageSourceShouldCacheImmediately: true,
          ] as CFDictionary)
      }
    } else if e.kind == .video || e.kind == .audio {
      let asset = AVURLAsset(url: e.id)
      if let time = try? await asset.load(.duration), time.seconds.isFinite, time.seconds >= 0,
        time.seconds < 1e10
      {
        let n = Int(time.seconds.rounded())
        info.details.append(String(format: "%d:%02d", n / 60, n % 60))
      }
      if let track = try? await asset.loadTracks(withMediaType: .video).first {
        if let (s, t, rate) = try? await track.load(
          .naturalSize, .preferredTransform, .nominalFrameRate)
        {
          let out = s.applying(t)
          info.details.append("\(Int(abs(out.width))) × \(Int(abs(out.height)))")
          info.details.append(String(format: "%.2f fps", rate))
        }
      }
    }
    return info
  }
}
struct Stage: View {
  let e: Entry
  let large: Bool
  @LocalState var info = MediaInfo()
  @LocalState var player: AVPlayer?
  @LocalState var zoom: Double = 1
  @LocalState var rotation = 0
  @LocalState var poster: NSImage?
  @LocalState var playing = false
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    VStack(spacing: 7) {
      GeometryReader { geo in
        ZStack {
          if let player, playing {
            MovieView(player: player)
          } else if let photo = info.photo {
            let sideways = rotation % 2 != 0
            let w = (sideways ? geo.size.height : geo.size.width)
            let h = (sideways ? geo.size.width : geo.size.height)
            ScrollView([.vertical, .horizontal]) {
              Image(decorative: photo, scale: 1).resizable().scaledToFit().frame(
                width: w * zoom, height: h * zoom
              ).rotationEffect(.degrees(Double(rotation) * 90))
                .frame(width: geo.size.width * zoom, height: geo.size.height * zoom)
            }.defaultScrollAnchor(.center)
          } else {
            Image(nsImage: poster ?? Icons.image(e.id)).resizable().scaledToFit().frame(
              maxWidth: poster == nil ? 100 : .infinity, maxHeight: poster == nil ? 100 : .infinity)
          }
          if let player, !playing {
            Button {
              playing = true
              player.play()
            } label: {
              Image(systemName: "play.fill").font(.title2).padding(15).background(
                .regularMaterial, in: Circle())
            }.buttonStyle(.plain).lift().help("Play")
          }
        }.frame(width: geo.size.width, height: geo.size.height)
      }
      .clipShape(RoundedRectangle(cornerRadius: 12))
      HStack {
        Text(e.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle).help(e.id.path)
        if info.photo != nil {
          tool("rotate.right", "Rotate preview") { rotation = (rotation + 1) % 4 }
          tool("minus.magnifyingglass", "Zoom out") { zoom = max(1, zoom - 0.5) }.disabled(
            zoom == 1)
          tool("plus.magnifyingglass", "Zoom in") { zoom = min(5, zoom + 0.5) }.disabled(zoom >= 5)
        }
      }
      Text(
        ([e.id.pathExtension.uppercased(), e.size] + info.details).filter { !$0.isEmpty }.joined(
          separator: "  ·  ")
      ).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).textSelection(
        .enabled
      ).lineLimit(large ? 2 : 5)
    }.padding(10)
      .task(id: e.version) {
        let worker = Task.detached(priority: .userInitiated) {
          await MediaInfo.load(e, large: large)
        }
        let result = await withTaskCancellationHandler(
          operation: { await worker.value }, onCancel: { worker.cancel() })
        guard !Task.isCancelled else { return }
        info = result
        if e.kind == .video || e.kind == .audio { player = AVPlayer(url: e.id) }
        if result.photo == nil && !e.folder {
          poster = await Thumbnails.fetch(e, large ? 1600 : 700)
        }
      }
      .onDisappear {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        playing = false
      }
  }
}
struct Inspector: View {
  @Bindable var p: Pane
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("Inspector").font(.headline)
        Spacer()
        tool("xmark", "Close inspector") { p.inspector = false }
      }
      if p.selected.count > 1 {
        let rows = p.items.filter { p.selected.contains($0.id) }
        Text("\(rows.count) selected").font(.title2.bold())
        Text(
          ByteCountFormatter.string(
            fromByteCount: rows.filter { !$0.folder }.reduce(0) { $0 + Int64($1.bytes) },
            countStyle: .file) + " in files")
        Text("Folder contents excluded").font(.caption).foregroundStyle(.secondary)
        Spacer()
      } else {
        let e = p.items.first { $0.id == p.selected.first } ?? Entry(p.url)
        Stage(e: e, large: false).id(e.version)
        Divider()
        Text("Modified").font(.caption).foregroundStyle(.secondary)
        Text(e.date.formatted()).font(.callout)
        Text("Location").font(.caption).foregroundStyle(.secondary)
        Text(e.id.path).textSelection(.enabled).lineLimit(4).truncationMode(.middle).font(.callout)
        HStack {
          Button("Copy path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(e.id.path, forType: .string)
          }
          Button("Quick Look") { p.preview = e.id }
        }.padding(.top, 6)
      }
    }.padding(14).frame(width: 252).glass(21)
  }
}
struct Gallery: View {
  @Bindable var p: Pane
  let d: Desk
  @LocalState var auto = false
  var body: some View {
    VStack(spacing: 3) {
      if let e = p.items.first(where: { $0.id == p.selected.first }) ?? p.items.first {
        Stage(e: e, large: true).id(e.version)
        HStack {
          tool("chevron.left", "Previous") { p.step(-1) }
          Text("\((p.ids.firstIndex(of:e.id) ?? 0)+1) / \(p.ids.count)").monospacedDigit()
            .foregroundStyle(.secondary)
          tool("chevron.right", "Next") { p.step(1) }
          Divider().frame(height: 16)
          tool(auto ? "pause.fill" : "play.rectangle", "Slideshow • 4 seconds") { auto.toggle() }
          tool("eye", "Quick Look") { p.preview = e.id }
          tool("arrow.up.forward.app", "Open") { d.open(e.id) }
        }
        ScrollViewReader { proxy in
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 7) {
              ForEach(p.items) { row in
                Button {
                  auto = false
                  p.selected = [row.id]
                } label: {
                  Thumb(e: row, size: 75, height: 54).padding(4).background(
                    .black.opacity(0.10), in: RoundedRectangle(cornerRadius: 10)
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: 10).stroke(
                      row.id == e.id ? teal : .clear, lineWidth: 2))
                }.buttonStyle(.plain).lift().id(row.id).help(row.name)
              }
            }.padding(.horizontal, 8)
          }.frame(height: 72).onChange(of: e.id, initial: true) { _, id in
            proxy.scrollTo(id, anchor: .center)
          }
        }
      } else {
        Spacer()
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).focusable().focusEffectDisabled()
      .onKeyPress(.leftArrow) {
        p.step(-1)
        return .handled
      }
      .onKeyPress(.rightArrow) {
        p.step(1)
        return .handled
      }
      .task(id: auto) {
        while auto && !Task.isCancelled {
          try? await Task.sleep(nanoseconds: 4_000_000_000)
          if !Task.isCancelled { p.step(1) }
        }
      }
  }
}
struct MovieView: NSViewRepresentable {
  let player: AVPlayer
  func makeNSView(context: Context) -> AVPlayerView {
    let view = AVPlayerView()
    view.controlsStyle = .floating
    view.showsFullScreenToggleButton = true
    view.player = player
    return view
  }
  func updateNSView(_ view: AVPlayerView, context: Context) {
    if view.player !== player { view.player = player }
  }
  static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
    view.player?.pause()
    view.player = nil
  }
}

struct Skimmer: View {
  let e: Entry
  let size: CGFloat
  @LocalState var segment: Int?
  @LocalState var frame: CGImage?
  @Environment(\.accessibilityReduceMotion) var reduced
  @AppStorage("thumbnails") var enabled = true
  var body: some View {
    Thumb(e: e, size: size)
      .overlay {
        if let frame, segment != nil {
          Image(decorative: frame, scale: 1).resizable().scaledToFit().allowsHitTesting(false)
        }
      }
      .overlay(alignment: .bottom) {
        if let segment {
          ProgressView(value: Double(segment + 1), total: 16).tint(teal).allowsHitTesting(false)
        }
      }
      .contentShape(Rectangle())
      .onContinuousHover { phase in
        guard !reduced, enabled else { return }
        switch phase {
        case .active(let point): segment = max(0, min(15, Int(point.x / size * 16)))
        case .ended:
          segment = nil
          frame = nil
        }
      }
      .task(id: segment) {
        guard let segment else { return }
        do {
          try await Task.sleep(nanoseconds: 145_000_000)
          let asset = AVURLAsset(url: e.id)
          let time = try await asset.load(.duration)
          guard time.seconds.isFinite, time.seconds > 0, !Task.isCancelled else { return }
          let gen = AVAssetImageGenerator(asset: asset)
          gen.appliesPreferredTrackTransform = true
          gen.maximumSize = CGSize(width: 512, height: 512)
          let moment = CMTime(
            seconds: (Double(segment) + 0.5) / 16 * time.seconds, preferredTimescale: 600)
          let result = try await withTaskCancellationHandler(
            operation: { try await gen.image(at: moment) },
            onCancel: { gen.cancelAllCGImageGeneration() })
          if !Task.isCancelled { frame = result.image }
        } catch {}
      }
  }
}

struct Shelf: View {
  @Bindable var d: Desk
  @LocalState var showing = false
  var body: some View {
    tool("tray.full", "File shelf • collect items across folders") { showing.toggle() }
      .overlay(alignment: .topTrailing) {
        if !d.shelf.isEmpty {
          Text(String(d.shelf.count)).font(.system(size: 9, weight: .bold)).padding(3)
            .foregroundStyle(.white).background(teal, in: Capsule()).offset(x: 4, y: -3)
            .allowsHitTesting(false)
        }
      }
      .popover(isPresented: $showing) {
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Text("File shelf").font(.headline)
            Spacer()
            Button("Add selection") { d.collect(d.current.selected) }.disabled(
              d.current.selected.isEmpty)
          }
          if d.shelf.isEmpty {
            Text(
              "Collect files from different folders, then copy them here or drag them out. Originals stay in place."
            ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          } else {
            ScrollView {
              LazyVStack {
                ForEach(d.shelf, id: \.self) { u in
                  HStack {
                    Image(nsImage: Icons.image(u)).resizable().scaledToFit().frame(
                      width: 22, height: 22)
                    VStack(alignment: .leading) {
                      Text(u.lastPathComponent).lineLimit(1)
                      Text(u.deletingLastPathComponent().path).font(.caption).lineLimit(1)
                        .truncationMode(.head).foregroundStyle(.secondary)
                    }
                    Spacer()
                    tool("xmark", "Remove from shelf") { d.shelf.removeAll { $0 == u } }
                  }.onDrag { NSItemProvider(object: u as NSURL) }
                }
              }
            }.frame(height: min(250, CGFloat(d.shelf.count) * 44))
            Divider()
            HStack {
              Button("Clear shelf") { d.shelf = [] }
              Spacer()
              Button("Copy all here") {
                d.send(d.shelf, d.current.url, false)
                showing = false
              }.buttonStyle(.borderedProminent)
            }
            Text(d.current.url.path).font(.caption).foregroundStyle(.secondary).lineLimit(1)
              .truncationMode(.head)
          }
        }.padding(16).frame(width: 335)
      }
      .dropDestination(for: URL.self) { urls, _ in
        d.collect(Set(urls.filter { $0.isFileURL }))
        return !urls.isEmpty
      }
  }
}
