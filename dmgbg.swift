// Фон окна установки: swift dmgbg.swift фон.png
import AppKit
let w = 600, h = 380, r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * 2, pixelsHigh: h * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
r.size = NSSize(width: w, height: h)
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
NSGradient(colors: [NSColor(red: 0.93, green: 0.94, blue: 1, alpha: 1), NSColor(red: 0.84, green: 0.87, blue: 1, alpha: 1)])!.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: -90)
func t(_ s: String, _ y: CGFloat, _ f: NSFont, _ a: CGFloat) { let p = NSMutableParagraphStyle(); p.alignment = .center; NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: NSColor(red: 0.13, green: 0.14, blue: 0.35, alpha: a), .paragraphStyle: p]).draw(in: NSRect(x: 0, y: y, width: CGFloat(w), height: 34)) }
t("Перетащи Polka в «Программы»", 316, .systemFont(ofSize: 22, weight: .bold), 1)
t("Drag Polka to Applications", 290, .systemFont(ofSize: 15, weight: .medium), 0.6)
let c = NSColor(red: 0.36, green: 0.4, blue: 0.9, alpha: 1); c.setStroke()
let b = NSBezierPath(); b.lineWidth = 7; b.lineCapStyle = .round; b.lineJoinStyle = .round
b.move(to: NSPoint(x: 262, y: 180)); b.line(to: NSPoint(x: 336, y: 180)); b.move(to: NSPoint(x: 314, y: 202)); b.line(to: NSPoint(x: 337, y: 180)); b.line(to: NSPoint(x: 314, y: 158)); b.stroke()
try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
