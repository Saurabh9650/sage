// HUD: the arc reactor and the glass around it.
import SwiftUI
import ServiceManagement
import AVFoundation

enum Skin {
    static let cyan = Color(red: 0.45, green: 0.90, blue: 1), amber = Color(red: 1, green: 0.70, blue: 0.32), ink = Color(red: 0.012, green: 0.035, blue: 0.058), text = Color(red: 0.86, green: 0.95, blue: 0.98), red = Color(red: 1, green: 0.42, blue: 0.38)
    static func wide(_ s: CGFloat, _ w: Font.Weight = .medium) -> Font { .system(size: s, weight: w).width(.expanded) }
}

struct Reactor: View {
    @ObservedObject var core: Core; var small = false
    @Environment(\.accessibilityReduceMotion) var still
    var body: some View {
        TimelineView(.animation(minimumInterval: core.mood == .idle ? 1 / 20 : 1 / 40, paused: still)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36000), lv = core.level
            Canvas { c, z in draw(&c, z, t, lv) }
        }.accessibilityLabel("Sage, \(core.mood.word)")
    }
    func draw(_ c: inout GraphicsContext, _ z: CGSize, _ t: Double, _ lv: Double) {
        let R = min(z.width, z.height) / 2 * 0.94, m = CGPoint(x: z.width / 2, y: z.height / 2), col = core.mood.tint
        let busy = core.mood == .thinking || core.mood == .acting, sp = busy ? 3.2 : 1.0, breath = 0.5 + 0.5 * sin(t * (busy ? 5 : 1.6))
        func at(_ r: Double, _ a: Double) -> CGPoint { CGPoint(x: m.x + cos(a) * r * R, y: m.y + sin(a) * r * R) }
        func ring(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: m.x - r * R, y: m.y - r * R, width: 2 * r * R, height: 2 * r * R)) }
        func arc(_ r: Double, _ a: Double, _ len: Double) -> Path { var p = Path(); p.addArc(center: m, radius: r * R, startAngle: .radians(a), endAngle: .radians(a + len), clockwise: false); return p }
        c.fill(ring(1), with: .radialGradient(Gradient(colors: [col.opacity(0.30 + 0.12 * breath + 0.3 * lv), col.opacity(0.07), .clear]), center: m, startRadius: 0, endRadius: R))
        let k = small ? 0.6 : 1.0
        if !small {
            for i in 0..<90 { let a = Double(i) / 90 * 2 * .pi + t * 0.05 * sp, big = i % 9 == 0; var p = Path(); p.move(to: at(big ? 0.89 : 0.92, a)); p.addLine(to: at(0.955, a)); c.stroke(p, with: .color(col.opacity(big ? 0.85 : 0.32)), lineWidth: big ? 1.6 : 1) }
            c.stroke(ring(0.985), with: .color(col.opacity(0.22)), lineWidth: 1)
        }
        for (r, a, l, w, o) in [(0.83, t * 0.35 * sp, 1.5, 2.6, 0.9), (0.83, t * 0.35 * sp + .pi, 0.9, 2.6, 0.9), (0.775, -t * 0.55 * sp, 2.3, 1.2, 0.6), (0.775, -t * 0.55 * sp + 3.4, 0.6, 1.2, 0.6)] { c.stroke(arc(r, a, l), with: .color(col.opacity(o)), style: StrokeStyle(lineWidth: w * k, lineCap: .butt)) }
        let bars = small ? 36 : 72
        for i in 0..<bars { let a = Double(i) / Double(bars) * 2 * .pi, n = 0.5 + 0.5 * sin(Double(i) * 1.7 + t * 9) * cos(Double(i) * 0.63 - t * 5.3), h = 0.012 + 0.11 * lv * n + (busy ? 0.03 * max(0, sin(a * 2 - t * 6)) : 0)
            var p = Path(); p.move(to: at(0.61, a)); p.addLine(to: at(0.61 + h, a)); c.stroke(p, with: .color(col.opacity(0.75)), lineWidth: 2 * k) }
        var g = c; g.addFilter(.shadow(color: col.opacity(0.9), radius: (small ? 3 : 9) + 8 * lv))
        for i in 0..<10 { let a = Double(i) / 10 * 2 * .pi - .pi / 2, w = 0.235; var p = Path(); p.move(to: at(0.40, a - w)); p.addLine(to: at(0.55, a - w * 1.02)); p.addArc(center: m, radius: 0.55 * R, startAngle: .radians(a - w * 1.02), endAngle: .radians(a + w * 1.02), clockwise: false); p.addLine(to: at(0.40, a + w)); p.addArc(center: m, radius: 0.40 * R, startAngle: .radians(a + w), endAngle: .radians(a - w), clockwise: true); p.closeSubpath()
            let on = busy ? 0.45 + 0.55 * max(0, cos(a - t * 4)) : 0.72 + 0.16 * breath + 0.2 * lv
            g.fill(p, with: .color(col.opacity(min(1, on)))) }
        g.stroke(ring(0.335), with: .color(col), lineWidth: 1.6 * k)
        let cr = 0.25 * (1 + 0.05 * breath + 0.16 * lv)
        g.fill(ring(cr), with: .radialGradient(Gradient(colors: [.white, col.opacity(0.95), col.opacity(0.35)]), center: m, startRadius: 0, endRadius: cr * R))
    }
}

