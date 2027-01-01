import AppKit

for s in [16, 32, 128, 256, 512] {
  for n in [1, 2] {
    let w = CGFloat(s * n)
    let img = NSImage(size: .init(width: w, height: w))
    img.lockFocus()
    let t = NSAffineTransform()
    t.scale(by: w / 100)
    t.concat()
    func box(
      _ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat, _ r: CGFloat, _ c: NSColor,
      _ d: NSColor
    ) {
      NSGradient(starting: c, ending: d)!.draw(
        in: NSBezierPath(
          roundedRect: .init(x: x, y: y, width: a, height: b), xRadius: r, yRadius: r), angle: 90)
    }
    let dark = NSColor(srgbRed: 0.02, green: 0.14, blue: 0.22, alpha: 1)
    let sea = NSColor(srgbRed: 0, green: 0.62, blue: 0.65, alpha: 1)
    box(5, 5, 90, 90, 21, dark, sea)
    box(19, 29, 33, 45, 7, sea, .white)
    box(19, 25, 62, 42, 7, sea, .white)
    box(19, 22, 62, 36, 7, sea, .init(srgbRed: 0.54, green: 1, blue: 0.89, alpha: 1))
    for x in [39, 55] { box(CGFloat(x), 32, 6, 16, 3, dark, dark) }
    img.unlockFocus()
    let data = NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(
      using: .png, properties: [:])!
    try! data.write(
      to: URL(fileURLWithPath: ".build/Cove.iconset/icon_\(s)x\(s)\(n==2 ? "@2x":"").png"))
  }
}
func chunk(_ tag: String, _ data: Data) -> Data {
  var len = UInt32(data.count + 8).bigEndian
  return Data(tag.utf8) + withUnsafeBytes(of: &len) { Data($0) } + data
}
var icons = Data()
for (s, tag) in zip(
  [16, 32, 64, 128, 256, 512, 1024], ["icp4", "icp5", "icp6", "ic07", "ic08", "ic09", "ic10"])
{
  let base = s == 64 || s == 1024 ? s / 2 : s
  icons += chunk(
    tag,
    try Data(
      contentsOf: URL(
        fileURLWithPath: ".build/Cove.iconset/icon_\(base)x\(base)\(s==base ? "":"@2x").png")))
}
try chunk("icns", icons).write(to: URL(fileURLWithPath: "Cove.app/Contents/Resources/Cove.icns"))
