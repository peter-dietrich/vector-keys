import AppKit
import Foundation
let destination = URL(fileURLWithPath:CommandLine.arguments[1])
let fm = FileManager.default
let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("iconset")
try fm.createDirectory(at:folder,withIntermediateDirectories:true)
defer { try? fm.removeItem(at:folder) }
func draw(_ pixels: Int) throws -> Data {
    let s = CGFloat(pixels)
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0), let gc = NSGraphicsContext(bitmapImageRep:bitmap) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = gc
    let bg = NSBezierPath(roundedRect:NSRect(x:s*0.05,y:s*0.05,width:s*0.9,height:s*0.9),xRadius:s*0.19,yRadius:s*0.19)
    NSColor(calibratedRed:0.04,green:0.10,blue:0.15,alpha:1).setFill(); bg.fill()
    let accent = NSColor(calibratedRed:0.35,green:0.87,blue:0.82,alpha:1)
    accent.setStroke(); bg.lineWidth = s*0.025; bg.stroke()
    for row in 0..<3 { for col in 0..<4 {
        let key = NSBezierPath(roundedRect:NSRect(x:s*(0.19+CGFloat(col)*0.16),y:s*(0.31+CGFloat(row)*0.16),width:s*0.125,height:s*0.12),xRadius:s*0.018,yRadius:s*0.018)
        (row == 1 && col == 1 ? accent : NSColor(calibratedRed:0.14,green:0.32,blue:0.39,alpha:1)).setFill(); key.fill()
    } }
    let space = NSBezierPath(roundedRect:NSRect(x:s*0.34,y:s*0.16,width:s*0.32,height:s*0.08),xRadius:s*0.02,yRadius:s*0.02); accent.setFill(); space.fill()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = bitmap.representation(using:NSBitmapImageRep.FileType.png,properties:[:]) else { throw CocoaError(.fileWriteUnknown) }; return data
}
for size in [16,32,128,256,512] { for scale in [1,2] {
    let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try draw(size*scale).write(to:folder.appendingPathComponent(name))
} }
try fm.createDirectory(at:destination.deletingLastPathComponent(),withIntermediateDirectories:true)
let p = Process(); p.executableURL = URL(fileURLWithPath:"/usr/bin/iconutil"); p.arguments = ["-c","icns",folder.path,"-o",destination.path]; try p.run(); p.waitUntilExit(); if p.terminationStatus != 0 { exit(p.terminationStatus) }
