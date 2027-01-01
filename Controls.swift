import SwiftUI

extension View {
  @ViewBuilder func lens(_ radius: CGFloat = 24) -> some View {
    if #available(macOS 26, *) {
      self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius))
        .overlay(
          RoundedRectangle(cornerRadius: radius).strokeBorder(
            LinearGradient(
              colors: [.white.opacity(0.43), .white.opacity(0.05), .white.opacity(0.18)],
              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.7
          ).allowsHitTesting(false))
    } else {
      self.background(.thinMaterial, in: RoundedRectangle(cornerRadius: radius))
    }
  }
}
struct NavigationPill: View {
  let p: Pane
  var body: some View {
    HStack(spacing: 1) {
      tool("chevron.left", "Back") { p.history(true) }.disabled(p.back.isEmpty)
      tool("chevron.right", "Forward") { p.history(false) }.disabled(p.forward.isEmpty)
      Divider().frame(height: 15)
      tool("arrow.up", "Parent folder") { p.go(p.url.deletingLastPathComponent()) }
    }.padding(.horizontal, 5).padding(.vertical, 3).lens()
  }
}
struct TapStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) var reduced
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.scaleEffect(configuration.isPressed && !reduced ? 0.9 : 1)
      .opacity(configuration.isPressed ? 0.7 : 1)
      .animation(
        reduced ? nil : .spring(duration: 0.18, bounce: 0.19), value: configuration.isPressed)
  }
}
struct FolderArt: View {
  let size: CGFloat
  var body: some View {
    let w = size * 0.86
    let r = w * 0.13
    ZStack(alignment: .topLeading) {
      RoundedRectangle(cornerRadius: r).fill(Color(red: 0.33, green: 0.47, blue: 0.96)).frame(
        width: w * 0.48, height: w * 0.43)
      RoundedRectangle(cornerRadius: r).fill(
        LinearGradient(
          colors: [Color(red: 0.34, green: 0.48, blue: 1), .indigo], startPoint: .top,
          endPoint: .bottom)
      ).frame(width: w, height: w * 0.70).offset(y: w * 0.075)
      RoundedRectangle(cornerRadius: r * 0.7).fill(.white.opacity(0.82)).frame(
        width: w * 0.91, height: w * 0.46
      ).offset(x: w * 0.045, y: w * 0.145)
      RoundedRectangle(cornerRadius: r).fill(
        LinearGradient(
          colors: [Color(red: 0.58, green: 0.73, blue: 1), Color(red: 0.38, green: 0.55, blue: 1)],
          startPoint: .top, endPoint: .bottom)
      )
      .overlay(RoundedRectangle(cornerRadius: r).strokeBorder(.white.opacity(0.22), lineWidth: 0.7))
      .frame(width: w, height: w * 0.64).offset(y: w * 0.18)
    }.frame(width: w, height: w * 0.82, alignment: .topLeading).shadow(
      color: .black.opacity(0.12), radius: 2, y: 2
    ).frame(width: size, height: size)
  }
}
struct FolderCount: View {
  let e: Entry
  let hidden: Bool
  @LocalState var label = "Folder"
  var body: some View {
    Text(label).font(.caption).foregroundStyle(Color.blue).monospacedDigit()
      .task(id: e.version + String(hidden)) {
        let url = e.id
        let worker = Task.detached(priority: .utility) { () -> String in
          guard (try? url.resourceValues(forKeys: [.volumeIsLocalKey]))?.volumeIsLocal == true
          else { return "Folder" }
          var opts: FileManager.DirectoryEnumerationOptions = [.skipsSubdirectoryDescendants]
          if !hidden { opts.insert(.skipsHiddenFiles) }
          var failed = false
          guard
            let it = fm.enumerator(
              at: url, includingPropertiesForKeys: [], options: opts,
              errorHandler: { _, _ in
                failed = true
                return false
              })
          else { return "Folder" }
          var n = 0
          while it.nextObject() != nil {
            if Task.isCancelled { return "Folder" }
            n += 1
            if n > 999 { return "1,000+ items" }
          }
          return failed ? "Folder" : (n == 1 ? "1 item" : "\(n) items")
        }
        let count = await withTaskCancellationHandler(
          operation: { await worker.value }, onCancel: { worker.cancel() })
        if !Task.isCancelled { label = count }
      }
  }
}