struct Glass: ViewModifier { var r: CGFloat; var tint: Color
    func body(content: Content) -> some View { content.background(ZStack { Skin.ink.opacity(0.95); LinearGradient(colors: [tint.opacity(0.13), .clear], startPoint: .top, endPoint: .center) }).clipShape(RoundedRectangle(cornerRadius: r, style: .continuous)).overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(tint.opacity(0.28), lineWidth: 1)) } }

struct IconButton: View { let icon, tip: String; var on = false; let go: () -> Void; @State private var over = false
    var body: some View { Button(action: go) { Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(on ? Skin.cyan : Skin.text.opacity(over ? 1 : 0.6)).frame(width: 30, height: 30).background(Circle().fill(Skin.cyan.opacity(over ? 0.14 : 0))).contentShape(Circle()) }.buttonStyle(.plain).onHover { over = $0 }.help(tip).accessibilityLabel(tip) } }
struct Pill: View { let t: String; var fill = Skin.cyan; var solid = true; let go: () -> Void
    var body: some View { Button(action: go) { Text(t).font(.system(size: 13, weight: .semibold)).foregroundStyle(solid ? Skin.ink : fill).padding(.horizontal, 18).frame(height: 32).background(Capsule().fill(solid ? fill : fill.opacity(0.12))).contentShape(Capsule()) }.buttonStyle(.plain) } }

struct Root: View { @ObservedObject var core: Core; var body: some View { Group { if core.compact { Strip(core: core) } else { Full(core: core) } }.environment(\.colorScheme, .dark) } }

