#!/usr/bin/env swift
// Creates the orange Debug app icon set from the release icon set (issue #141).
//
// Usage: swift scripts/assets/make-debug-icon.swift <source.appiconset> <output.appiconset>
//
// Contents.json is copied unchanged, every PNG is recoloured at its own pixel size. The output is
// committed, so this script only runs again when the release icon or the tint changes.
//
// Exit codes: 0 success, 1 unreadable source or failed conversion, 2 wrong usage.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Target hue for the Debug icon (orange), in degrees.
let debugHueDegrees = 30.0
/// How far dark pixels are lifted towards white, so the navy corner turns orange, not brown.
let valueLift = 0.5

enum IconError: Error, CustomStringConvertible {
    case unreadable(String)
    case contextFailed(String)
    case writeFailed(String)

    var description: String {
        switch self {
        case .unreadable(let name): "\(name): cannot be read as an image"
        case .contextFailed(let name): "\(name): cannot create a bitmap context"
        case .writeFailed(let name): "\(name): cannot be written"
        }
    }
}

/// Maps one unpremultiplied sRGB pixel (components 0...1) to the Debug tint: fixed hue, same
/// saturation, value lifted by `valueLift`. Saturation 0 (white, grey) stays unchanged.
func debugTint(red: Double, green: Double, blue: Double) -> (red: Double, green: Double, blue: Double) {
    let maximum = max(red, green, blue)
    let minimum = min(red, green, blue)
    guard maximum > 0, maximum > minimum else { return (red, green, blue) }
    let saturation = (maximum - minimum) / maximum
    let value = 1 - (1 - maximum) * valueLift
    // HSV to RGB with the fixed hue.
    let sector = debugHueDegrees / 60
    let chroma = value * saturation
    let secondary = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
    let offset = value - chroma
    let base: (Double, Double, Double)
    switch Int(sector) {
    case 0: base = (chroma, secondary, 0)
    case 1: base = (secondary, chroma, 0)
    default: base = (0, chroma, secondary)
    }
    return (base.0 + offset, base.1 + offset, base.2 + offset)
}

/// Reads `url`, draws it into an RGBA8 sRGB premultiplied context of the same pixel size,
/// unpremultiplies, applies `debugTint` to pixels with alpha > 0 and premultiplies again.
func tintedImage(at url: URL) throws -> CGImage {
    let name = url.lastPathComponent
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw IconError.unreadable(name)
    }
    let width = image.width
    let height = image.height
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
              data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
              space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ),
          let data = context.data else {
        throw IconError.contextFailed(name)
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
    for index in 0..<(width * height) {
        let offset = index * 4
        let alpha = Double(pixels[offset + 3]) / 255
        guard alpha > 0 else { continue }
        let tinted = debugTint(
            red: min(Double(pixels[offset]) / 255 / alpha, 1),
            green: min(Double(pixels[offset + 1]) / 255 / alpha, 1),
            blue: min(Double(pixels[offset + 2]) / 255 / alpha, 1)
        )
        pixels[offset] = UInt8((tinted.red * alpha * 255).rounded())
        pixels[offset + 1] = UInt8((tinted.green * alpha * 255).rounded())
        pixels[offset + 2] = UInt8((tinted.blue * alpha * 255).rounded())
    }
    guard let result = context.makeImage() else { throw IconError.contextFailed(name) }
    return result
}

/// Writes `image` as PNG to `url` via a temporary file and an atomic move, so a failed run never
/// leaves a half-written icon behind.
func writePNG(_ image: CGImage, to url: URL) throws {
    let name = url.lastPathComponent
    let temporary = url.deletingLastPathComponent().appendingPathComponent(name + ".tmp")
    guard let destination = CGImageDestinationCreateWithURL(
        temporary as CFURL, UTType.png.identifier as CFString, 1, nil
    ) else { throw IconError.writeFailed(name) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw IconError.writeFailed(name) }
    let manager = FileManager.default
    if manager.fileExists(atPath: url.path) { try manager.removeItem(at: url) }
    try manager.moveItem(at: temporary, to: url)
}

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(code)
}

guard CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: make-debug-icon.swift <source.appiconset> <output.appiconset>\n".utf8))
    exit(2)
}
let sourceDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let fileManager = FileManager.default
let sourceContents = sourceDirectory.appendingPathComponent("Contents.json")
guard fileManager.fileExists(atPath: sourceContents.path) else {
    fail("\(sourceContents.path) not found", code: 1)
}

do {
    try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    let outputContents = outputDirectory.appendingPathComponent("Contents.json")
    if fileManager.fileExists(atPath: outputContents.path) { try fileManager.removeItem(at: outputContents) }
    try fileManager.copyItem(at: sourceContents, to: outputContents)
    let names = try fileManager.contentsOfDirectory(atPath: sourceDirectory.path)
        .filter { $0.hasSuffix(".png") }
        .sorted()
    for name in names {
        let tinted = try tintedImage(at: sourceDirectory.appendingPathComponent(name))
        try writePNG(tinted, to: outputDirectory.appendingPathComponent(name))
        print("ok: \(name)")
    }
} catch {
    fail("\(error)", code: 1)
}
