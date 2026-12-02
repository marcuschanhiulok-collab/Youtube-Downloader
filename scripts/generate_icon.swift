import AppKit

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let pixelSize = 1024
let size = NSSize(width: pixelSize, height: pixelSize)

guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelSize,
    pixelsHigh: pixelSize,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("Failed to create bitmap")
}
bitmap.size = size

NSGraphicsContext.saveGraphicsState()
guard let nsContext = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fatalError("Could not create graphics context")
}
NSGraphicsContext.current = nsContext
let context = nsContext.cgContext

let rect = CGRect(origin: .zero, size: size)
let insetRect = rect.insetBy(dx: 64, dy: 64)
let cornerRadius: CGFloat = 210
let bgPath = CGPath(roundedRect: insetRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

context.saveGState()
context.addPath(bgPath)
context.clip()

let colorSpace = CGColorSpaceCreateDeviceRGB()
let colors = [
    CGColor(red: 0.96, green: 0.16, blue: 0.16, alpha: 1.0),
    CGColor(red: 0.68, green: 0.05, blue: 0.12, alpha: 1.0)
] as CFArray
if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: size.height),
        end: CGPoint(x: size.width, y: 0),
        options: []
    )
}
context.restoreGState()

// Draw white download arrow + tray
context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
context.setLineCap(.round)
context.setLineJoin(.round)

// Arrow shaft
let shaftRect = CGRect(x: 462, y: 420, width: 100, height: 290)
let shaftPath = CGPath(roundedRect: shaftRect, cornerWidth: 40, cornerHeight: 40, transform: nil)
context.addPath(shaftPath)
context.fillPath()

// Arrow head
let headPath = CGMutablePath()
headPath.move(to: CGPoint(x: 512, y: 270))
headPath.addLine(to: CGPoint(x: 330, y: 465))
headPath.addLine(to: CGPoint(x: 694, y: 465))
headPath.closeSubpath()
context.addPath(headPath)
context.fillPath()

// Bottom tray bar
let trayRect = CGRect(x: 290, y: 215, width: 444, height: 48)
let trayPath = CGPath(roundedRect: trayRect, cornerWidth: 24, cornerHeight: 24, transform: nil)
context.addPath(trayPath)
context.fillPath()

NSGraphicsContext.restoreGraphicsState()

guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}

try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Generated icon at \(outputPath)")
