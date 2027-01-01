import SwiftUI
import UniformTypeIdentifiers

let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
struct Entry: Identifiable {
  let id: URL
  let folder: Bool
  let date: Date
  let bytes: Int
  let name: String
  let tags: [String]
  var size: String {
    folder ? "—" : ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
  }
  static let keys: [URLResourceKey] = [
    .tagNamesKey, .isDirectoryKey, .isPackageKey, .contentModificationDateKey, .fileSizeKey,
  ]
  init(_ u: URL) {
    // Filesystems without tag support must still report directories and packages.
    let v =
      (try? u.resourceValues(forKeys: Set(Self.keys)))
      ?? (try? u.resourceValues(forKeys: Set(Self.keys).subtracting([.tagNamesKey])))
    tags = v?.tagNames ?? []
    id = u
    name = u.lastPathComponent
    folder = v?.isDirectory == true && v?.isPackage != true
    date = v?.contentModificationDate ?? .distantPast
    bytes = v?.fileSize ?? 0
  }
}
enum DisplayMode: String, Codable, CaseIterable {
  case list = "List"
  case grid = "Grid"
  case gallery = "Gallery"
  var icon: String {
    switch self {
    case .list: return "list.bullet"
    case .grid: return "square.grid.2x2"
    case .gallery: return "rectangle.stack"
    }
  }
}
enum Kind: String, Codable, CaseIterable {
  case all = "All"
  case image = "Photos"
  case video = "Videos"
  case audio = "Audio"
  case pdf = "PDFs"
  case folder = "Folders"
  case other = "Other"
  static func of(_ url: URL, folder: Bool) -> Kind {
    if folder { return .folder }
    let ext = url.pathExtension.lowercased()
    switch ext {
    case "jpg", "jpeg", "heic", "heif", "png", "gif", "webp", "avif", "bmp", "tif", "tiff", "dng",
      "cr2", "cr3", "nef", "arw", "raf", "orf", "rw2", "psd", "jxl", "svg":
      return .image
    case "mp4", "m4v", "mov", "mkv", "avi", "webm", "mpg", "mpeg", "mts", "3gp": return .video
    case "mp3", "m4a", "wav", "aac", "aif", "aiff", "flac", "ogg", "opus", "caf": return .audio
    case "pdf": return .pdf
    case "": return .other
    default: break
    }
    guard let type = UTType(filenameExtension: ext) else { return .other }
    if type.conforms(to: .image) { return .image }
    if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
    if type.conforms(to: .audio) { return .audio }
    if type.conforms(to: .pdf) { return .pdf }
    return .other
  }
}
extension Entry {
  var kind: Kind { Kind.of(id, folder: folder) }
  var version: String {
    id.absoluteString + "@" + String(date.timeIntervalSince1970) + "#" + String(bytes)
  }
}
struct SearchSpec {
  static func tagQuery(_ name: String) -> String {
    "tag:" + (name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? name)
  }
  var tag: String?
  var terms = [String]()
  var extensions = [String]()
  var minimum: Int64?
  var maximum: Int64?
  var days: Int?
  init(_ query: String) {
    for part in query.lowercased().split(separator: " ") {
      let token = String(part)
      let pair = token.split(separator: ":", maxSplits: 1)
      if pair.count == 2 {
        let value = String(pair[1])
        switch pair[0] {
        case "tag":
          tag = value.removingPercentEncoding ?? value
          continue
        case "ext":
          extensions.append(contentsOf: value.split(separator: ",").map(String.init))
          continue
        case "min", "max":
          if let n = Int64(value), n >= 0, n < 1_000_000_000 {
            if pair[0] == "min" { minimum = n * 1_000_000 } else { maximum = n * 1_000_000 }
            continue
          }
        case "days":
          if let n = Int(value), n >= 0, n < 100000 {
            days = n
            continue
          }
        default: break
        }
      }
      terms.append(token)
    }
  }
  func matchesName(_ url: URL) -> Bool {
    (extensions.isEmpty || extensions.contains(url.pathExtension.lowercased()))
      && terms.allSatisfy { url.lastPathComponent.localizedStandardContains($0) }
  }
  func matchesMetadata(_ e: Entry) -> Bool {
    if let tag, !e.tags.contains(where: { $0.localizedCaseInsensitiveCompare(tag) == .orderedSame })
    {
      return false
    }
    if let minimum, e.folder || Int64(e.bytes) < minimum { return false }
    if let maximum, e.folder || Int64(e.bytes) > maximum { return false }
    if let days, e.date.timeIntervalSinceNow < -Double(days) * 86400 { return false }
    return true
  }
}
enum Order: String, Codable, CaseIterable {
  case name = "Name"
  case date = "Modified"
  case size = "Size"
}
@MainActor @Observable final class Pane: Identifiable {
  nonisolated let id = UUID()
  var url: URL
  var back = [URL]()
  var forward = [URL]()
  var items = [Entry]()
  var selected = Set<URL>()
  var tagChoices = Set<String>()
  var source = [Entry]()
  var ids = [URL]()
  var recursive = false {
    didSet {
      source = []
      filter()
      reload()
    }
  }
  var query = "" {
    didSet {
      if recursive {
        source = []
        filter()
        reload()
      } else {
        filter()
      }
    }
  }
  var kind = Kind.all {
    didSet {
      if recursive {
        source = []
        filter()
        reload()
      } else {
        filter()
      }
    }
  }
  var mode = DisplayMode.list {
    didSet { if mode == .gallery && selected.isEmpty, let first = ids.first { selected = [first] } }
  }
  var group = Grouping.none { didSet { filter() } }
  var sections = [FileSection]()
  var thumb: Double = 98
  var inspector = false
  var anchor: URL?
  func select(_ u: URL) {
    if NSEvent.modifierFlags.contains(.shift), let anchor, let i = ids.firstIndex(of: anchor),
      let j = ids.firstIndex(of: u)
    {
      selected = Set(ids[min(i, j)...max(i, j)])
    } else {
      anchor = u
      if NSEvent.modifierFlags.contains(.command) {
        selected.formSymmetricDifference([u])
      } else {
        selected = [u]
      }
    }
  }
  func step(_ delta: Int) {
    guard !ids.isEmpty else { return }
    let i = selected.first.flatMap { ids.firstIndex(of: $0) } ?? 0
    selected = [ids[(i + delta + ids.count) % ids.count]]
  }
  func filter() {
    let spec = SearchSpec(query)
    items =
      recursive || (query.isEmpty && kind == .all)
      ? source
      : source.filter {
        (kind == .all || $0.kind == kind) && spec.matchesName($0.id) && spec.matchesMetadata($0)
      }
    sections = group.sections(items)
    if group != .none { items = sections.flatMap(\.entries) }
    ids = items.map(\.id)
    if !selected.isEmpty { selected.formIntersection(ids) }
    if mode == .gallery && selected.isEmpty, let first = ids.first { selected = [first] }
  }
  var hidden = false { didSet { reload() } }
  var order = Order.name { didSet { reload() } }
  var reverse = false { didSet { reload() } }