struct Strip: View {
    @ObservedObject var free = Free.shared; @ObservedObject var core: Core; @State private var draft = ""; @FocusState private var focus: Bool
    var status: String { core.live && !core.partial.isEmpty ? core.partial : !core.doing.isEmpty ? core.doing : core.working ? "Thinking" : "" }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Reactor(core: core, small: true).frame(width: 42, height: 42).onTapGesture { core.talk() }.help(core.live ? "Stop listening" : "Start listening")
                ZStack(alignment: .leading) {
                    TextField("", text: $draft, prompt: Text(status.isEmpty ? (core.live ? "Listening. Just say it, or type" : "Tell Sage what to do") : "").foregroundStyle(Skin.text.opacity(0.55))).textFieldStyle(.plain).font(.system(size: 15)).foregroundStyle(Skin.text).focused($focus).onSubmit { if core.paused, draft.isEmpty { core.resume() } else { let d = draft; draft = ""; core.typed(d) } }.accessibilityLabel("Order")
                    if draft.isEmpty, !status.isEmpty { Text(status).font(.system(size: 15, weight: .medium)).foregroundStyle(core.partial.isEmpty ? core.mood.tint : Skin.text).lineLimit(1).truncationMode(.head).allowsHitTesting(false) }
                }
                if core.working || core.mood == .speaking { Button { core.stop() } label: { Label("Stop", systemImage: "stop.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Skin.red).padding(.horizontal, 13).frame(height: 30).background(Capsule().fill(Skin.red.opacity(0.15))) }.buttonStyle(.plain).help("Stop (Esc twice)") }
                IconButton(icon: core.live ? "waveform" : "mic.fill", tip: core.live ? "Stop listening (Command D)" : "Talk (Command D)", on: core.live) { core.talk() }
                IconButton(icon: "clock.arrow.circlepath", tip: "History and settings") { core.compact = false }
                IconButton(icon: "xmark", tip: "Hide (Control Space brings me back)") { NSApp.sendAction(#selector(AppDelegate.hideHUD), to: nil, from: nil) }
            }.padding(.leading, 11).padding(.trailing, 10).frame(height: 62)
            if let q = core.question { bar { Text(q).lineLimit(3); Spacer(minLength: 8); Pill(t: "No", fill: Skin.text, solid: false) { core.reply(false) }; Pill(t: "Yes", fill: Skin.amber) { core.reply(true) } } }
            else if core.paused { bar { Text("Paused. You have control."); Spacer(minLength: 8); Pill(t: "Stop", fill: Skin.text, solid: false) { core.stop() }; Pill(t: "Continue") { core.resume() } } }
            else if !core.perms.all { bar { Text("Sage needs a few permissions to work."); Spacer(minLength: 8); Pill(t: "Show me") { core.compact = false } } }
            else if Free.on, free.state != .ready { bar { Text(free.loading ?? "Sage needs its free brain first."); Spacer(minLength: 8); Pill(t: "Show me") { core.compact = false } } }
            else if !core.answer.isEmpty { bar { Text(core.answer).textSelection(.enabled).lineLimit(9).frame(maxWidth: .infinity, alignment: .leading); IconButton(icon: "xmark", tip: "Close the answer") { core.answer = "" } } }
            StripMarks(core: core, board: core.board)
        }.frame(width: 560).modifier(Glass(r: 26, tint: core.mood.tint)).fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { core.stripHeight = $0 }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in focus = true }.onAppear { focus = true }
    }
    func bar<V: View>(@ViewBuilder _ v: () -> V) -> some View { VStack(spacing: 0) { Rectangle().fill(Skin.cyan.opacity(0.14)).frame(height: 1); HStack(spacing: 8) { v() }.font(.system(size: 14)).foregroundStyle(Skin.text).padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 11) } }
}
struct StripMarks: View { @ObservedObject var core: Core; @ObservedObject var board: Board
    var body: some View { if !board.marks.isEmpty { HStack { Text("Drawing on your screen").font(.system(size: 13)).foregroundStyle(Skin.text.opacity(0.7)); Spacer(); Pill(t: "Clear", fill: Skin.cyan, solid: false) { board.marks = [] } }.padding(.leading, 18).padding(.trailing, 12).padding(.bottom, 10) } } }

