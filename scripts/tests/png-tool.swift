#!/usr/bin/env swift
// Test helper for the Debug icon tests (issue #141). Works on decoded pixels, so results do not
// depend on how a macOS version encodes PNG files.
//
//   png-tool.swift digest <file.png>               SHA-256 of the RGBA8 sRGB pixels, plus the size
//   png-tool.swift make <file.png> r,g,b,a ...     1×N PNG, one unpremultiplied pixel per argument
//   png-tool.swift pixels <file.png>               one "r,g,b,a" line per pixel (unpremultiplied)

import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

/// Decodes `path` into premultiplied RGBA8 sRGB bytes.
func rgba(_ path: String) -> (bytes: [UInt8], width: Int, height: Int) {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let space = CGColorSpace(name: CGColorSpace.sRGB) else { fail("\(path): not an image") }
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
        guard let context = CGContext(
            data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
    }
    guard drawn else { fail("\(path): cannot create a bitmap context") }
    return (bytes, image.width, image.height)
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "digest" where arguments.count == 2:
    let image = rgba(arguments[1])
    let hash = SHA256.hash(data: Data(image.bytes)).map { String(format: "%02x", $0) }.joined()
    print("\(image.width)x\(image.height) \(hash)")
case "pixels" where arguments.count == 2:
    let image = rgba(arguments[1])
    for index in stride(from: 0, to: image.bytes.count, by: 4) {
        let alpha = Int(image.bytes[index + 3])
        let channels = (0..<3).map { offset -> Int in
            let value = Int(image.bytes[index + offset])
            return alpha == 0 ? 0 : min(255, (value * 255 + alpha / 2) / alpha)
        }
        print("\(channels[0]),\(channels[1]),\(channels[2]),\(alpha)")
    }
case "make" where arguments.count >= 3:
    let pixels = arguments.dropFirst(2).map { $0.split(separator: ",").compactMap { Int($0) } }
    guard pixels.allSatisfy({ $0.count == 4 }) else { fail("pixels must be r,g,b,a") }
    var bytes: [UInt8] = []
    for pixel in pixels {
        let alpha = pixel[3]
        bytes += pixel[0..<3].map { UInt8(($0 * alpha + 127) / 255) } + [UInt8(alpha)]
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let provider = CGDataProvider(data: Data(bytes) as CFData),
          let image = CGImage(
              width: pixels.count, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: pixels.count * 4,
              space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
              provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
          ),
          let destination = CGImageDestinationCreateWithURL(
              URL(fileURLWithPath: arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil
          ) else { fail("cannot create \(arguments[1])") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write \(arguments[1])") }
default:
    FileHandle.standardError.write(Data("usage: png-tool.swift digest|pixels <file.png> | make <file.png> r,g,b,a ...\n".utf8))
    exit(2)
}
