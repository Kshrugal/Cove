import Foundation

@main struct Tests {
  @MainActor static func main() async throws {
    let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let a = base.appendingPathComponent("A")
    let b = base.appendingPathComponent("B")
    for u in [a, b] { try fm.createDirectory(at: u, withIntermediateDirectories: true) }
    defer { try? fm.removeItem(at: base) }
    let f = a.appendingPathComponent("sample.txt")
    let copy = b.appendingPathComponent("sample.txt")
    try Data("original".utf8).write(to: f)
    try transfer([f], to: b, move: false)
    try Data("changed".utf8).write(to: f)
    do {
      try transfer([f], to: b, move: true)
      fatalError("Collision accepted")
    } catch {}
    let contents = try Data(contentsOf: copy)
    precondition(contents == Data("original".utf8))
    do {
      try transfer([base], to: a, move: false)
      fatalError("Recursive copy accepted")
    } catch {}
    try transfer([f], to: base, move: true)
    precondition(!fm.fileExists(atPath: f.path))
    let p = Pane(base)
    p.query = "sample"
    for _ in 0..<100 where p.loading { try await Task.sleep(nanoseconds: 20_000_000) }
    precondition(p.items.count == 1)
    p.recursive = true
    for _ in 0..<100 where p.loading { try await Task.sleep(nanoseconds: 20_000_000) }
    precondition(p.items.count == 2)
    let moved = base.appendingPathComponent("sample.txt")
    let restore = Reversal(f, moved)
    try restore.restore()
    precondition(fm.fileExists(atPath: f.path))
    let desk = Desk()
    desk.tabs = [Pane(a)]
    desk.duplicate([f])
    desk.duplicate([f])
    for _ in 0..<100 where desk.busy { try await Task.sleep(nanoseconds: 20_000_000) }
    let second = a.appendingPathComponent("sample copy 2.txt")
    precondition(fm.fileExists(atPath: second.path))
    desk.send([second], b, true)
    for _ in 0..<100 where desk.busy { try await Task.sleep(nanoseconds: 20_000_000) }
    precondition(!fm.fileExists(atPath: second.path))
    desk.undoFile()
    for _ in 0..<100 where desk.busy { try await Task.sleep(nanoseconds: 20_000_000) }
    precondition(fm.fileExists(atPath: second.path))
    desk.tab(b)
    desk.close(1)
    desk.reopen()
    precondition(desk.current.url == b)
    p.go(a)
    p.history(true)
    precondition(p.url == base)
    p.history(false)
    precondition(p.url == a)
    let spec = SearchSpec("SaM ext:txt,pdf max:1 days:7")
    precondition(spec.matchesName(f) && spec.matchesMetadata(Entry(f)))
    precondition(!SearchSpec("ext:jpg").matchesName(f))
    precondition(!SearchSpec("min:1").matchesMetadata(Entry(f)))
    let imageURL = b.appendingPathComponent("Photo.JPG")
    try Data().write(to: imageURL)
    let media = Pane(base)
    media.recursive = true
    media.kind = .image
    for _ in 0..<100 where media.loading { try await Task.sleep(nanoseconds: 20_000_000) }
    precondition(
      media.items.count == 1
        && media.items[0].id.resolvingSymlinksInPath().path
          == imageURL.resolvingSymlinksInPath().path
    )
    media.mode = .gallery
    precondition(media.selected.count == 1)
    media.kind = .all
    media.query = "ext:txt"
    for _ in 0..<100 where media.loading { try await Task.sleep(nanoseconds: 20_000_000) }
    precondition(media.items.count >= 3)
    let initial = media.selected
    media.step(1)
    precondition(media.selected != initial)
    media.step(-1)
    precondition(media.selected == initial)
    desk.collect([imageURL])
    desk.collect([imageURL, f])
    precondition(desk.shelf.count == 2)
    let independent = Desk(base)
    precondition(
      independent.shelf.isEmpty && independent.current.url == base && desk.current.url == b)
    let snapshot = Layout("Trial", desk)
    let decoded = try JSONDecoder().decode(Layout.self, from: JSONEncoder().encode(snapshot))
    decoded.restore(independent)
    precondition(
      independent.current.url == desk.current.url && independent.tabs.count == desk.tabs.count)
    let now = Date()
    try fm.setAttributes(
      [.modificationDate: Calendar.current.date(byAdding: .day, value: -1, to: now)!],
      ofItemAtPath: imageURL.path)
    let entries = [Entry(f), Entry(imageURL)]
    precondition(Grouping.modified.sections(entries, now: now).map(\.id) == ["Today", "Yesterday"])
    precondition(Grouping.kind.sections(entries).count == 2)
    precondition(Grouping.size.sections(entries).first?.id == "Under 1 MB")
    let archive = a.appendingPathComponent("Example.zip")
    try makeArchive([f, second], to: archive)
    let archiveBytes = try Data(contentsOf: archive)
    let header = archiveBytes.prefix(2)
    precondition(header == Data("PK".utf8))
    do {
      try makeArchive([f], to: archive)
      fatalError("Overwrote archive")
    } catch {}
    let missing = a.appendingPathComponent("missing.txt")
    let partial = a.appendingPathComponent("partial.zip")
    do {
      try makeArchive([f, missing], to: partial)
      fatalError("Partial archive accepted")
    } catch {}
    precondition(!fm.fileExists(atPath: partial.path))
    let odd = a.appendingPathComponent("-[test] space.txt")
    try Data("literal".utf8).write(to: odd)
    let literal = a.appendingPathComponent("literal.zip")
    try makeArchive([odd], to: literal)
    let check = Process()
    check.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    check.arguments = ["-Z1", literal.path]
    let output = Pipe()
    check.standardOutput = output
    try check.run()
    let names = output.fileHandleForReading.readDataToEndOfFile()
    check.waitUntilExit()
    precondition(
      check.terminationStatus == 0
        && String(decoding: names, as: UTF8.self) == odd.lastPathComponent + "\n")
    let original = try Data(contentsOf: archive)
    precondition(original == archiveBytes)
    let special = "Work %20: Summer"
    precondition(SearchSpec(SearchSpec.tagQuery(special)).tag == special.lowercased())
    if CommandLine.arguments.contains("--tags") {
      try updateTag("Client", f)
      try updateTag("Review", f)
      precondition(SearchSpec("tag:review").matchesMetadata(Entry(f)))
      precondition(!SearchSpec("tag:view").matchesMetadata(Entry(f)))
      try updateTag("Client", f, remove: true)
      precondition(Entry(URL(fileURLWithPath: f.path)).tags == ["Review"])
    }
    print("Workspace restoration, grouped browsing and ZIP creation passed")
    print("Search predicates, media filtering, gallery, shelf and window isolation passed")
    print(
      "Copy, move, collision, recursion, filter, search, queue, duplicate, undo, tabs and history passed"
    )
  }
}
