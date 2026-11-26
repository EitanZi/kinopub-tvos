// Генерирует ассеты tvOS (многослойная иконка + Top Shelf) из исходной иконки Design/icon-source.png.
// Запуск: swift scripts/make_icons.swift Design/icon-source.png KinopubTV/Assets.xcassets
import AppKit
import Foundation

let args = CommandLine.arguments
let source = NSImage(contentsOfFile: args[1])!
let catalog = URL(fileURLWithPath: args[2])
let fm = FileManager.default

// MARK: - Glyph extraction (белая «p» → прозрачный PNG)

func bitmap(_ image: NSImage) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    return rep
}

let src = bitmap(source)
let scale = CGFloat(src.pixelsWide) / 1024
// Область знака внутри скруглённого квадрата (координаты исходника 1024×1024).
let crop = CGRect(x: 310 * scale, y: 230 * scale, width: 400 * scale, height: 560 * scale)
let gw = Int(crop.width), gh = Int(crop.height)
let glyph = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: gw, pixelsHigh: gh, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0)!
for y in 0..<gh {
    for x in 0..<gw {
        let c = src.colorAt(x: Int(crop.minX) + x, y: Int(crop.minY) + y)!.usingColorSpace(.deviceRGB)!
        let lum = 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent
        let alpha = min(1, max(0, (lum - 0.35) / 0.5))
        glyph.setColor(NSColor(deviceRed: 1, green: 1, blue: 1, alpha: alpha), atX: x, y: y)
    }
}
let glyphImage = NSImage(size: NSSize(width: gw, height: gh))
glyphImage.addRepresentation(glyph)

// MARK: - Drawing

let top = NSColor(deviceRed: 0.235, green: 0.255, blue: 0.318, alpha: 1)
let bottom = NSColor(deviceRed: 0.086, green: 0.090, blue: 0.118, alpha: 1)

func render(_ w: Int, _ h: Int, _ draw: (CGRect) -> Void) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(CGRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func background(_ rect: CGRect, opaque: Bool = true) {
    NSGradient(starting: top, ending: bottom)!.draw(in: rect, angle: -90)
}

func drawGlyph(in rect: CGRect, heightFraction: CGFloat, centerX: CGFloat? = nil) {
    let h = rect.height * heightFraction
    let w = h * CGFloat(gw) / CGFloat(gh)
    let x = (centerX ?? rect.midX) - w / 2
    let target = CGRect(x: x, y: rect.midY - h / 2, width: w, height: h)
    glyphImage.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1)
}

func drawWordmark(in rect: CGRect) {
    let h = rect.height
    let glyphH = h * 0.42
    let glyphW = glyphH * CGFloat(gw) / CGFloat(gh)
    let font = NSFont.systemFont(ofSize: h * 0.2, weight: .heavy)
    let text = NSAttributedString(string: "Kinopub", attributes: [.font: font, .foregroundColor: NSColor.white])
    let size = text.size()
    let gap = h * 0.06
    let total = glyphW + gap + size.width
    let startX = rect.midX - total / 2
    glyphImage.draw(in: CGRect(x: startX, y: rect.midY - glyphH / 2, width: glyphW, height: glyphH),
                    from: .zero, operation: .sourceOver, fraction: 1)
    text.draw(at: CGPoint(x: startX + glyphW + gap, y: rect.midY - size.height / 2 - h * 0.02))
}

// MARK: - Catalog writing

func write(_ path: String, _ json: String) {
    let url = catalog.appendingPathComponent(path)
    try! fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! json.write(to: url, atomically: true, encoding: .utf8)
}

func writeData(_ path: String, _ data: Data) {
    let url = catalog.appendingPathComponent(path)
    try! fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! data.write(to: url)
}

let info = #""info" : { "author" : "xcode", "version" : 1 }"#

write("Contents.json", "{ \(info) }")
write("AccentColor.colorset/Contents.json", """
{ "colors" : [ { "color" : { "color-space" : "srgb", "components" : { "alpha" : "1.000", "red" : "0.384", "green" : "0.565", "blue" : "1.000" } }, "idiom" : "universal" } ], \(info) }
""")

let brand = "App Icon & Top Shelf Image.brandassets"
write("\(brand)/Contents.json", """
{
  "assets" : [
    { "filename" : "App Icon - App Store.imagestack", "idiom" : "tv", "role" : "primary-app-icon", "size" : "1280x768" },
    { "filename" : "App Icon.imagestack", "idiom" : "tv", "role" : "primary-app-icon", "size" : "400x240" },
    { "filename" : "Top Shelf Image Wide.imageset", "idiom" : "tv", "role" : "top-shelf-image-wide", "size" : "2320x720" },
    { "filename" : "Top Shelf Image.imageset", "idiom" : "tv", "role" : "top-shelf-image", "size" : "1920x720" }
  ],
  \(info)
}
""")

func imageStack(_ name: String, w: Int, h: Int, scales: [Int]) {
    let base = "\(brand)/\(name).imagestack"
    write("\(base)/Contents.json", """
    { "layers" : [ { "filename" : "Front.imagestacklayer" }, { "filename" : "Back.imagestacklayer" } ], \(info) }
    """)
    for layer in ["Front", "Back"] {
        let dir = "\(base)/\(layer).imagestacklayer"
        write("\(dir)/Contents.json", "{ \(info) }")
        var images: [String] = []
        for s in scales {
            let file = "\(layer.lowercased())@\(s)x.png"
            let data = render(w * s, h * s) { rect in
                if layer == "Back" { background(rect) } else { drawGlyph(in: rect, heightFraction: 0.62) }
            }
            writeData("\(dir)/Content.imageset/\(file)", data)
            images.append(#"{ "filename" : "\#(file)", "idiom" : "tv", "scale" : "\#(s)x" }"#)
        }
        write("\(dir)/Content.imageset/Contents.json", "{ \"images\" : [ \(images.joined(separator: ", ")) ], \(info) }")
    }
}

imageStack("App Icon", w: 400, h: 240, scales: [1, 2])
imageStack("App Icon - App Store", w: 1280, h: 768, scales: [1])

func topShelf(_ name: String, w: Int, h: Int) {
    let dir = "\(brand)/\(name).imageset"
    var images: [String] = []
    for s in [1, 2] {
        let file = "shelf@\(s)x.png"
        let data = render(w * s, h * s) { rect in
            background(rect)
            drawWordmark(in: rect)
        }
        writeData("\(dir)/\(file)", data)
        images.append(#"{ "filename" : "\#(file)", "idiom" : "tv", "scale" : "\#(s)x" }"#)
    }
    write("\(dir)/Contents.json", "{ \"images\" : [ \(images.joined(separator: ", ")) ], \(info) }")
}

topShelf("Top Shelf Image", w: 1920, h: 720)
topShelf("Top Shelf Image Wide", w: 2320, h: 720)
print("Готово: \(catalog.path)")
