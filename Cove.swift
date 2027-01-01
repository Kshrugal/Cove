import QuickLook
import SwiftUI

let teal = Color(red: 0.35, green: 0.55, blue: 1)
@MainActor let windows = Windows.shared
class Delegate: NSObject, NSApplicationDelegate {
  func application(_ application: NSApplication, open urls: [URL]) {
    for u in urls where Entry(u).folder {
      if let d = windows.front { d.tab(u) } else { windows.incoming.append(u) }
    }
    (NSApp.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain }))?.makeKeyAndOrderFront(
      nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    !windows.running
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if windows.running {
      windows.desks.allObjects.first?.message("Wait for the file operation to finish.")
      return .terminateCancel
    }
    return .terminateNow
  }
}
@MainActor private let emptyDesk = Desk()
@main struct Cove: App {
  @NSApplicationDelegateAdaptor(Delegate.self) var delegate
  @Environment(\.openWindow) var openWindow
  @AppStorage("thumbnails") var thumbnails = true
  var desk: Desk { windows.front ?? emptyDesk }
  var body: some Scene {

    WindowGroup("Cove", id: "main", for: Destination.self) { $route in
      Workspace(route?.folder ?? home)
    }.defaultSize(width: 1100, height: 710).windowStyle(.hiddenTitleBar)
      .commands {
        CommandGroup(after: .appSettings) {
          Toggle("Show Thumbnails", isOn: $thumbnails)
          Toggle("Trackpad Haptics", isOn: Bindable(desk).haptics)
          Button("Use Cove for Folders…") { desk.handler(false) }
          Button("Restore Finder for Folders…") { desk.handler(true) }
        }
        CommandGroup(replacing: .newItem) {
          Button("New Window") { openWindow(value: Destination(folder: desk.current.url)) }
            .keyboardShortcut("n")
          Button("New File…") { desk.file() }.keyboardShortcut("n", modifiers: [.command, .option])
          Button("Reopen Closed Tab") { desk.reopen() }.keyboardShortcut(
            "t", modifiers: [.command, .shift])
          Button("New Tab") { desk.tab(desk.current.url) }.keyboardShortcut("t")
          Button("Close Tab") { desk.close(desk.index) }.keyboardShortcut("w")
          Button("New Folder") { desk.name() }.keyboardShortcut("n", modifiers: [.command, .shift])
          Button("Open Selection") { if let u = desk.current.selected.first { desk.open(u) } }
            .keyboardShortcut("o")
          Button("Rename…") { if let u = desk.current.selected.first { desk.name(u) } }
            .keyboardShortcut("r", modifiers: [.command, .shift])
          Button("Move to Trash…") { desk.trash() }.keyboardShortcut(.delete)
        }
        CommandMenu("Tools") {
          Button("Find Action…") { desk.commandsOpen.toggle() }.keyboardShortcut("k")
          Button("Save Workspace…") { Layouts.shared.save(desk) }.keyboardShortcut(
            "s", modifiers: [.option, .command])
          Button("Compress…") { desk.zip(desk.current.selected) }.disabled(
            desk.current.selected.isEmpty)
          Button("Invert Selection") {
            desk.current.selected = Set(desk.current.ids).subtracting(desk.current.selected)
          }.keyboardShortcut("i", modifiers: [.command, .shift])
          Divider()
          Button("Undo Last Move, Rename or Trash") { desk.undoFile() }.keyboardShortcut(
            "z", modifiers: [.command, .option]
          ).disabled(desk.busy || desk.undoStack.isEmpty)
          Button("Add to File Shelf") { desk.collect(desk.current.selected) }.keyboardShortcut(
            "b", modifiers: [.command, .shift])
          Button("Duplicate") { desk.duplicate(desk.current.selected) }.keyboardShortcut("d")
          Button("Number Selected Items…") { desk.batch(desk.current.selected) }.disabled(
            desk.current.selected.count < 2)
          Button("Move Clipboard Items Here") { desk.paste(true) }.keyboardShortcut(
            "v", modifiers: [.command, .option])
          Button("Open in Terminal") { desk.terminal() }.keyboardShortcut(
            "t", modifiers: [.command, .option])
          Button("Select Names Unique to Each Pane") { desk.compare() }.disabled(desk.right == nil)
          Button("Toggle Sidebar") { desk.showSidebar.toggle() }.keyboardShortcut(
            "s", modifiers: [.command, .control])
        }
        CommandMenu("Display") {
          Button("List") { desk.current.mode = .list }.keyboardShortcut("1")
          Button("Thumbnails") { desk.current.mode = .grid }.keyboardShortcut("2")
          Button("Gallery") { desk.current.mode = .gallery }.keyboardShortcut("3")
          Button("Inspector") { desk.current.inspector.toggle() }.keyboardShortcut("i")
          Button("Next Tab") {
            desk.index = (desk.index + 1) % desk.tabs.count
            desk.onRight = false
          }.keyboardShortcut("]", modifiers: [.command, .shift])
          Button("Previous Tab") {
            desk.index = (desk.index + desk.tabs.count - 1) % desk.tabs.count
            desk.onRight = false
          }.keyboardShortcut("[", modifiers: [.command, .shift])
        }
        CommandMenu("Navigate") {
          Button("Back") { desk.current.history(true) }.keyboardShortcut("[")
          Button("Forward") { desk.current.history(false) }.keyboardShortcut("]")
          Button("Parent Folder") { desk.current.go(desk.current.url.deletingLastPathComponent()) }
            .keyboardShortcut(.upArrow)
          Button("Go to Folder…") { desk.path() }.keyboardShortcut(
            "g", modifiers: [.command, .shift])
          Button("Edit Path") { desk.pathID = desk.current.id }.keyboardShortcut("l")
          Button("Filter This Folder") {
            if desk.current.recursive { desk.current.recursive = false }
            desk.searchID = desk.current.id
          }.keyboardShortcut("f")
          Button("Search Subfolders") {
            desk.current.recursive = true
            desk.searchID = desk.current.id
          }.keyboardShortcut("f", modifiers: [.command, .shift])
          Button("Refresh") { desk.current.reload() }.keyboardShortcut("r")
          Button("Toggle Hidden Files") { desk.current.hidden.toggle() }.keyboardShortcut(
            ".", modifiers: [.command, .shift])
          Button("Toggle Split View") { desk.split() }.keyboardShortcut(
            "s", modifiers: [.command, .shift])
        }
      }
  }
}
@MainActor func tool(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View
{
  Button(action: action) {
    Image(systemName: symbol).frame(width: 29, height: 29).contentShape(Rectangle())
  }.buttonStyle(TapStyle()).lift(1.075).help(title).accessibilityLabel(title)
}
struct Browser: View {
  @Bindable var d: Desk
  @Environment(\.accessibilityReduceMotion) var reduced
  @Namespace var slide
  let locations = [
    ("Desktop", "menubar.dock.rectangle"), ("Documents", "doc"), ("Downloads", "arrow.down.circle"),
    ("Pictures", "photo"), ("Movies", "film"), ("Music", "music.note"),
  ]
  func place(_ u: URL, _ label: String, _ icon: String) -> some View {
    Button {
      d.current.go(u)
    } label: {
      HStack(spacing: 10) {
        Image(systemName: icon).symbolVariant(.fill).foregroundStyle(.secondary).frame(width: 18)
        Text(label).lineLimit(1)
        Spacer()
      }
      .padding(.horizontal, 11).frame(height: 35).background {
        if d.current.url.path == u.path {
          RoundedRectangle(cornerRadius: 10).fill(.primary.opacity(0.08))
            .overlay(
              RoundedRectangle(cornerRadius: 10).strokeBorder(
                LinearGradient(
                  colors: [.white.opacity(0.43), .white.opacity(0.05), .white.opacity(0.20)],
                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.7)
            )
            .matchedGeometryEffect(
              id: d.pins.contains(u.path) && icon == "pin" ? "pinned" : "place", in: slide)
        }
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).lift(1.012).dropDestination(for: URL.self) { urls, _ in
      guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL }) else { return false }
      d.send(urls, u, false)
      return true
    }.contextMenu {
      Button("Open in New Tab") { d.tab(u) }
      Button("Open in New Window") { d.spawn?(u) }
      if d.pins.contains(u.path) { Button("Unpin") { d.pins.removeAll { $0 == u.path } } }
    }
  }
  func heading(_ s: String) -> some View {
    Text(s).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).padding(
      .leading, 9
    ).padding(.top, 17)
      .padding(.bottom, 4)
  }
  var body: some View {
    HStack(spacing: 0) {
      if d.showSidebar {
        VStack(alignment: .leading, spacing: 0) {
          ScrollView {
            VStack(alignment: .leading, spacing: 1) {
              heading("Favorites")
              place(home, "Home", "house")
              ForEach(locations, id: \.0) { pair in
                place(home.appendingPathComponent(pair.0), pair.0, pair.1)
              }
              place(URL(fileURLWithPath: "/Applications"), "Applications", "square.grid.2x2")
              if !d.pins.isEmpty {
                heading("Pinned")
                ForEach(d.pins, id: \.self) { path in
                  let u = URL(fileURLWithPath: path)
                  place(u, u.lastPathComponent, "pin")
                }
              }
              if !Layouts.shared.values.isEmpty {
                heading("Workspaces")
                ForEach(Layouts.shared.values) { item in
                  Button {
                    d.restoreLayout(item)
                  } label: {
                    HStack {
                      Label(item.name, systemImage: "rectangle.3.group")
                      Spacer()
                    }.lineLimit(1).padding(9).contentShape(Rectangle())
                  }.buttonStyle(.plain).lift()
                }
              }
              heading("Locations")
              place(URL(fileURLWithPath: "/"), "Macintosh HD", "internaldrive")
              place(URL(fileURLWithPath: "/Volumes"), "Volumes", "externaldrive")
              let cloud = home.appendingPathComponent(
                "Library/Mobile Documents/com~apple~CloudDocs")
              if fm.fileExists(atPath: cloud.path) { place(cloud, "iCloud Drive", "icloud") }
            }
          }
          Storage().padding(.vertical, 8)
          Button {
            d.current.hidden.toggle()
          } label: {
            Label(
              d.current.hidden ? "Hide hidden files" : "Show hidden files",
              systemImage: d.current.hidden ? "eye.slash" : "eye")
          }.buttonStyle(.plain).foregroundStyle(.secondary).padding(10)
        }.padding(.horizontal, 13).padding(.bottom, 6).frame(width: 215)
          .background(Color.black.opacity(0.23).ignoresSafeArea())
          .overlay(alignment: .trailing) { Divider() }.transition(
            .move(edge: .leading).combined(with: .opacity))
      }
      VStack(spacing: 0) {
        HStack(spacing: 5) {
          tool("sidebar.left", "Toggle sidebar") { d.showSidebar.toggle() }
          if d.tabs.count == 1 {
            if d.right == nil { NavigationPill(p: d.left) }
            Text(d.left.url.lastPathComponent).font(.system(size: 16, weight: .semibold)).lineLimit(
              1
            ).truncationMode(.middle).padding(.leading, 4)
            Spacer()
          } else {
            ScrollViewReader { proxy in
              ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                  ForEach(d.tabs) { p in
                    HStack(spacing: 5) {
                      Button {
                        d.index = d.tabs.firstIndex(where: { $0.id == p.id }) ?? 0
                        d.onRight = false
                      } label: {
                        Label(p.url.lastPathComponent, systemImage: "folder.fill").lineLimit(1)
                          .frame(
                            maxWidth: 150)
                      }.buttonStyle(.plain)
                      if d.tabs.count > 1 {
                        Button {
                          if let i = d.tabs.firstIndex(where: { $0.id == p.id }) { d.close(i) }
                        } label: {
                          Image(systemName: "xmark").font(.caption2)
                        }.buttonStyle(.plain)
                      }
                    }.padding(.horizontal, 12).frame(height: 32).background {
                      if p.id == d.left.id {
                        Capsule().fill(teal.opacity(0.20)).matchedGeometryEffect(
                          id: "tab", in: slide)
                      }
                    }.lift(1.02).help(p.url.path).id(p.id)
                  }
                }
              }.onChange(of: d.left.id) { _, id in proxy.scrollTo(id) }
            }
          }
          if d.busy {
            ProgressView().controlSize(.small)
            Text(d.activity + (d.pending.isEmpty ? "" : " +\(d.pending.count)")).font(.caption)
              .lineLimit(1).help(d.activity)
          }
          HStack(spacing: 2) {
            tool("command", "Find an action • ⌘K") { d.commandsOpen.toggle() }
            WorkspaceMenu(d: d)
            Shelf(d: d)
            GlassControls()
          }.padding(.horizontal, 6).padding(.vertical, 3).lens()
          HStack(spacing: 2) {
            tool("plus.rectangle.on.rectangle", "New window • ⌘N") { d.spawn?(d.current.url) }
            tool("plus", "New tab") { d.tab(d.current.url) }
            tool(d.current.inspector ? "sidebar.right" : "info.circle", "Inspector • ⌘I") {
              d.current.inspector.toggle()
            }
            Divider().frame(height: 20)
            if d.right != nil {
              tool("arrow.left.arrow.right", "Select names unique to each pane") { d.compare() }
            }
            tool(
              d.right == nil ? "rectangle.split.2x1" : "rectangle.split.2x1.fill",
              "Toggle split view"
            ) { d.split() }
          }.padding(.horizontal, 6).padding(.vertical, 3).lens()
        }.padding(.horizontal, 14).padding(.vertical, 5)
        GeometryReader { geo in
          HStack(spacing: 0) {
            Files(p: d.left, d: d).id(d.left.id)
            if let r = d.right {
              Divider()
              Files(p: r, d: d).id(r.id).transition(
                .scale(scale: 0.96, anchor: .trailing).combined(with: .opacity))
            }
            if d.current.inspector
              && ((d.right == nil && geo.size.width > 765) || geo.size.width > 1080)
            {
              Inspector(p: d.current).transition(.move(edge: .trailing).combined(with: .opacity))
            }
          }.overlay(alignment: .trailing) {
            if d.current.inspector && geo.size.width <= (d.right == nil ? 765 : 1080) {
              Inspector(p: d.current).background(
                .regularMaterial, in: RoundedRectangle(cornerRadius: 21))
            }
          }.animation(reduced ? nil : .snappy(duration: 0.2), value: d.current.inspector)
        }
      }
    }.background(Sea()).disabled(d.commandsOpen)
      .overlay {
        if d.commandsOpen {
          ZStack {
            Color.black.opacity(0.20).ignoresSafeArea().onTapGesture { d.commandsOpen = false }
            CommandPanel(d: d).transition(
              reduced ? .opacity : .scale(scale: 0.97).combined(with: .opacity))
          }
        }
      }
      .animation(reduced ? nil : .spring(duration: 0.21, bounce: 0.10), value: d.commandsOpen)
      .animation(reduced ? nil : .spring(duration: 0.24, bounce: 0.06), value: d.current.url)
      .animation(reduced ? nil : .spring(duration: 0.26, bounce: 0.12), value: d.showSidebar)
      .animation(reduced ? nil : .spring(duration: 0.26, bounce: 0.12), value: d.right?.id)
      .animation(reduced ? nil : .snappy(duration: 0.21), value: d.left.id)
  }
}
struct Files: View {
  @AppStorage("countHomeChildren") var countHomeChildren = false
  @Bindable var p: Pane
  @Bindable var d: Desk
  @FocusState var searching: Bool
  @Environment(\.accessibilityReduceMotion) var reduced
  @LocalState var address = ""
  @FocusState var editing: Bool
  @Namespace var modes
  func edit() {
    focus()
    address = p.url.path
    editing = true
  }
  var active: Bool { d.current.id == p.id }
  func focus() { d.onRight = d.right?.id == p.id }
  var crumbs: [URL] {
    var u = p.url
    var result = [u]
    while u.path != "/" && result.count < 4 {
      u = u.deletingLastPathComponent()
      result.insert(u, at: 0)
    }
    return result
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 1) {
        if d.tabs.count > 1 || d.right != nil { NavigationPill(p: p) }
        HStack {
          Button {
            p.recursive.toggle()
            d.tick()
          } label: {
            Image(
              systemName: p.recursive
                ? "folder.badge.magnifyingglass" : "line.3.horizontal.decrease.circle"
            ).foregroundStyle(teal)
          }.buttonStyle(.plain).help(p.recursive ? "Switch to instant filter" : "Search subfolders")
          TextField(p.recursive ? "Search subfolders" : "Filter", text: $p.query).textFieldStyle(
            .plain
          ).focused($searching)
          if !p.query.isEmpty {
            Button {
              p.query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }.buttonStyle(.plain)
          }
        }.padding(.horizontal, 10).frame(height: 32).background(
          .primary.opacity(0.06), in: Capsule()
        ).overlay(Capsule().stroke(teal.opacity(searching ? 0.75 : 0), lineWidth: 1.5))
          .padding(.horizontal, 5)
        tool("folder.badge.plus", "New folder") {
          focus()
          d.name()
        }
        if d.right == nil {
          HStack(spacing: 1) {
            ForEach(DisplayMode.allCases, id: \.self) { m in
              tool(m.icon, m.rawValue) {
                focus()
                p.mode = m
              }.background {
                if m == p.mode {
                  Circle().fill(.primary.opacity(0.13)).matchedGeometryEffect(id: "mode", in: modes)
                }
              }
            }
          }.padding(3).lens().padding(.horizontal, 5)
        } else {
          Menu {
            ForEach(DisplayMode.allCases, id: \.self) { m in
              Button(m.rawValue) {
                focus()
                p.mode = m
              }
            }
          } label: {
            Image(systemName: p.mode.icon)
          }.menuStyle(.borderlessButton).fixedSize()
        }
        Menu {
          Button("New File…") {
            focus()
            d.file()
          }
          Button("Open in Terminal") {
            focus()
            d.terminal()
          }
          Toggle("Search subfolders", isOn: $p.recursive)
          Divider()
          Picker("Group by", selection: $p.group) {
            ForEach(Grouping.allCases, id: \.self) { g in Text(g.rawValue).tag(g) }
          }
          Picker("Sort by", selection: $p.order) {
            ForEach(Order.allCases, id: \.self) { Text($0.rawValue) }
          }
          Toggle("Reverse order", isOn: $p.reverse)
          Button("Refresh") { p.reload() }
          Button("Go to Folder…") {
            focus()
            d.path()
          }
        } label: {
          Image(systemName: "arrow.up.arrow.down")
        }.menuStyle(.borderlessButton).fixedSize()
      }.padding(10)
      HStack(spacing: 6) {
        tool("location", "Edit path • ⌘L") { edit() }
        TextField("Folder path", text: $address).focused($editing).textFieldStyle(.plain)
          .frame(width: editing ? nil : 0).opacity(editing ? 1 : 0)
          .onExitCommand { editing = false }
          .onSubmit {
            let u = URL(
              fileURLWithPath: (address as NSString).expandingTildeInPath, relativeTo: p.url
            ).standardizedFileURL
            if Entry(u).folder {
              editing = false
              p.go(u)
            } else {
              d.message("Folder unavailable")
            }
          }
        if !editing {
          ForEach(crumbs, id: \.self) { u in
            if u != crumbs.first {
              Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
            }
            Button(u.path == "/" ? "Mac" : u.lastPathComponent) { p.go(u) }.buttonStyle(.plain)
              .lineLimit(1).truncationMode(.middle).fontWeight(u == p.url ? .semibold : .regular)
              .layoutPriority(u == p.url ? 1 : 0).padding(.vertical, 4).lift().help(u.path)
          }
        }
        Spacer()
        Menu {
          Picker("File type", selection: $p.kind) {
            ForEach(Kind.allCases, id: \.self) { k in Text(k.rawValue).tag(k) }
          }
          Divider()
          let tags = p.tagChoices
          if !tags.isEmpty {
            Menu("Filter by Tag") {
              ForEach(tags.sorted(), id: \.self) { tag in
                Button(tag) { p.query = SearchSpec.tagQuery(tag) }
              }
            }
          }
          Button("Search tips…") {
            d.message(
              "Combine words with tag:review, ext:jpg,png, min:5, max:50 or days:7. Sizes use MB. Use ⇧⌘F to include subfolders."
            )
          }
        } label: {
          Label(p.kind.rawValue, systemImage: "line.3.horizontal.decrease").foregroundStyle(
            p.kind == .all ? Color.primary : teal)
        }.menuStyle(.borderlessButton).fixedSize()
        tool(d.pins.contains(p.url.path) ? "pin.fill" : "pin", "Pin folder") {
          d.tick()
          let path = p.url.path
          if d.pins.contains(path) { d.pins.removeAll { $0 == path } } else { d.pins.append(path) }
        }
      }.padding(.horizontal, 14).padding(.bottom, 6)
      Rectangle().fill(active && d.right != nil ? teal : Color(nsColor: .separatorColor)).frame(
        height: 1)
      content
        .dropDestination(for: URL.self) { urls, _ in
          guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL }) else { return false }
          let target = p.url
          d.send(urls, target, false)
          return true
        }
        .onCutCommand {
          focus()
          let selection = p.selected
          DispatchQueue.main.async { d.markCut(selection) }
          return selection.map { NSItemProvider(object: $0 as NSURL) }
        }
        .onCopyCommand { p.selected.map { NSItemProvider(object: $0 as NSURL) } }
        .onPasteCommand(of: [.fileURL]) { _ in
          focus()
          d.paste(false)
        }
        .onKeyPress(.space) {
          p.preview = p.selected.first
          return .handled
        }
        .onKeyPress(.return) {
          if let u = p.selected.first {
            focus()
            d.name(u)
          }
          return .handled
        }
        .quickLookPreview($p.preview, in: p.ids)
        .overlay {
          if p.items.isEmpty && !p.loading {
            Text(p.problem ?? (p.query.isEmpty && p.kind == .all ? "Empty folder" : "No matches"))
              .foregroundStyle(
                .secondary
              ).padding()
          }
        }
      Divider()
      HStack {
        if p.loading { ProgressView().controlSize(.small) }
        Text(
          p.selected.isEmpty
            ? (p.items.count == 1 ? "1 item" : "\(p.items.count) items")
            : "\(p.selected.count) selected"
        ).foregroundStyle(.secondary).contentTransition(.numericText()).animation(
          reduced ? nil : .snappy(duration: 0.19), value: p.selected.count)
        Spacer()
        if !p.selected.isEmpty && d.right == nil && p.mode != .gallery {
          SelectionTools(p: p, d: d).transition(
            reduced ? .opacity : .scale(scale: 0.86).combined(with: .opacity))
          Spacer()
        }
        if p.mode == .grid {
          Slider(value: $p.thumb, in: 78...260, step: 2).frame(width: d.right == nil ? 116 : 54)
            .help("Thumbnail size")
        }
        if d.right != nil {
          Button(d.right?.id == p.id ? "← Copy" : "Copy →") {
            focus()
            d.across(false)
          }.disabled(p.selected.isEmpty)
          Button(d.right?.id == p.id ? "← Move" : "Move →") {
            focus()
            d.across(true)
          }.disabled(p.selected.isEmpty)
        }
        if let problem = p.problem, !p.items.isEmpty { Text(problem).lineLimit(1).help(problem) }
      }.font(.caption).padding(.horizontal, 14).frame(height: 46)
        .animation(reduced ? nil : .spring(duration: 0.22, bounce: 0.13), value: p.selected.isEmpty)
    }.frame(maxWidth: .infinity).clipped()
      .contentShape(Rectangle())
      .animation(reduced ? nil : .easeOut(duration: 0.16), value: p.mode)
      .onChange(of: d.pathID) { _, id in
        if id == p.id {
          edit()
          d.pathID = nil
        }
      }
      .simultaneousGesture(
        TapGesture().onEnded { focus() }
      )
      .onChange(of: p.selected) { old, new in if !new.subtracting(old).isEmpty { focus() } }
      .onChange(of: searching) { _, v in if v { focus() } }
      .onChange(of: d.searchID) { _, id in
        if id == p.id {
          searching = true
          d.searchID = nil
        }
      }
  }
  func icon(_ e: Entry, _ size: CGFloat) -> some View {
    Thumb(e: e, size: size).onDrag { NSItemProvider(object: e.id as NSURL) }
  }
  @ViewBuilder func actions(_ urls: Set<URL>) -> some View {
    if let u = urls.first {
      Button("Open") {
        focus()
        d.open(u)
      }
      Button("Quick Look") { p.preview = u }
      if Entry(u).folder {
        Button("Open in New Tab") { d.tab(u) }
        Button("Open in New Window") { d.spawn?(u) }
      }
      Button("Show Containing Folder") {
        focus()
        p.go(u.deletingLastPathComponent())
        p.selected = [u]
      }
      TagMenu(p: p, d: d, urls: urls)
      Button("Compress…") { d.zip(urls) }
      Button("Add to File Shelf") { d.collect(urls) }
      ShareLink(items: Array(urls)) { Label("Share", systemImage: "square.and.arrow.up") }
      Button("Inspect") {
        focus()
        p.selected = urls
        p.inspector = true
      }
      Button("View in Gallery") {
        focus()
        p.selected = [u]
        p.mode = .gallery
      }
      Divider()
      if urls.count == 1 {
        Button("Rename…") {
          focus()
          d.name(u)
        }
      }
      if urls.count > 1 {
        Button("Number Items…") {
          focus()
          d.batch(urls)
        }
      }
      Button("Duplicate") { d.duplicate(urls) }
      Button("Cut") {
        focus()
        p.selected = urls
        d.copy(true)
      }
      Button("Copy") {
        focus()
        p.selected = urls
        d.copy()
      }
      Button("Copy Path") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
      }
      Button("Move to Trash…") {
        focus()
        p.selected = urls
        d.trash()
      }
    }
    Divider()
    Button("New File…") {
      focus()
      d.file()
    }
    Button("Open in Terminal") {
      focus()
      d.terminal()
    }
    Button(d.cutVersion == NSPasteboard.general.changeCount ? "Paste Here (Move)" : "Paste Here") {
      focus()
      d.paste(false)
    }
    Button("Move Here") {
      focus()
      d.paste(true)
    }
    Button("New Folder…") {
      focus()
      d.name()
    }
  }
  @ViewBuilder var content: some View {
    if p.mode == .gallery {
      Gallery(p: p, d: d).contextMenu { actions(p.selected) }
    } else if p.mode == .grid {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 7) {
          ForEach(p.sections) { section in
            if p.group != .none { GroupTitle(section: section) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: p.thumb + 14))], spacing: 14) {
              ForEach(section.entries) { e in
                VStack {
                  if e.folder {
                    FolderArt(size: p.thumb).onDrag { NSItemProvider(object: e.id as NSURL) }
                  } else if e.kind == .video {
                    Skimmer(e: e, size: p.thumb).onDrag { NSItemProvider(object: e.id as NSURL) }
                  } else {
                    icon(e, p.thumb)
                  }
                  HStack(spacing: 3) {
                    Text(e.name).lineLimit(1).truncationMode(.middle)
                    TagDots(tags: e.tags)
                  }
                  if e.folder {
                    if !countHomeChildren && e.id.deletingLastPathComponent().path == home.path {
                      Text("Folder").font(.caption).foregroundStyle(.secondary)
                    } else {
                      FolderCount(e: e, hidden: p.hidden)
                    }
                  } else {
                    Text(e.size).font(.caption).foregroundStyle(.secondary)
                  }
                }
                .frame(maxWidth: .infinity).padding(6).background(
                  p.selected.contains(e.id) ? teal.opacity(0.2) : Color.clear,
                  in: RoundedRectangle(cornerRadius: 10)
                ).contentShape(Rectangle())
                .help(e.name).lift(1.035).onTapGesture(count: 2) {
                  focus()
                  d.open(e.id)
                }
                .onTapGesture {
                  focus()
                  p.select(e.id)
                }
                .contextMenu { actions(p.selected.contains(e.id) ? p.selected : [e.id]) }
              }
            }
          }
        }.padding(.horizontal, 18).padding(.vertical, 9)
      }.focusable().focusEffectDisabled()
        .onKeyPress(.leftArrow) {
          p.step(-1)
          return .handled
        }
        .onKeyPress(.rightArrow) {
          p.step(1)
          return .handled
        }
        .onKeyPress(keys: ["a"]) { press in
          if press.modifiers.contains(.command) {
            p.selected = Set(p.ids)
            return .handled
          }
          return .ignored
        }
    } else {
      List(selection: $p.selected) {
        ForEach(p.sections) { section in
          Section {
            ForEach(section.entries) { e in
              HStack(spacing: 10) {
                icon(e, 29)
                VStack(alignment: .leading) {
                  Text(e.name).lineLimit(1).truncationMode(.middle)
                  if p.recursive && (!p.query.isEmpty || p.kind != .all) {
                    Text(e.id.deletingLastPathComponent().path).font(.caption).foregroundStyle(
                      .secondary
                    ).lineLimit(1).truncationMode(.head)
                  }
                }
                Spacer()
                TagDots(tags: e.tags)
                if d.right == nil {
                  Text(e.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(
                    .secondary
                  ).font(.callout)
                }
                Text(e.size).monospacedDigit().foregroundStyle(.secondary).frame(
                  width: 78, alignment: .trailing)
              }.padding(.vertical, 3).contentShape(Rectangle()).lift(1.003).tag(e.id).help(
                e.id.path)
            }
          } header: {
            if p.group != .none { GroupTitle(section: section) }
          }
        }
      }.scrollContentBackground(.hidden).listStyle(.inset).contextMenu(forSelectionType: URL.self) {
        urls in
        actions(urls)
      } primaryAction: { urls in
        if let u = urls.first {
          focus()
          d.open(u)
        }
      }
    }
  }
}
