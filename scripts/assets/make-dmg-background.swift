#!/usr/bin/env swift
// Creates the background image of the Gesto disk image window.
//
// Usage: swift scripts/assets/make-dmg-background.swift <output.png>
//
// The window is 660x400 points. The image is drawn at 1320x800 pixels and tagged with 144 dpi, so
// Finder shows it at the window size on Retina and standard displays. The output is committed, so
// this script only runs again when the design changes.
//
// Exit codes: 0 success, 1 failed drawing or writing, 2 wrong usage.

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Window size in points. Must match the layout in scripts/release/dmg-layout.applescript.
let pointWidth = 660
let pointHeight = 400
let scale = 2

/// Centre of the two icons in points, measured from the top-left corner (as Finder does).
let iconY = 190.0
let appX = 180.0
let applicationsX = 480.0

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

guard CommandLine.arguments.count == 2 else {
    fail("usage: make-dmg-background.swift <output.png>", code: 2)
}
let outputPath = CommandLine.arguments[1]

let width = pointWidth * scale
let height = pointHeight * scale
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
guard let context = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
    space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fail("cannot create a bitmap context", code: 1) }

// Work in points with the origin at the top-left, like Finder.
context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
context.translateBy(x: 0, y: CGFloat(pointHeight))
context.scaleBy(x: 1, y: -1)

// Background: a soft vertical gradient from near-white to light grey.
let gradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 1),
        CGColor(red: 0.90, green: 0.91, blue: 0.93, alpha: 1),
    ] as CFArray,
    locations: [0, 1]
)!
context.drawLinearGradient(
    gradient, start: .zero, end: CGPoint(x: 0, y: CGFloat(pointHeight)), options: []
)

/// Draws centred text. The context is flipped, so the text matrix is flipped back.
func drawCentred(_ text: String, size: CGFloat, weight: CGFloat, gray: CGFloat, centreY: CGFloat) {
    let base = CTFontCreateWithName("Helvetica Neue" as CFString, size, nil)
    let font = weight > 0.5
        ? CTFontCreateCopyWithSymbolicTraits(base, size, nil, .boldTrait, .boldTrait) ?? base
        : base
    let attributes: [CFString: Any] = [
        kCTFontAttributeName: font,
        kCTForegroundColorAttributeName: CGColor(gray: gray, alpha: 1),
    ]
    let string = CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!
    let line = CTLineCreateWithAttributedString(string)
    let bounds = CTLineGetBoundsWithOptions(line, [])
    context.saveGState()
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    context.textPosition = CGPoint(
        x: (CGFloat(pointWidth) - bounds.width) / 2 - bounds.minX,
        y: centreY + bounds.height / 2 - 2
    )
    CTLineDraw(line, context)
    context.restoreGState()
}

drawCentred("Install Gesto", size: 26, weight: 1, gray: 0.15, centreY: 56)
drawCentred("Drag Gesto to the Applications folder", size: 14, weight: 0, gray: 0.40, centreY: 88)

// Arrow between the two icons.
let arrowStart = CGPoint(x: appX + 90, y: iconY)
let arrowEnd = CGPoint(x: applicationsX - 90, y: iconY)
context.setStrokeColor(CGColor(gray: 0.55, alpha: 1))
context.setFillColor(CGColor(gray: 0.55, alpha: 1))
context.setLineWidth(5)
context.setLineCap(.round)
context.move(to: arrowStart)
context.addLine(to: CGPoint(x: arrowEnd.x - 12, y: arrowEnd.y))
context.strokePath()
context.move(to: CGPoint(x: arrowEnd.x - 22, y: arrowEnd.y - 14))
context.addLine(to: arrowEnd)
context.addLine(to: CGPoint(x: arrowEnd.x - 22, y: arrowEnd.y + 14))
context.closePath()
context.fillPath()

guard let image = context.makeImage() else { fail("cannot render the image", code: 1) }
let url = URL(fileURLWithPath: outputPath)
guard let destination = CGImageDestinationCreateWithURL(
    url as CFURL, UTType.png.identifier as CFString, 1, nil
) else { fail("\(outputPath): cannot be written", code: 1) }
let dpi = 72.0 * Double(scale)
CGImageDestinationAddImage(
    destination, image,
    [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary
)
guard CGImageDestinationFinalize(destination) else { fail("\(outputPath): cannot be written", code: 1) }
