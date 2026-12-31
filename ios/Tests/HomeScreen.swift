// Run on the Mac host against a clean simulator, never against user content.
import AppKit

let file = URL(fileURLWithPath: CommandLine.arguments[1])
let data = try Data(contentsOf: file)
guard let screen = NSBitmapImageRep(data: data) else { fatalError("No simulator image") }
let w = screen.pixelsWide, h = screen.pixelsHigh
// Ignore the status and home bars. A live process can be stuck on a white screen.
var violet = 0, bright = 0, dark = 0
for row in 8..<88 {
    for column in 5..<95 {
        guard let c = screen.colorAt(x: w * column / 100, y: h * row / 100)?.usingColorSpace(.sRGB) else { continue }
        let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
        if b > g + 0.15 && b > r + 0.06 && r > g + 0.04 { violet += 1 }
        if min(r, g, b) > 0.85 { bright += 1 }
        if max(r, g, b) < 0.40 { dark += 1 }
    }
}
print("Home screen samples: \(violet) violet, \(bright) light, \(dark) dark")
guard violet > 60, bright > 15, dark > 15 else { fatalError("Expected Home artwork and contrast missing") }
