import Foundation

enum Grouping: String, CaseIterable, Codable {
  case none = "None"
  case modified = "Date Modified"
  case kind = "Kind"
  case size = "Size"
  func sections(_ entries: [Entry], now: Date = Date()) -> [FileSection] {
    guard self != .none else { return [FileSection(id: "", entries: entries)] }
    let cal = Calendar.current
    let start = cal.startOfDay(for: now)
    let yesterday = cal.date(byAdding: .day, value: -1, to: start)!
    let week = cal.date(byAdding: .day, value: -7, to: start)!
    let month = cal.date(byAdding: .day, value: -30, to: start)!
    let dates = ["Today", "Yesterday", "Previous 7 Days", "Previous 30 Days", "Older"]
    let sizes = ["Folders", "Over 1 GB", "100 MB – 1 GB", "1 – 100 MB", "Under 1 MB"]
    let buckets = Dictionary(grouping: entries) { e -> String in
      switch self {
      case .none: return ""
      case .modified:
        if e.date >= start { return dates[0] }
        if e.date >= yesterday { return dates[1] }
        if e.date >= week { return dates[2] }
        return e.date >= month ? dates[3] : dates[4]
      case .kind: return e.kind.rawValue
      case .size:
        if e.folder { return sizes[0] }
        if e.bytes > 1_000_000_000 { return sizes[1] }
        if e.bytes >= 100_000_000 { return sizes[2] }
        return e.bytes >= 1_000_000 ? sizes[3] : sizes[4]
      }
    }
    let order = self == .modified ? dates : self == .size ? sizes : buckets.keys.sorted()
    return order.compactMap { title in buckets[title].map { FileSection(id: title, entries: $0) } }
  }
}
struct FileSection: Identifiable {
  let id: String
  let entries: [Entry]
}

struct PaneSettings: Codable {
  var url: URL
  var mode: DisplayMode
  var group: Grouping
  var thumb: Double
  var sort: Order
  var reverse: Bool
  var showHidden: Bool
  var kind: Kind
  var query: String
  var recursive: Bool
  @MainActor init(_ pane: Pane) {
    url = pane.url
    mode = pane.mode
    group = pane.group
    thumb = pane.thumb
    sort = pane.order
    reverse = pane.reverse
    showHidden = pane.hidden
    kind = pane.kind
    query = pane.query
    recursive = pane.recursive
  }
  @MainActor func makePane() -> Pane {
    let pane = Pane(url)
    pane.mode = mode
    pane.group = group
    pane.thumb = thumb
    if pane.order != sort { pane.order = sort }
    if reverse { pane.reverse = true }
    if showHidden { pane.hidden = true }
    pane.kind = kind
    if recursive { pane.recursive = true }
    if !query.isEmpty { pane.query = query }
    return pane
  }
}
struct Layout: Codable, Identifiable {
  let id: UUID
  let name: String
  let tabs: [PaneSettings]
  let index: Int
  let right: PaneSettings?
  let onRight: Bool
  @MainActor init(_ name: String, _ d: Desk) {
    id = UUID()
    self.name = name
    tabs = d.tabs.map { PaneSettings($0) }
    index = d.index
    right = d.right.map { PaneSettings($0) }
    onRight = d.onRight
  }
  @MainActor func restore(_ d: Desk) {
    guard tabs.indices.contains(index) else { return }
    d.index = 0
    d.tabs = tabs.map { $0.makePane() }
    d.index = index
    d.right = right?.makePane()
    d.onRight = onRight && right != nil
  }
}
@MainActor @Observable final class Layouts {
  static let shared = Layouts()
  private let key = "savedLayouts.v1"
  private let defaults: UserDefaults
  var values: [Layout] {
    didSet { if let data = try? JSONEncoder().encode(values) { defaults.set(data, forKey: key) } }
  }
  init(_ defaults: UserDefaults = .standard) {
    self.defaults = defaults
    values =
      (try? JSONDecoder().decode([Layout].self, from: defaults.data(forKey: key) ?? Data())) ?? []
  }
  func save(_ d: Desk) {
    guard
      let name = d.prompt("Save workspace", d.current.url.lastPathComponent)?.trimmingCharacters(
        in: .whitespacesAndNewlines), !name.isEmpty
    else { return }
    if values.contains(where: { $0.name == name }) {
      d.message("That name is already in use.")
      return
    }
    values.append(Layout(name, d))
    d.tick()
  }
}

extension Desk {
  func restoreLayout(_ layout: Layout) {
    previousLayout = Layout("Previous", self)
    layout.restore(self)
    tick()
  }
  func changeTag(_ tag: String, urls: Set<URL>, remove: Bool = false) {
    let label = tag.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !label.isEmpty, !label.contains("\n") else { return }
    run("Updating tags") {
      for url in urls { try updateTag(label, url, remove: remove) }
    }
  }
  func zip(_ urls: Set<URL>) {
    guard let first = urls.first else { return }
    let root = first.deletingLastPathComponent()
    guard urls.allSatisfy({ $0.deletingLastPathComponent().path == root.path }) else {
      message("Select items in one folder to make a ZIP.")
      return
    }
    let name = urls.count == 1 ? first.lastPathComponent + ".zip" : "Archive.zip"
    guard let result = prompt("Create ZIP archive", name), !result.isEmpty, !result.contains("/"),
      result != ".", result != ".."
    else { return }
    let target = root.appendingPathComponent(
      result.lowercased().hasSuffix(".zip") ? result : result + ".zip")
    run("Compressing files") { try makeArchive(urls, to: target) }
  }
}
func updateTag(_ name: String, _ file: URL, remove: Bool = false) throws {
  let url = URL(fileURLWithPath: file.path)
  let values = try url.resourceValues(forKeys: [.tagNamesKey])
  var tags = values.tagNames ?? []
  if remove { tags.removeAll { $0 == name } } else if !tags.contains(name) { tags.append(name) }
  try (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
}
func makeArchive(_ files: Set<URL>, to target: URL) throws {
  let root = target.deletingLastPathComponent()
  guard !files.isEmpty, files.allSatisfy({ $0.deletingLastPathComponent().path == root.path })
  else { throw CocoaError(.fileWriteInvalidFileName) }
  let temp = root.appendingPathComponent(".cove-" + UUID().uuidString, isDirectory: true)
  try fm.createDirectory(at: temp, withIntermediateDirectories: false)
  defer { try? fm.removeItem(at: temp) }
  let archive = temp.appendingPathComponent("items.zip")
  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
  process.currentDirectoryURL = root
  // Fail closed on missing inputs. File names are literal, even if they include glob characters.
  process.environment = ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"]
  process.arguments =
    ["-qry", "-nw", "-MM", archive.path] + files.map { "./" + $0.lastPathComponent }.sorted()
  process.standardInput = FileHandle.nullDevice
  process.standardOutput = FileHandle.nullDevice
  try process.run()
  process.waitUntilExit()
  guard process.terminationReason == .exit, process.terminationStatus == 0 else {
    throw NSError(
      domain: "Cove.Archive", code: Int(process.terminationStatus),
      userInfo: [
        NSLocalizedDescriptionKey:
          "ZIP creation failed. Check that all selected files are still available and readable, and that there is enough disk space."
      ])
  }
  try fm.moveItem(at: archive, to: target)
}
