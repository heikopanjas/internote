// Renders the AppIcon: Interdict's black calligraphic capital I, on a light blue instead of an eggshell white rounded square.
// Usage: xcrun swiftc Scripts/make-icon.swift -o .build/make-icon && .build/make-icon <AppIcon.appiconset directory> [font name]
// The font name is a PostScript name and defaults to Apple-Chancery.

import AppKit
import CoreText

struct IconImage {
    let points: Int
    let scale: Int

    var pixels: Int {
        return self.points * self.scale
    }

    var filename: String {
        let suffix = (self.scale == 1) ? "" : "@\(self.scale)x"
        return "icon_\(self.points)x\(self.points)\(suffix).png"
    }
}

let images = [16, 32, 128, 256, 512].flatMap { points in
    return [IconImage(points: points, scale: 1), IconImage(points: points, scale: 2)]
}

/// Light blue, and the near-black of the letter.
let background = NSColor(srgbRed: 190 / 255, green: 220 / 255, blue: 242 / 255, alpha: 1)
let ink = NSColor(srgbRed: 0.07, green: 0.07, blue: 0.07, alpha: 1)

/// The outline of the letter I in the font, scaled so its outline is `height` tall and centered in `rect`. Calligraphic letters
/// have uneven side bearings and swashes, so the letter is placed by its outline, not by its typographic box.
func letterPath(fontName: String, height: CGFloat, centeredIn rect: CGRect) -> CGPath? {
    let font = CTFontCreateWithName(fontName as CFString, 1000, nil)
    var character = UniChar(UInt8(ascii: "I"))
    var glyph = CGGlyph()
    guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) == true else {
        return nil
    }
    guard let outline = CTFontCreatePathForGlyph(font, glyph, nil) else {
        return nil
    }
    let bounds = outline.boundingBoxOfPath
    // A wide swash may not exceed the body's width.
    let scale = min(height / bounds.height, rect.width * 0.8 / bounds.width)
    var transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
        .scaledBy(x: scale, y: scale)
        .translatedBy(x: -bounds.midX, y: -bounds.midY)
    return outline.copy(using: &transform)
}

func renderIcon(pixels: Int, fontName: String) -> Data? {
    guard
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else {
        return nil
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    defer { NSGraphicsContext.restoreGraphicsState() }
    guard let context = NSGraphicsContext.current?.cgContext else {
        return nil
    }

    // macOS icons leave a margin of about 10% around the rounded body.
    let size = CGFloat(pixels)
    let inset = size * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let shape = CGPath(roundedRect: body, cornerWidth: body.width * 0.225, cornerHeight: body.width * 0.225, transform: nil)

    // A soft shadow below the body, as macOS draws under its own icons.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -size * 0.01), blur: size * 0.02, color: NSColor(white: 0, alpha: 0.3).cgColor)
    context.addPath(shape)
    context.setFillColor(background.cgColor)
    context.fillPath()
    context.restoreGState()

    guard let letter = letterPath(fontName: fontName, height: body.height * 0.66, centeredIn: body) else {
        return nil
    }
    context.addPath(letter)
    context.setFillColor(ink.cgColor)
    context.fillPath()

    return bitmap.representation(using: .png, properties: [:])
}

guard CommandLine.arguments.count == 2 || CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write(Data("Usage: make-icon <AppIcon.appiconset directory> [font name]\n".utf8))
    exit(1)
}

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fontName = (CommandLine.arguments.count == 3) ? CommandLine.arguments[2] : "Apple-Chancery"
do {
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    var entries: [[String: String]] = []
    for image in images {
        guard let data = renderIcon(pixels: image.pixels, fontName: fontName) else {
            FileHandle.standardError.write(Data("Could not render \(image.filename) with \(fontName)\n".utf8))
            exit(1)
        }
        try data.write(to: outputDirectory.appendingPathComponent(image.filename))
        entries.append(["filename": image.filename, "idiom": "mac", "scale": "\(image.scale)x", "size": "\(image.points)x\(image.points)"])
    }
    let contents: [String: Any] = ["images": entries, "info": ["author": "xcode", "version": 1]]
    let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    try json.write(to: outputDirectory.appendingPathComponent("Contents.json"))
}
catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(1)
}
