// Overlay: Sage's own glow around the pointer while it works, and the rings, arrows and labels it draws for you.
import SwiftUI

struct Mark: Identifiable { let id = UUID(); let at: CGPoint, to: CGPoint?, text: String }
final class Board: ObservableObject { @Published var marks: [Mark] = []; @Published var glow = false }

struct Overlay: View {
    @ObservedObject var b: Board; let frame: CGRect
    var body: some View {
        ZStack(alignment: .topLeading) {
            if b.glow { TimelineView(.animation(minimumInterval: 1 / 60)) { tl in
                let m = CGEvent(source: nil)?.location ?? .zero, k = 0.5 + 0.5 * sin(tl.date.timeIntervalSinceReferenceDate * 7)
                ZStack { Circle().fill(RadialGradient(colors: [Skin.cyan.opacity(0.42), Skin.cyan.opacity(0)], center: .center, startRadius: 0, endRadius: 30)); Circle().stroke(Skin.cyan, lineWidth: 2.5).frame(width: 26 + 5 * k, height: 26 + 5 * k) }.frame(width: 60, height: 60).position(x: m.x - frame.minX, y: m.y - frame.minY) } }
            ForEach(b.marks) { m in let p = CGPoint(x: m.at.x - frame.minX, y: m.at.y - frame.minY)
                if let to = m.to { let q = CGPoint(x: to.x - frame.minX, y: to.y - frame.minY), a = atan2(q.y - p.y, q.x - p.x)
                    Path { x in x.move(to: p); x.addLine(to: q); for s in [2.6, -2.6] { x.move(to: q); x.addLine(to: CGPoint(x: q.x + 20 * cos(a + s), y: q.y + 20 * sin(a + s))) } }.stroke(Skin.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).shadow(color: .black.opacity(0.5), radius: 3); tag(m.text, q)
                } else { Circle().stroke(Skin.cyan, lineWidth: 4).frame(width: 54, height: 54).shadow(color: .black.opacity(0.5), radius: 3).position(p); tag(m.text, p) } }
        }.frame(width: frame.width, height: frame.height).allowsHitTesting(false)
    }
    @ViewBuilder func tag(_ t: String, _ p: CGPoint) -> some View { if !t.isEmpty { Text(t).font(.system(size: 15, weight: .semibold)).foregroundStyle(Skin.ink).padding(.horizontal, 12).padding(.vertical, 7).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Skin.cyan)).fixedSize().position(x: min(max(p.x, 110), frame.width - 110), y: p.y > frame.height - 90 ? p.y - 52 : p.y + 52) } }
}