  var loading = false
  var problem: String?
  var preview: URL?
  @ObservationIgnored nonisolated(unsafe) var job: Task<Void, Never>?
  @ObservationIgnored nonisolated(unsafe) var watcher: DispatchSourceFileSystemObject?
  init(_ u: URL) {
    url = u
    if u.lastPathComponent == "Downloads" || u == home {
      mode = .grid
      group = .modified
    }
    watch()
    reload()
  }
  deinit {
    watcher?.cancel()
    job?.cancel()
  }
  func watch() {
    watcher?.cancel()
    let fd = Darwin.open(url.path, O_EVTONLY)
    guard fd >= 0 else { return }
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
    source.setCancelHandler { Darwin.close(fd) }
    source.setEventHandler { [weak self] in self?.reload() }
    source.resume()
    watcher = source
  }
  func go(_ u: URL, record: Bool = true) {
    if record && u != url {
      back.append(url)
      forward = []
    }
    url = u
    tagChoices = []
    selected = []
    source = []
    items = []
    ids = []
    preview = nil
    query = ""
    if kind != .all { kind = .all }
    if !recursive { reload() }
    watch()
  }
  func history(_ previous: Bool) {
    if previous, let u = back.popLast() {
      forward.append(url)
      go(u, record: false)
    } else if !previous, let u = forward.popLast() {
      back.append(url)
      go(u, record: false)
    }
  }
  func reload() {
    job?.cancel()
    loading = true
    problem = nil
    let root = url
    let q = recursive ? query : ""
    let spec = SearchSpec(q)
    let scope = kind
    let deep = recursive && (!q.isEmpty || scope != .all)
    let show = hidden
    let by = order
    let rev = reverse
    job = Task.detached(priority: .userInitiated) { [weak self] in
      do {
        if deep { try await Task.sleep(nanoseconds: 220_000_000) }
        var opts: FileManager.DirectoryEnumerationOptions = show ? [] : [.skipsHiddenFiles]
        opts.insert(.skipsPackageDescendants)
        var rows = [Entry]()
        var warning: String?
        if !deep {
          for u in try fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: Entry.keys, options: opts)
          {
            try Task.checkCancellation()
            rows.append(Entry(u))
          }
        } else if let files = fm.enumerator(
          at: root, includingPropertiesForKeys: Entry.keys, options: opts,
          errorHandler: { _, _ in
            warning = "Some folders could not be searched"
            return true
          })
        {
          while let u = files.nextObject() as? URL {
            try Task.checkCancellation()
            if spec.matchesName(u) {
              let e = Entry(u)
              if (scope == .all || scope == e.kind) && spec.matchesMetadata(e) { rows.append(e) }
            }
            if rows.count >= 3000 {
              warning = "Showing first 3,000 matches"
              break
            }
          }
        }
        rows.sort { a, b in
          if a.folder != b.folder { return a.folder }
          if by == .date && a.date != b.date { return rev ? a.date < b.date : a.date > b.date }
          if by == .size && a.bytes != b.bytes {
            return rev ? a.bytes < b.bytes : a.bytes > b.bytes
          }
          return a.name.localizedStandardCompare(b.name)
            == (rev ? .orderedDescending : .orderedAscending)
        }
        await self?.finish(rows, warning)
      } catch { await self?.finish([], error.localizedDescription) }
    }
  }
  func finish(_ rows: [Entry], _ message: String?) {
    guard !Task.isCancelled else { return }
    tagChoices = Set(rows.flatMap(\.tags))
    source = rows
    filter()
    problem = message
    loading = false

  }
}
func transfer(_ urls: [URL], to target: URL, move: Bool) throws {
  for u in urls {
    let dest = target.appendingPathComponent(u.lastPathComponent)
    let parent = target.resolvingSymlinksInPath().standardizedFileURL.path
    let src = u.resolvingSymlinksInPath().standardizedFileURL.path
    if parent == src || parent.hasPrefix(src + "/") || src == "/" {
      throw CocoaError(.fileWriteInvalidFileName)
    }
    if move { try fm.moveItem(at: u, to: dest) } else { try fm.copyItem(at: u, to: dest) }
  }
}
@MainActor @Observable final class Desk {
  var previousLayout: Layout?
  var commandsOpen = false
  var tabs: [Pane]
  init(_ url: URL = home) { tabs = [Pane(url)] }
  var spawn: ((URL) -> Void)?
  func syncPreferences() {
    pins = UserDefaults.standard.stringArray(forKey: "pins") ?? []
    haptics = !UserDefaults.standard.bool(forKey: "muteHaptics")
  }
  var index = 0
  var right: Pane?
  var onRight = false
  var left: Pane { tabs[index] }
  var current: Pane { onRight ? right ?? left : left }
  var other: Pane? { onRight ? left : right }
  var pins = UserDefaults.standard.stringArray(forKey: "pins") ?? [] {
    didSet { UserDefaults.standard.set(pins, forKey: "pins") }
  }
  var busy = false
  var pending = [Work]()
  var activity = ""
  static var sharedCut: Int?
  var cutVersion: Int? {
    get { Self.sharedCut }
    set { Self.sharedCut = newValue }
  }
  func markCut(_ selection: Set<URL>) {
    guard
      let urls = NSPasteboard.general.readObjects(
        forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
      Set(urls.map(\.path)) == Set(selection.map(\.path))
    else { return }
    cutVersion = NSPasteboard.general.changeCount
  }
  var shelf = [URL]()
  func collect(_ urls: Set<URL>) {
    let incoming = urls.subtracting(shelf).sorted {
      $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
    }
    if !incoming.isEmpty {
      shelf.append(contentsOf: incoming)
      tick()
    }
  }
  var closed = [URL]()
  var undoStack = [Reversal]()
  var pathID: UUID?
  var showSidebar = true
  var haptics = !UserDefaults.standard.bool(forKey: "muteHaptics") {
    didSet { UserDefaults.standard.set(!haptics, forKey: "muteHaptics") }
  }
  func tick() {
    if haptics {
      NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
  }
  func reopen() { if let u = closed.popLast() { tab(u) } }
  var searchID: UUID?
  func tab(_ u: URL) {
    tabs.append(Pane(u))
    index = tabs.count - 1
    onRight = false
  }
  func close(_ i: Int) {
    if tabs.count == 1 {
      NSApp.keyWindow?.performClose(nil)
      return
    }
    closed.append(tabs[i].url)
    if closed.count > 20 { closed.removeFirst() }
    tabs.remove(at: i)
    if index > i || index == tabs.count { index -= 1 }
    onRight = false
  }
  func split() {
    tick()
    right = right == nil ? Pane(current.url) : nil
    onRight = false
  }
  func open(_ u: URL) {
    if Entry(u).folder {
      current.go(u)
    } else if !NSWorkspace.shared.open(u) {
      message("Unable to open " + u.lastPathComponent)
    }
  }
  func message(_ s: String) {
    let a = NSAlert()
    a.messageText = s
    a.runModal()
  }
  func prompt(_ title: String, _ value: String) -> String? {
    let a = NSAlert()
    a.messageText = title
    let field = NSTextField(string: value)
    field.frame = NSRect(x: 0, y: 0, width: 360, height: 24)
    a.accessoryView = field
    a.addButton(withTitle: "OK")
    a.addButton(withTitle: "Cancel")
    a.window.initialFirstResponder = field
    return a.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
  }
  func path() {
    guard let s = prompt("Go to Folder", current.url.path + "/") else { return }
    let u = URL(fileURLWithPath: (s as NSString).expandingTildeInPath, relativeTo: current.url)
      .standardizedFileURL
    if Entry(u).folder { current.go(u) } else { message("Folder unavailable") }
  }
  func name(_ old: URL? = nil) {
    let p = current
    guard
      let s = prompt(
        old == nil ? "New Folder" : "Rename", old?.lastPathComponent ?? "Untitled Folder")
    else { return }
    guard !s.isEmpty, !s.contains("/"), s != ".", s != ".." else {
      message("Choose a valid name")
      return
    }
    let dest = (old?.deletingLastPathComponent() ?? p.url).appendingPathComponent(s)
    do {
      if let old {
        try fm.moveItem(at: old, to: dest)
        remember([Reversal(old, dest)])
      } else {
        try fm.createDirectory(at: dest, withIntermediateDirectories: false)
      }
      tick()
      p.selected = [URL(fileURLWithPath: dest.path)]
      p.reload()
    } catch { message(error.localizedDescription) }
  }
  func run(_ title: String = "Working", _ action: @escaping @Sendable () throws -> Void) {
    queue(title) { _ in try action() }
  }
  func remember(_ changes: [Reversal]) {
    undoStack.append(contentsOf: changes)
    if undoStack.count > 100 { undoStack.removeFirst(undoStack.count - 100) }
  }
  func queue(_ title: String, _ action: @escaping @Sendable (inout [Reversal]) throws -> Void) {
    pending.append(Work(title: title, action: action))
    guard !busy else { return }
    busy = true
    Task {
      while !pending.isEmpty {
        let next = pending.removeFirst()
        activity = next.title
        let (changes, error) = await Task.detached(priority: .userInitiated) { next.execute() }
          .value
        remember(changes)
        if let error { message(next.title + " — " + error) }
      }
      busy = false
      activity = ""
      for p in tabs + [right].compactMap({ $0 })
      where !p.query.isEmpty || p.id == current.id || p.id == other?.id { p.reload() }
      tick()
    }
  }
  func undoFile() {
    guard !busy, let step = undoStack.popLast() else { return }
    queue("Restoring " + step.old.lastPathComponent) { changes in
      do { try step.restore() } catch {
        changes.append(step)
        throw error
      }
    }
  }
  func send(_ urls: [URL], _ dest: URL, _ move: Bool) {
    guard !urls.isEmpty else { return }
    queue((move ? "Moving " : "Copying ") + String(urls.count) + " → " + dest.lastPathComponent) {
      changes in
      for u in urls {
        try transfer([u], to: dest, move: move)
        if move { changes.append(Reversal(u, dest.appendingPathComponent(u.lastPathComponent))) }
      }
    }
  }
  func trash() {
    let urls = Array(current.selected)
    guard !urls.isEmpty else { return }
    let a = NSAlert()
    a.messageText = "Move \(urls.count) item(s) to Trash?"
    a.addButton(withTitle: "Cancel")
    a.addButton(withTitle: "Move to Trash")
    if a.runModal() == .alertSecondButtonReturn {
      queue("Moving to Trash") { changes in
        for u in urls {
          var out: NSURL?
          try fm.trashItem(at: u, resultingItemURL: &out)
          if let out { changes.append(Reversal(u, out as URL)) }
        }
      }
    }
  }
  func copy(_ cut: Bool = false) {
    guard !current.selected.isEmpty else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects(Array(current.selected) as [NSURL])
    cutVersion = cut ? NSPasteboard.general.changeCount : nil
  }
  func paste(_ move: Bool) {
    let dest = current.url
    if let urls = NSPasteboard.general.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
    {
      let cutting = cutVersion == NSPasteboard.general.changeCount
      cutVersion = nil
      send(urls, dest, move || cutting)
    }
  }
  func across(_ move: Bool) {
    guard let dest = other?.url else { return }
    let urls = Array(current.selected)
    send(urls, dest, move)
  }
  func handler(_ restore: Bool) {
    let app =
      restore
      ? URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app") : Bundle.main.bundleURL
    NSWorkspace.shared.setDefaultApplication(at: app, toOpen: UTType.folder) { error in
      DispatchQueue.main.async {
        self.message(
          error?.localizedDescription ?? "Default folder app set to "
            + app.deletingPathExtension().lastPathComponent)
      }
    }
  }
}

struct Work: Sendable {
  let title: String
  let action: @Sendable (inout [Reversal]) throws -> Void
  func execute() -> ([Reversal], String?) {
    var changes = [Reversal]()
    do {
      try action(&changes)
      return (changes, nil)
    } catch { return (changes, error.localizedDescription) }
  }
}
struct Reversal: Sendable {
  let old: URL
  let new: URL
  let identity: String?
  static func identityOf(_ u: URL) -> String? {
    guard let a = try? fm.attributesOfItem(atPath: u.path), let dev = a[.systemNumber],
      let inode = a[.systemFileNumber]
    else { return nil }
    return "\(dev):\(inode)"
  }
  init(_ old: URL, _ new: URL) {
    self.old = old
    self.new = new
    identity = Self.identityOf(new)
  }
  func restore() throws {
    guard identity != nil, Self.identityOf(new) == identity else {
      throw CocoaError(.fileReadNoSuchFile)
    }
    try fm.moveItem(at: new, to: old)
  }
}

extension Desk {
  func file() {
    let p = current
    guard let n = prompt("New File", "Untitled.txt") else { return }
    guard !n.isEmpty, n != ".", n != "..", !n.contains("/") else {
      message("Choose a valid filename")
      return
    }
    let dest = p.url.appendingPathComponent(n)
    do {
      try Data().write(to: dest, options: .withoutOverwriting)
      p.selected = [dest]
      p.reload()
      tick()
    } catch { message(error.localizedDescription) }
  }
  func terminal() {
    guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
    else { return }
    NSWorkspace.shared.open([current.url], withApplicationAt: app, configuration: .init()) {
      _, error in
      if let error { DispatchQueue.main.async { self.message(error.localizedDescription) } }
    }
  }
  func duplicate(_ urls: Set<URL>) {
    guard !urls.isEmpty else { return }
    run("Duplicating \(urls.count)") {
      for u in urls {
        let ext = Entry(u).folder ? "" : u.pathExtension
        let stem = ext.isEmpty ? u.lastPathComponent : u.deletingPathExtension().lastPathComponent
        var i = 1
        while true {
          let name = stem + " copy" + (i == 1 ? "" : " \(i)") + (ext.isEmpty ? "" : "." + ext)
          let dest = u.deletingLastPathComponent().appendingPathComponent(name)
          if (try? fm.attributesOfItem(atPath: dest.path)) == nil {
            try fm.copyItem(at: u, to: dest)
            break
          }
          i += 1
        }
      }
    }
  }
  func compare() {
    guard let r = right else { return }
    guard left.kind == .all, r.kind == .all, !left.loading, !r.loading, left.query.isEmpty,
      r.query.isEmpty, left.hidden == r.hidden,
      left.problem == nil, r.problem == nil
    else {
      message("Clear filters, match hidden file settings and wait for both folders to load.")
      return
    }
    let a = Set(left.items.map(\.name))
    let b = Set(r.items.map(\.name))
    left.selected = Set(left.items.filter { !b.contains($0.name) }.map(\.id))
    r.selected = Set(r.items.filter { !a.contains($0.name) }.map(\.id))
    tick()
    if a == b { message("All visible names match. File contents were not compared.") }
  }
  func batch(_ urls: Set<URL>) {
    guard urls.count > 1,
      let prefix = prompt("Number files in view order • keep extensions", "Item")
    else { return }
    guard !prefix.isEmpty, !prefix.contains("/") else {
      message("Choose a valid prefix")
      return
    }
    let entries = current.items.filter { urls.contains($0.id) }
    let pairs = entries.enumerated().map { i, e in
      let suffix = e.folder || e.id.pathExtension.isEmpty ? "" : "." + e.id.pathExtension
      return (
        e.id,
        e.id.deletingLastPathComponent().appendingPathComponent(
          prefix + String(format: " %03d", i + 1) + suffix)
      )
    }
    let alert = NSAlert()
    alert.messageText = "Rename \(pairs.count) items?"
    alert.informativeText = pairs.prefix(6).map {
      $0.0.lastPathComponent + " → " + $0.1.lastPathComponent
    }.joined(separator: "\n")
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Rename")
    guard alert.runModal() == .alertSecondButtonReturn else { return }
    queue("Renaming files") { changes in
      for (u, v) in pairs where u.path != v.path && fm.fileExists(atPath: v.path) {
        throw CocoaError(.fileWriteFileExists)
      }
      for (u, v) in pairs where u.path != v.path {
        try fm.moveItem(at: u, to: v)
        changes.append(Reversal(u, v))
      }
    }
  }
}
