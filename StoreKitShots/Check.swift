import AppKit
let args = CommandLine.arguments
guard let bytes = try? Data(contentsOf: URL(fileURLWithPath: args[1])), let bitmap = NSBitmapImageRep(data: bytes) else { exit(1) }
let w = bitmap.pixelsWide
let h = bitmap.pixelsHigh
var light = 0, colour = 0, dark = 0
for y in 5..<95 {
    for x in 3..<97 {
        guard let pixel = bitmap.colorAt(x:x*w/100,y:y*h/100)?.usingColorSpace(.sRGB) else {continue}
        let r = pixel.redComponent, g = pixel.greenComponent, b = pixel.blueComponent
        if min(r,g,b)>0.72 { light += 1 }
        if min(r,g,b)<0.45 { dark += 1 }
        if max(r,g,b)-min(r,g,b)>0.14 { colour += 1 }
    }
}
guard light > 4 && dark > 4 && colour > 6 else {exit(2)}
switch (min(w,h),max(w,h),args[2]) {
case (1206,2622,"iPhone"), (1179,2556,"iPhone"): print("iPhone")
case (2064,2752,"iPad"), (2048,2732,"iPad"): print("iPad")
case (1398,2034,"Duo"): print("Duo-Outer")
case (2007,2853,"Duo"): print("Duo-Inner")
default: exit(3)
}