struct GroupTitle: View {
  let section: FileSection
  var body: some View {
    HStack(spacing: 9) {
      Text(section.id).font(.system(size: 14, weight: .semibold))
      Text(section.entries.count.formatted()).foregroundStyle(.tertiary).font(.caption)
        .monospacedDigit()
      Rectangle().fill(.primary.opacity(0.09)).frame(height: 1)
    }.foregroundStyle(.secondary).padding(.vertical, 7).textCase(nil)
  }
}

struct TagDots: View {
  let tags: [String]
  var body: some View {
    if !tags.isEmpty {
      HStack(spacing: -2) {
        ForEach(Array(tags.prefix(3)), id: \.self) { tag in
          Circle().fill(
            [
              "Red": Color.red, "Orange": .orange, "Yellow": .yellow, "Green": .green,
              "Blue": .blue, "Purple": .purple, "Gray": .gray,
            ][tag] ?? .secondary
          )
          .frame(width: 9, height: 9).overlay(Circle().stroke(.background, lineWidth: 0.5))
        }
      }.help(tags.joined(separator: ", "))
    }
  }
}
struct TagMenu: View {
  let p: Pane
  let d: Desk
  let urls: Set<URL>
  var body: some View {
    Menu("Finder Tags") {
      ForEach(["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"], id: \.self) { tag in
        Button {
          d.changeTag(tag, urls: urls)
        } label: {
          HStack {
            TagDots(tags: [tag])
            Text(tag)
          }
        }
      }
      Button("Add Custom Tag…") {
        if let name = d.prompt("Add Finder Tag", "") { d.changeTag(name, urls: urls) }
      }
      let tags = Set(p.items.lazy.filter { urls.contains($0.id) }.flatMap(\.tags))
      if !tags.isEmpty {
        Divider()
        ForEach(tags.sorted(), id: \.self) { tag in
          Button("Remove " + tag) { d.changeTag(tag, urls: urls, remove: true) }
        }
      }
    }
  }
}
struct SelectionTools: View {
  @Bindable var p: Pane
  let d: Desk
  var body: some View {
    HStack(spacing: 3) {
      tool("eye", "Quick Look") { p.preview = p.selected.first }
      tool("tray.and.arrow.down", "Collect on shelf") { d.collect(p.selected) }
      tool("doc.on.doc", "Copy") {
        d.onRight = d.right?.id == p.id
        d.copy()
      }
      Menu {
        Button("Duplicate") { d.duplicate(p.selected) }
        Button("Compress…") { d.zip(p.selected) }
        TagMenu(p: p, d: d, urls: p.selected)
        Button("Invert Selection") { p.selected = Set(p.ids).subtracting(p.selected) }
        Button("Deselect All") { p.selected = [] }
      } label: {
        Image(systemName: "ellipsis").frame(width: 24, height: 26)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Selection actions")
    }.padding(.horizontal, 7).padding(.vertical, 3).lens()
  }
}
struct WorkspaceMenu: View {
  let d: Desk
  let library = Layouts.shared
  var body: some View {
    Menu {
      Button("Save Workspace…") { library.save(d) }
      if let last = d.previousLayout { Button("Switch Back") { d.restoreLayout(last) } }
      Divider()
      ForEach(library.values) { item in Button(item.name) { d.restoreLayout(item) } }
      if !library.values.isEmpty {
        Menu("Forget Workspace") {
          ForEach(library.values) { item in
            Button(item.name) { library.values.removeAll { $0.id == item.id } }
          }
        }
      }
    } label: {
      Image(systemName: "rectangle.3.group").frame(width: 28, height: 28)
    }
    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Workspaces")
    .accessibilityLabel("Workspaces")
  }
}

struct CommandPanel: View {
  let d: Desk
  @LocalState var search = ""
  @LocalState var selected = 0
  @FocusState var focused: Bool
  struct Action: Identifiable {
    let id: String
    let symbol: String
    let perform: () -> Void
    init(_ name: String, _ icon: String, _ handler: @escaping () -> Void) {
      id = name
      symbol = icon
      perform = handler
    }
  }
  var results: [Action] {
    let p = d.current
    var actions: [Action] = [
      Action("New Window", "macwindow.badge.plus") { d.spawn?(p.url) },
      Action("New Tab", "plus") { d.tab(p.url) },
      Action("New File", "doc.badge.plus") { d.file() },
      Action("New Folder", "folder.badge.plus") { d.name() },
      Action("Go to Folder", "location") { d.path() },
      Action("Open in Terminal", "terminal") { d.terminal() },
      Action("Save Workspace", "rectangle.3.group") { Layouts.shared.save(d) },
      Action("Toggle Split View", "rectangle.split.2x1") { d.split() },
      Action("Toggle Inspector", "sidebar.right") { p.inspector.toggle() },
      Action("Show Hidden Files", "eye") { p.hidden.toggle() },
      Action("Invert Selection", "checklist") { p.selected = Set(p.ids).subtracting(p.selected) },
      Action("Copy Folder Path", "link") {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(p.url.path, forType: .string)
      },
      Action("Reopen Closed Tab", "clock") { d.reopen() },
    ]
    for m in DisplayMode.allCases {
      actions.append(Action(m.rawValue + " View", m.icon) { p.mode = m })
    }
    for group in Grouping.allCases {
      actions.append(
        Action("Group by " + group.rawValue, "square.grid.3x1.below.line.grid.1x2") {
          p.group = group
        })
    }
    for layout in Layouts.shared.values {
      actions.append(
        Action("Workspace · " + layout.name, "rectangle.3.group") { d.restoreLayout(layout) })
    }
    for path in d.pins {
      actions.append(Action("Go to " + path, "pin") { p.go(URL(fileURLWithPath: path)) })
    }
    if !p.selected.isEmpty {
      actions.append(Action("Compress Selection", "doc.zipper") { d.zip(p.selected) })
      actions.append(Action("Add to Shelf", "tray") { d.collect(p.selected) })
    }
    return actions.filter { a in
      search.split(separator: " ").allSatisfy { a.id.localizedStandardContains(String($0)) }
    }
  }
  func choose(_ item: Action) {
    d.commandsOpen = false
    DispatchQueue.main.async { item.perform() }
  }
  var body: some View {
    let rows = results
    VStack(spacing: 8) {
      HStack {
        Image(systemName: "magnifyingglass")
        TextField("Find an action or workspace", text: $search).textFieldStyle(.plain).focused(
          $focused
        )
        .onSubmit { if rows.indices.contains(selected) { choose(rows[selected]) } }
        .onExitCommand { d.commandsOpen = false }
        .onChange(of: search) { _, _ in selected = 0 }
        .onMoveCommand { direction in
          if !rows.isEmpty {
            if direction == .up { selected = (selected + rows.count - 1) % rows.count }
            if direction == .down { selected = (selected + 1) % rows.count }
          }
        }
        tool("xmark", "Close actions") { d.commandsOpen = false }
      }.font(.title3).padding(.horizontal, 10)
      Divider()
      if rows.isEmpty { Text("No matching actions").foregroundStyle(.secondary).padding() }
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 2) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
              Button {
                choose(row)
              } label: {
                HStack {
                  Image(systemName: row.symbol).frame(width: 22)
                  Text(row.id).lineLimit(1)
                  Spacer()
                  if i == selected { Image(systemName: "return").foregroundStyle(.secondary) }
                }.padding(9).contentShape(Rectangle())
              }.buttonStyle(.plain).background(
                i == selected ? Color.blue.opacity(0.20) : .clear,
                in: RoundedRectangle(cornerRadius: 10)
              ).id(i).onHover { if $0 && selected != i { selected = i } }
            }
          }
        }.frame(height: min(310, CGFloat(rows.count) * 38)).onChange(of: selected) { _, i in
          proxy.scrollTo(i)
        }
      }
    }.padding(14).frame(width: 465).lens(25).shadow(color: .black.opacity(0.20), radius: 22, y: 12)
      .task {
        await Task.yield()
        if !Task.isCancelled { focused = true }
      }
  }
}