struct Full: View {
    @ObservedObject var core: Core; @State private var draft = ""; @FocusState private var focus: Bool
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Text("SAGE").font(Skin.wide(13, .semibold)).kerning(5).foregroundStyle(Skin.cyan)
                Spacer()
                IconButton(icon: core.muted ? "speaker.slash" : "speaker.wave.2", tip: core.muted ? "Turn the voice on" : "Mute the voice") { core.setMuted(!core.muted) }
                IconButton(icon: "square.and.pencil", tip: "New conversation") { core.clean() }
                IconButton(icon: "gearshape", tip: "Settings", on: core.showSettings) { core.showSettings.toggle() }
                IconButton(icon: "arrow.down.right.and.arrow.up.left", tip: "Shrink to a strip") { core.compact = true }
                IconButton(icon: "xmark", tip: "Hide (Control Space brings me back)") { NSApp.sendAction(#selector(AppDelegate.hideHUD), to: nil, from: nil) }
            }.padding(.leading, 22).padding(.trailing, 12).frame(height: 52)
            if core.showSettings { SettingsPane(core: core) } else {
                Reactor(core: core).frame(width: 208, height: 208).contentShape(Circle()).onTapGesture { core.talk() }.help("Click to talk")
                Text(core.mood == .acting && !core.doing.isEmpty ? core.doing : core.mood.word).font(Skin.wide(12)).foregroundStyle(core.mood.tint).padding(.top, 8).padding(.bottom, 12).contentTransition(.opacity)
                if !core.perms.all { Check(core: core) }
                BrainCard()
                talk
                if let q = core.question { ask(q) }
                field
            }
        }.frame(width: 420, height: 680).modifier(Glass(r: 28, tint: core.mood.tint)).animation(.easeOut(duration: 0.2), value: core.question).onAppear { focus = true }
    }
    var talk: some View {
        ScrollViewReader { p in
            ScrollView { VStack(alignment: .leading, spacing: 10) {
                ForEach(core.lines) { row($0).id($0.id) }
                if core.mood == .listening, !core.partial.isEmpty { bubble(core.partial).opacity(0.6) }
                Color.clear.frame(height: 1).id("end")
            }.padding(.horizontal, 22).padding(.vertical, 8) }
            .scrollIndicators(.never).onChange(of: core.lines.last?.text) { p.scrollTo("end") }.onChange(of: core.lines.count) { p.scrollTo("end") }.onChange(of: core.partial) { p.scrollTo("end") }.onAppear { p.scrollTo("end") }
        }.mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.05), .init(color: .black, location: 0.97), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }
    func bubble(_ s: String) -> some View { Text(s).font(.system(size: 14)).foregroundStyle(Skin.text).padding(.horizontal, 14).padding(.vertical, 9).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Skin.cyan.opacity(0.13))).frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 50) }
    @ViewBuilder func row(_ l: Line) -> some View {
        switch l.who {
        case .you: bubble(l.text).textSelection(.enabled)
        case .sage: Text(l.text).font(.system(size: 15)).lineSpacing(3).foregroundStyle(Skin.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 24)
        case .step: HStack(spacing: 8) { Circle().fill(Skin.amber).frame(width: 5, height: 5); Text(l.text).font(.system(size: 12)).foregroundStyle(Skin.text.opacity(0.62)).lineLimit(1) }
        case .trouble: Label(l.text, systemImage: "exclamationmark.triangle").font(.system(size: 13)).foregroundStyle(Skin.red)
        }
    }
    func ask(_ q: String) -> some View { VStack(alignment: .leading, spacing: 12) { Text(q).font(.system(size: 15, weight: .medium)).foregroundStyle(Skin.text).fixedSize(horizontal: false, vertical: true); HStack { Pill(t: "Yes, go ahead", fill: Skin.amber) { core.reply(true) }; Pill(t: "No", fill: Skin.text, solid: false) { core.reply(false) } } }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Skin.amber.opacity(0.1))).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Skin.amber.opacity(0.4))).padding(.horizontal, 16).padding(.bottom, 8) }
    var field: some View {
        HStack(spacing: 8) {
            TextField("", text: $draft, prompt: Text("Ask, or tell me what to do").foregroundStyle(Skin.text.opacity(0.5)), axis: .vertical).textFieldStyle(.plain).font(.system(size: 14)).foregroundStyle(Skin.text).lineLimit(1...4).focused($focus).onSubmit(go)
            if core.working || core.mouth.speaking { IconButton(icon: "stop.fill", tip: "Stop (Esc twice)") { core.stop() } }
            if draft.isEmpty { IconButton(icon: core.live ? "waveform" : "mic.fill", tip: "Talk (Command D)", on: true) { core.talk() } } else { IconButton(icon: "arrow.up", tip: "Send", on: true, go: go) }
        }.padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 6).frame(minHeight: 46).background(RoundedRectangle(cornerRadius: 23, style: .continuous).fill(Color.white.opacity(0.06))).overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(Skin.cyan.opacity(focus ? 0.45 : 0.15))).padding(16)
    }
    func go() { let d = draft; draft = ""; core.typed(d) }
}

