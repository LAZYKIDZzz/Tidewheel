import AppKit
import CoreGraphics

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

// All artwork is specified on a 256-point grid with its origin at the top left.
func breaker() -> CGPath {
    let path = CGMutablePath()
    path.move(to: point(185, 65))
    path.addCurve(to: point(146, 83), control1: point(166, 61), control2: point(152, 69))
    path.addCurve(to: point(161, 119), control1: point(139, 99), control2: point(147, 114))
    path.addCurve(to: point(207, 104), control1: point(179, 126), control2: point(196, 117))
    path.addCurve(to: point(158, 203), control1: point(220, 146), control2: point(196, 187))
    path.addCurve(to: point(53, 167), control1: point(118, 220), control2: point(73, 205))
    path.addCurve(to: point(82, 60), control1: point(32, 127), control2: point(47, 82))
    path.addCurve(to: point(185, 65), control1: point(114, 39), control2: point(155, 39))
    path.closeSubpath()
    return path
}

func channels(compact: Bool) -> CGPath {
    let path = CGMutablePath()
    if !compact {
        path.move(to: point(30, 122))
        path.addCurve(to: point(103, 81), control1: point(64, 130), control2: point(83, 108))
        path.addCurve(to: point(178, 58), control1: point(127, 48), control2: point(153, 47))
        path.addLine(to: point(201, 68))
    }
    path.move(to: point(28, 148))
    path.addCurve(to: point(113, 106), control1: point(70, 163), control2: point(95, 139))
    path.addCurve(to: point(185, 66), control1: point(130, 76), control2: point(148, 57))
    path.addLine(to: point(203, 70))
    path.move(to: point(36, 177))
    path.addCurve(to: point(130, 145), control1: point(83, 197), control2: point(113, 173))
    path.addCurve(to: point(175, 115), control1: point(145, 120), control2: point(151, 114))
    return path
}

func renderIcon(at dimension: Int) -> Data {
    let compact = dimension <= 24
    let scale: CGFloat = 4
    let side = Int(256 * scale)
    let bitmap = CGImageAlphaInfo.premultipliedLast.rawValue
    let pixels = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                           bytesPerRow: side * 4, space: colorSpace, bitmapInfo: bitmap)!
    pixels.translateBy(x: 0, y: CGFloat(side))
    pixels.scaleBy(x: scale, y: -scale)

    let tile = CGPath(roundedRect: CGRect(x: 18, y: 18, width: 220, height: 220),
                      cornerWidth: 49, cornerHeight: 49, transform: nil)
    pixels.saveGState()
    pixels.setShadow(offset: CGSize(width: 0, height: -3 * scale), blur: 4 * scale,
                     color: color(0x103039, alpha: 0.26))
    pixels.addPath(tile)
    pixels.setFillColor(color(0x123D40))
    pixels.fillPath()
    pixels.restoreGState()

    pixels.addPath(tile)
    pixels.clip()
    func gradient(_ from: UInt32, _ to: UInt32, start: CGPoint, end: CGPoint) {
        let blend = CGGradient(colorsSpace: colorSpace, colors: [color(from), color(to)] as CFArray,
                               locations: [0, 1])!
        pixels.drawLinearGradient(blend, start: start, end: end,
                                  options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    gradient(0x245658, 0x0B3037, start: point(58, 21), end: point(183, 238))

    pixels.saveGState()
    pixels.addPath(breaker())
    pixels.clip()
    let grooves = channels(compact: compact)
        .copy(strokingWithWidth: compact ? 10 : (dimension <= 64 ? 6.8 : 5.3),
              lineCap: .round, lineJoin: .round, miterLimit: 1)
    pixels.addRect(CGRect(x: 0, y: 0, width: 256, height: 256))
    pixels.addPath(grooves)
    pixels.clip(using: .evenOdd)
    gradient(0xE1F6D9, 0x6BCBAE, start: point(94, 54), end: point(155, 201))
    pixels.restoreGState()

    let radius: CGFloat = compact ? 14.4 : 12.2
    pixels.addEllipse(in: CGRect(x: 180 - radius, y: 92 - radius, width: radius * 2, height: radius * 2))
    pixels.clip()
    gradient(0xFFBB92, 0xFF8C6F, start: point(175, 80), end: point(185, 104))

    let output = CGContext(data: nil, width: dimension, height: dimension, bitsPerComponent: 8,
                           bytesPerRow: dimension * 4, space: colorSpace, bitmapInfo: bitmap)!
    output.interpolationQuality = .high
    output.draw(pixels.makeImage()!, in: CGRect(x: 0, y: 0, width: dimension, height: dimension))
    return NSBitmapImageRep(cgImage: output.makeImage()!).representation(using: .png, properties: [:])!
}

func appendSize(_ value: Int, to data: inout Data) {
    var bigEndian = UInt32(value).bigEndian
    withUnsafeBytes(of: &bigEndian) { data.append(contentsOf: $0) }
}

let variants = [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128), ("ic08", 256),
                ("ic09", 512), ("ic10", 1024), ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512)]
var parts = Data()
for (tag, dimension) in variants {
    let png = renderIcon(at: dimension)
    if dimension == 1024, CommandLine.arguments.count > 2 {
        try png.write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
    }
    parts.append(contentsOf: tag.utf8)
    appendSize(png.count + 8, to: &parts)
    parts.append(png)
}

var icon = Data("icns".utf8)
appendSize(parts.count + 8, to: &icon)
icon.append(parts)
try icon.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
