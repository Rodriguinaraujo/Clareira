import AppKit

func chunk(_ type: String, _ payload: Data) -> Data {
    let length = UInt32(payload.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: length) { Data($0) } + payload
}

var images = Data()
for (type, pixels) in [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
                       ("ic08", 256), ("ic09", 512), ("ic10", 1024)] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                  isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
    let context = NSGraphicsContext.current!.cgContext
    let factor = CGFloat(pixels) / 100
    context.scaleBy(x: factor, y: factor)
    let tile = NSBezierPath(roundedRect: NSRect(x: 6, y: 6, width: 88, height: 88), xRadius: 20, yRadius: 20)
    NSGradient(starting: NSColor(srgbRed: 0.01, green: 0.23, blue: 0.22, alpha: 1),
               ending: NSColor(srgbRed: 0.08, green: 0.67, blue: 0.51, alpha: 1))!.draw(in: tile, angle: 70)
    let leaf = NSBezierPath()
    leaf.move(to: NSPoint(x: 28, y: 30))
    leaf.curve(to: NSPoint(x: 74, y: 76), controlPoint1: NSPoint(x: 12, y: 68), controlPoint2: NSPoint(x: 52, y: 59))
    leaf.curve(to: NSPoint(x: 34, y: 26), controlPoint1: NSPoint(x: 83, y: 45), controlPoint2: NSPoint(x: 64, y: 15))
    leaf.curve(to: NSPoint(x: 61, y: 55), controlPoint1: NSPoint(x: 39, y: 39), controlPoint2: NSPoint(x: 55, y: 45))
    leaf.curve(to: NSPoint(x: 28, y: 30), controlPoint1: NSPoint(x: 49, y: 46), controlPoint2: NSPoint(x: 38, y: 45))
    NSGradient(starting: NSColor(srgbRed: 0.54, green: 0.98, blue: 0.71, alpha: 1),
               ending: .white)!.draw(in: leaf, angle: 90)
    NSGraphicsContext.current = nil
    images.append(chunk(type, bitmap.representation(using: .png, properties: [:])!))
}
try chunk("icns", images).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
