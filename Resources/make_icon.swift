import AppKit
let dir = CommandLine.arguments[1]; try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
let cy = NSColor(red: 0.45, green: 0.9, blue: 1, alpha: 1)
func draw(_ px: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); let c = NSGraphicsContext.current!.cgContext, s = CGFloat(px) / 1024; c.scaleBy(x: s, y: s)
    let b = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186); NSGradient(colors: [NSColor(red: 0.03, green: 0.12, blue: 0.18, alpha: 1), NSColor(red: 0.01, green: 0.03, blue: 0.05, alpha: 1)])!.draw(in: b, angle: -90); b.addClip()
    let m = CGPoint(x: 512, y: 512); let g = CGGradient(colorsSpace: nil, colors: [cy.withAlphaComponent(0.45).cgColor, cy.withAlphaComponent(0).cgColor] as CFArray, locations: nil)!; c.drawRadialGradient(g, startCenter: m, startRadius: 0, endCenter: m, endRadius: 400, options: [])
    c.setStrokeColor(cy.withAlphaComponent(0.75).cgColor); c.setLineWidth(12); c.strokeEllipse(in: CGRect(x: 202, y: 202, width: 620, height: 620)); c.setShadow(offset: .zero, blur: 40 * s, color: cy.cgColor); c.setFillColor(cy.cgColor)
    for i in 0..<10 { let a = CGFloat(i) / 10 * 2 * .pi + .pi / 2, w: CGFloat = 0.235; let p = CGMutablePath(); p.addArc(center: m, radius: 252, startAngle: a - w, endAngle: a + w, clockwise: false); p.addArc(center: m, radius: 178, startAngle: a + w, endAngle: a - w, clockwise: true); p.closeSubpath(); c.addPath(p); c.fillPath() }
    c.setLineWidth(9); c.setStrokeColor(cy.cgColor); c.strokeEllipse(in: CGRect(x: 366, y: 366, width: 292, height: 292)); c.setFillColor(NSColor(red: 0.9, green: 0.99, blue: 1, alpha: 1).cgColor); c.fillEllipse(in: CGRect(x: 412, y: 412, width: 200, height: 200))
    return r.representation(using: .png, properties: [:])!
}
for n in [16, 32, 128, 256, 512] { try! draw(n).write(to: URL(fileURLWithPath: "\(dir)/icon_\(n)x\(n).png")); try! draw(n * 2).write(to: URL(fileURLWithPath: "\(dir)/icon_\(n)x\(n)@2x.png")) }