struct Check: View { @ObservedObject var core: Core
    var body: some View { VStack(alignment: .leading, spacing: 9) {
        Text("Systems check").font(.system(size: 13, weight: .semibold)).foregroundStyle(Skin.text)
        item("Microphone", "So I can hear you", core.perms.mic) { AVCaptureDevice.requestAccess(for: .audio) { @Sendable _ in DispatchQueue.main.async { core.refresh(); if core.mood == .idle { core.ears.idle() } } }; if AVCaptureDevice.authorizationStatus(for: .audio) == .denied { pane("Microphone") } }
        item("Accessibility", "So I can click and type", core.perms.ax) { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary) }
        item("Screen Recording", "So I can see the screen", core.perms.screen) { if !CGRequestScreenCaptureAccess() { pane("ScreenCapture") } }
    }.padding(14).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.05))).padding(.horizontal, 16) }
    func pane(_ p: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(p)")!) }
    func item(_ a: String, _ b: String, _ ok: Bool, _ go: @escaping () -> Void) -> some View { HStack { VStack(alignment: .leading, spacing: 1) { Text(a).font(.system(size: 13)).foregroundStyle(Skin.text); Text(b).font(.system(size: 11)).foregroundStyle(Skin.text.opacity(0.6)) }; Spacer(); if ok { Image(systemName: "checkmark").foregroundStyle(Skin.cyan).padding(.trailing, 14) } else { Button("Allow", action: go).buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(Skin.ink).padding(.horizontal, 14).frame(height: 26).background(Capsule().fill(Skin.cyan)) } } }
}

/// Offers the free brain's one download, and shows how it is going.
struct BrainCard: View { @ObservedObject var free = Free.shared; @AppStorage("engine") var engine = ""; var always = false
    var body: some View { if (Free.on || always), free.state != .ready { VStack(alignment: .leading, spacing: 9) {
        Text("Free brain").font(.system(size: 13, weight: .semibold)); Text(words).font(.system(size: 12)).opacity(0.7).fixedSize(horizontal: false, vertical: true)
        switch free.state {
        case .loading(let p): ProgressView(value: p).tint(Skin.cyan)
        case .checking: ProgressView().controlSize(.small)
        default: HStack { Pill(t: "Download (\(gb))") { free.download() }; if !always, Paths.claude != nil { Pill(t: "Use Claude", solid: false) { engine = "claude" } } }
        }
    }.foregroundStyle(Skin.text).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.05))).padding(.horizontal, 16).padding(.top, 8) } }
    var gb: String { String(format: "%.1f GB", Double(Free.size) / 1e9) }
    var words: String { switch free.state { case .loading(let p): String(format: "Downloading, %.0f%% of %@. You can close this window; keep Sage open.", p * 100, gb); case .checking: "Checking the download."; case .failed(let m): m; default: "What I think with. It runs on this Mac, costs nothing and needs no account. You download it once." } }
}

