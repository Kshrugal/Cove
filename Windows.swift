import SwiftUI

struct Destination: Hashable, Codable {
  var id = UUID()
  var folder: URL
}
@MainActor @Observable final class Windows {
  static let shared = Windows()
  let desks = NSHashTable<Desk>.weakObjects()
  var front: Desk?
  var incoming = [URL]()
  var running: Bool { desks.allObjects.contains { $0.busy } }
  func focus(_ desk: Desk) {
    front = desk
    desk.syncPreferences()
    for url in incoming { desk.tab(url) }
    incoming = []
  }
}
@MainActor final class Session: ObservableObject {
  let d: Desk
  init(_ folder: URL) {
    d = Desk(folder)
    Windows.shared.desks.add(d)
  }
}
struct Workspace: View {
  @StateObject var session: Session
  @Environment(\.openWindow) var openWindow
  let url: URL
  init(_ url: URL) {
    self.url = url
    _session = StateObject(wrappedValue: Session(url))
  }
  var body: some View {
    let d = session.d
    Browser(d: d).frame(minWidth: 860, minHeight: 520).tint(teal)
      .clearWindow().background(WindowLink(d: d))
      .onChange(of: url) { _, next in if next != d.current.url { d.current.go(next) } }
      .onAppear {
        d.spawn = { url in openWindow(value: Destination(folder: url)) }
        Windows.shared.focus(d)
      }
      .onDisappear {
        d.spawn = nil
        if Windows.shared.front === d { Windows.shared.front = nil }
      }
  }
}
struct WindowLink: NSViewRepresentable {
  class Anchor: NSView {
    weak var desk: Desk?
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      NotificationCenter.default.removeObserver(self)
      guard let w = window else { return }
      w.isOpaque = false
      w.backgroundColor = .clear
      w.titlebarAppearsTransparent = true
      w.tabbingMode = .disallowed
      NotificationCenter.default.addObserver(
        self, selector: #selector(activate), name: NSWindow.didBecomeMainNotification, object: w)
    }
    @objc func activate() { if let desk { Windows.shared.focus(desk) } }
  }
  let d: Desk
  func makeNSView(context: Context) -> Anchor {
    let a = Anchor()
    a.desk = d
    return a
  }
  func updateNSView(_ v: Anchor, context: Context) {}
}

extension View {
  @ViewBuilder func clearWindow() -> some View {
    if #available(macOS 15, *) { self.containerBackground(.clear, for: .window) } else { self }
  }
}
