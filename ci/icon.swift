import AppKit
let bytes = FileHandle.standardInput.readDataToEndOfFile()
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 3072, bitsPerPixel: 24)!
let pixels = bitmap.bitmapData!
for index in 0..<1024*1024 {
    for c in 0..<3 { pixels[3*index+c] = bytes[4*index+2-c] }
}
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset/Icon.png"))