struct SettingsPane: View { @AppStorage("engine") private var engine = ""; @ObservedObject var core: Core; @State private var voice = Mouth.voice; @State private var login = SMAppService.mainApp.status == .enabled; @State private var mem = Memory.all
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 20) {
        row("Call me") { TextField("Name", text: core.$name).textFieldStyle(.roundedBorder).frame(width: 170).onSubmit { core.restartBrain() } }
        row("Wake me by saying “Sage”", "The microphone stays on. Speech is turned into text on this Mac.") { Toggle("", isOn: Binding(get: { core.wake }, set: { core.setWake($0) })).toggleStyle(.switch).labelsHidden() }
        row("Voice", "Speaks Hindi and English. Pick one to hear it.") { Picker("", selection: $voice) { ForEach(Neural.voices, id: \.self) { Text(Mouth.label($0)).tag($0) } }.labelsHidden().fixedSize().onChange(of: voice) { UserDefaults.standard.set(voice, forKey: "voice2"); core.mouth.hush(); core.mouth.say("नमस्ते \(core.name), मैं Sage हूँ।"); core.mouth.say("I can speak English too. How do I sound?"); core.restartBrain() } }
        row("Thinks with", "Free runs on this Mac and costs nothing. Claude is far more capable and needs your own paid Claude plan.") { Picker("", selection: Binding(get: { Free.on ? "free" : "claude" }, set: { core.brain.quit(); Free.shared.shut(); engine = $0; core.restartBrain() })) { Text("Free").tag("free"); Text("Claude").tag("claude") }.labelsHidden().fixedSize() }
        if Free.on { BrainCard(always: true).padding(.horizontal, -16) } else {
        row("Model", "Haiku is lightest on your Claude plan, Opus the cleverest.") { Picker("", selection: core.$model) { Text("Haiku").tag("haiku"); Text("Sonnet").tag("sonnet"); Text("Opus").tag("opus") }.labelsHidden().fixedSize().onChange(of: core.model) { core.restartBrain() } } }
        row("Action speed", "How quickly Sage clicks and types.") { Picker("", selection: core.$pace) { Text("Fast").tag("fast"); Text("Balanced").tag("balanced"); Text("Careful").tag("careful") }.labelsHidden().fixedSize() }
        row("Ask me before risky steps", "Sending, buying, deleting and installing. Off means your orders are already approved.") { Toggle("", isOn: core.$askFirst).toggleStyle(.switch).labelsHidden().onChange(of: core.askFirst) { core.restartBrain() } }
        row("Start when I log in") { Toggle("", isOn: $login).toggleStyle(.switch).labelsHidden().onChange(of: login) { if login { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() } } }
        VStack(alignment: .leading, spacing: 8) { Text("My own instructions").font(.system(size: 14, weight: .medium)); TextField("For example: always use Chrome for links", text: core.$custom, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(2...5).onSubmit { core.restartBrain() } }
        VStack(alignment: .leading, spacing: 8) { Text("What I remember").font(.system(size: 14, weight: .medium)); if mem.isEmpty { Text("Nothing yet. Say “remember that…”").font(.system(size: 12)).opacity(0.6) }
            ForEach(mem, id: \.self) { m in HStack { Text(m).font(.system(size: 13)); Spacer(); IconButton(icon: "trash", tip: "Forget this") { mem.removeAll { $0 == m }; Memory.save(mem) } } } }
        Text("Control Space: open and talk. Command D: switch between voice and typing. Esc twice: stop. Move the mouse: take over.").font(.system(size: 12)).opacity(0.6)
    }.foregroundStyle(Skin.text).padding(22) } }
    func row<V: View>(_ t: String, _ s: String? = nil, @ViewBuilder _ v: () -> V) -> some View { HStack { VStack(alignment: .leading, spacing: 3) { Text(t).font(.system(size: 14, weight: .medium)); if let s { Text(s).font(.system(size: 11)).opacity(0.6).fixedSize(horizontal: false, vertical: true) } }; Spacer(minLength: 16); v() } }
}
