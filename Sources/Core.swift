// Core: takes your orders, streams them to the brain, runs each line as it arrives, and gives way to you at any moment.
import SwiftUI
import AVFoundation

enum Mood { case idle, listening, thinking, acting, asking, speaking
    var word: String { switch self { case .idle: "Ready"; case .listening: "Listening"; case .thinking: "Thinking"; case .acting: "Working"; case .asking: "Your call"; case .speaking: "Speaking" } }
    var tint: Color { self == .acting || self == .asking ? Skin.amber : Skin.cyan } }
struct Line: Identifiable { let id = UUID(); var who: Who; var text: String; enum Who { case you, sage, step, trouble } }

/// One reply from the brain. Its results are only touched on the hands queue.
final class Round { let id: Int; var queued = 0, failed: String?, info: [String] = [], ran: [String] = []; var see = false, look = false, ended = false; init(_ i: Int) { id = i } }

final class Core: ObservableObject {
    @Published var mood: Mood = .idle
    @Published var lines: [Line] = []
    @Published var partial = ""
    @Published var doing = ""
    @Published var answer = ""
    @Published var question: String?
    @Published var paused = false
    @Published var live = false                                  // the microphone stays open and you can keep talking
    @Published var compact = true { didSet { if compact != oldValue { layout() } } }
    @Published var stripHeight: CGFloat = 64 { didSet { if stripHeight != oldValue { layout() } } }
    @Published var showSettings = false
    @Published var perms = Perms()
    @AppStorage("name") var name = String(NSFullUserName().split(separator: " ").first ?? "there")
    @AppStorage("model") var model = "sonnet"
    @AppStorage("askFirst") var askFirst = true
    @AppStorage("wake") var wake = false
    @AppStorage("muted") var muted = false
    @AppStorage("pace") var pace = "fast"
    @AppStorage("custom") var custom = ""
    let brain = Brain(), hands = Hands(), ears = Ears(), mouth = Mouth(), board = Board()
    var layout: () -> Void = {}, release: () -> Void = {}, reveal: () -> Void = {}, passThrough: (CGPoint?) -> Void = { _ in }, onFinish: () -> Void = {}
    private var said = ""; private var reply_: ((Bool) -> Void)?, order = 0, round: Round?, rounds = 0, buf = "", sayOpen = false, did: [String] = [], log: [String] = [], led = "", warm = false, lastHeard = Date(), timers: [Timer] = []
    var voiced = ""
    var working: Bool { round != nil }

    struct Perms: Equatable { var mic = false, ax = false, screen = false; var all: Bool { mic && ax && screen }
        static func now() -> Perms { Perms(mic: Ears.allowed, ax: AXIsProcessTrusted(), screen: CGPreflightScreenCaptureAccess()) } }

    init() {
        Free.shared.onReady = { [weak self] in guard let c = self, Free.on else { return }; c.restartBrain(); c.show("My free brain is ready. Tell me what to do.") }
        mouth.muted = muted; ears.wakeOn = wake
        brain.onText = { [weak self] s in self?.text(s) }
        brain.onEnd = { [weak self] bad in self?.replied(bad) }
        hands.note = { [weak self] s in DispatchQueue.main.async { guard let c = self, c.working || c.mood == .acting else { return }; c.mood = .acting; c.board.glow = true; c.doing = s; c.lines.append(Line(who: .step, text: s)) } }
        hands.clear = { [weak self] p in let s = DispatchSemaphore(value: 0); DispatchQueue.main.async { self?.passThrough(p); s.signal() }; _ = s.wait(timeout: .now() + 0.4) }
        hands.prepare = { [weak self] in self?.release() }
        hands.draw = { [weak self] m in DispatchQueue.main.async { if let m { self?.board.marks.append(m) } else { self?.board.marks = [] } } }
        hands.confirm = { [weak self] q in self?.confirm(q) ?? false }
        hands.onTimer = { [weak self] s, l in DispatchQueue.main.async { self?.timers.append(Timer.scheduledTimer(withTimeInterval: Double(s), repeats: false) { _ in
            guard let c = self else { return }; let m = l.isEmpty ? "Time's up." : "Time's up: \(l)"; NSSound(named: "Glass")?.play(); c.reveal(); c.show(m) }) } }
        ears.onWake = { [weak self] in guard let c = self else { return }; c.reveal(); c.partial = ""; c.live = true; c.ears.stay = true; c.mood = .listening; NSSound(named: "Pop")?.play(); c.hands.prime() }
        ears.unfinished = { [weak self] s in guard let c = self, c.question == nil else { return false }; return Core.dangling(s) && Quick.parse(s, app: c.hands.hasApp) == nil }
        ears.onPartial = { [weak self] s in self?.hearing(s) }
        ears.onDone = { [weak self] s in self?.heard(s) }
        ears.onProblem = { [weak self] s in guard let c = self else { return }; c.live = false; c.ears.stay = false; c.lines.append(Line(who: .trouble, text: s)); c.answer = s; c.rest() }
        mouth.onStart = { [weak self] in guard let c = self else { return }; c.ears.off(); if c.mood != .asking { c.mood = .speaking } }
        mouth.onQuiet = { [weak self] in guard let c = self else { return }; if c.working { c.mood = .acting; if c.live { c.ears.listen() } } else { c.rest() } }
        // While you have the microphone open, keep a fresh view of the screen ready.
        Timer.scheduledTimer(withTimeInterval: 1.1, repeats: true) { [weak self] _ in guard let c = self, c.live, !c.working else { return }
            c.hands.prime(); if Date().timeIntervalSince(c.lastHeard) > 300 { c.setLive(false) } }
    }
    func begin() { refresh(); rest(); if lines.isEmpty { lines.append(Line(who: .sage, text: "Ready, \(name). Tell me what to do.")) }; warmUp(); Task { _ = await Listener.prepare() } }
    /// One tiny request, so your first order doesn't wait for everything to load.
    private func warmUp() { guard (Free.on ? Free.shared.start() : brain.start(name: name, model: model)) == nil else { return }; warm = true; brain.ask("(Starting up. Reply: skip)", image: nil, name: name, model: model, warm: true) }
    func refresh() { let p = Perms.now(); if p != perms { perms = p } }
    var level: Double { mood == .speaking ? Double(mouth.level) : live ? Double(ears.box.level) : 0 }

    // MARK: hearing
    func talk() { setLive(!live) }
    func setLive(_ on: Bool) {
        live = on; ears.stay = on; partial = ""; lastHeard = Date()
        if on { if Free.on { _ = Free.shared.start() }; mouth.hush(); if !working { mood = question == nil ? .listening : .asking; hands.prime() }; ears.listen() } else if working || question != nil { ears.off() } else { rest() }
    }
    private func hearing(_ s: String) {
        lastHeard = Date(); partial = s; if mouth.speaking { mouth.hush() }
        // "Open Safari and …": Safari is already opening before you finish the sentence.
        if !working, question == nil, !paused, led.isEmpty, let (d, w) = Quick.lead(s, app: hands.hasApp) { led = w; hands.queue.async { [self] in if hands.quick(d) { DispatchQueue.main.async { self.did.append(Quick.words(d)); self.doing = Quick.words(d) } } } }
    }
    private func heard(_ s: String) {
        partial = ""; led = ""; lastHeard = Date()
        if question != nil { if let y = Core.yesNo(s) { reply(y) }; return }
        if s.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).isEmpty { if !working { rest() }; return }; send(s)
    }
    func typed(_ s: String) { if question != nil, let y = Core.yesNo(s) { reply(y); return }; send(s) }

    // MARK: orders
    private static func bare(_ s: String) -> String { s.lowercased().components(separatedBy: CharacterSet(charactersIn: " ,.?!।")).filter { !$0.isEmpty }.joined(separator: " ") }
    func send(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines), b = Core.bare(t); guard !b.isEmpty else { return }
        if ["stop", "stop it", "sage stop", "cancel", "ruko", "ruk jao", "bas", "bas karo", "band karo", "रुको", "बस", "रुक जाओ"].contains(b) { stop(); return }
        if paused, ["continue", "go on", "carry on", "resume", "haan continue", "aage badho", "chalu rakho", "jaari rakho", "आगे बढ़ो", "जारी रखो"].contains(b) { resume(); return }
        said = (working || paused ? said + " " : "") + b; lines.append(Line(who: .you, text: t)); if lines.count > 200 { lines.removeFirst(50) }
        let q = Quick.parse(t, app: hands.hasApp)
        if working, case .mac(_, _, _)? = q, let d = q { hands.queue.async { [self] in _ = hands.quick(d) }; return }     // volume and music never disturb the task
        let fixing = working || paused; if fixing { halt() }; paused = false; answer = ""; mouth.hush(); order += 1; rounds = 0; let n = order
        if !fixing { log = []; if let d = q { mood = .acting; hands.queue.async { [self] in let ok = hands.quick(d); DispatchQueue.main.async { [self] in guard order == n else { return }
            if ok { let w = Quick.words(d); did.append(w); doing = w; lines.append(Line(who: .step, text: w)); settleDown() } else { think(t, n) } } }; return } }
        think((fixing ? "(Said while you were on the previous order. Steps already run: \(log.isEmpty ? "none, nothing has been opened or typed yet" : log.suffix(12).joined(separator: " / ")). Correct it or carry on accordingly.)\n" : "") + "\(name) says: \(t)", n)
    }
    private func think(_ t: String, _ n: Int, picture: Bool = false, settle: Bool = false) {
        mood = .thinking; let f = DateFormatter(); f.dateFormat = "EEE d MMM yyyy HH:mm"; let when = f.string(from: Date()); round = Round(n)
        hands.queue.async { [self] in if settle { hands.settled() }; let (c, pic) = hands.context(picture: picture); DispatchQueue.main.async { [self] in guard order == n else { return }
            let before = did.isEmpty ? "" : "(Already done just now, do not repeat: \(did.joined(separator: "; ")))\n"; did = []; buf = ""; sayOpen = false; rounds += 1
            brain.ask("<screen time=\"\(when)\">\n\(c)\n</screen>\n\(before)\(t)", image: pic, name: name, model: model) } }
    }

    // MARK: the brain's lines, one by one
    private func text(_ s: String) {
        guard !warm, round != nil else { return }
        for part in s.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if part.offset > 0 { if sayOpen { sayOpen = false; mouth.flush() } else { line(buf) }; buf = "" }
            let p = String(part.element); if sayOpen { speak(p) } else { buf += p
                if buf.hasPrefix("say "), round?.queued == 0 { sayOpen = true; round?.ended = true; answer = ""; lines.append(Line(who: .sage, text: "")); speak(String(buf.dropFirst(4))) } }
        }
    }
    private func speak(_ s: String) { guard !s.isEmpty else { return }; answer += s; voiced += s; if lines.last?.who == .sage { lines[lines.count - 1].text += s }; if !mouth.muted { mouth.add(s) } }
    func show(_ s: String) { answer = s; lines.append(Line(who: .sage, text: s)) }
    private func line(_ raw: String) {
        let l = raw.trimmingCharacters(in: .whitespaces); guard let r = round, !l.isEmpty, !l.hasPrefix("```") else { return }
        let verb = l.prefix { $0 != " " }.lowercased(), rest = String(l.dropFirst(verb.count)).trimmingCharacters(in: .whitespaces), n = order
        func after(_ f: @escaping () -> Void) { r.ended = true; hands.queue.async { [self] in guard r.failed == nil, r.info.isEmpty else { return }; DispatchQueue.main.async { [self] in if order == n { f() } } } }
        switch verb {
        case "done", "skip": r.ended = true
        case "see": r.see = true
        case "look": r.look = true
        case "say": after { self.answer = ""; self.lines.append(Line(who: .sage, text: "")); self.speak(rest); self.mouth.flush() }
        case "note": after { NSSound(named: "Tink")?.play(); self.show(rest) }
        default:
            guard Hands.isVerb(l) else { if r.queued == 0 { r.ended = true; show(l) }; return }
            r.queued += 1; let t = hands.turn
            // The free brain sometimes closes the wrong app, so it may only quit one you named.
            if Free.on, verb == "quit", !said.contains(Core.bare(rest)) { hands.queue.async { if r.failed == nil { r.failed = "\(l): they did not ask to quit \(rest). Do not quit it" } }; return }
            hands.queue.async { [self] in guard r.failed == nil, hands.turn == t else { return }
                switch hands.run(l, turn: t) { case .ok: r.ran.append(l); case .info(let s): r.info.append("\(l): \(s)"); case .fail(let m): r.failed = "\(l): \(m)" } }
        }
    }
    private func replied(_ bad: String?) {
        if warm { warm = false; return }
        guard let r = round else { return }; if !buf.isEmpty { line(buf); buf = "" }; if sayOpen { sayOpen = false }; mouth.flush(); let n = order
        if let bad { round = nil; lines.append(Line(who: .trouble, text: bad)); answer = bad; settleDown(); return }
        hands.queue.async { [self] in let ran = r.ran, fail = r.failed, info = r.info; DispatchQueue.main.async { [self] in
            guard order == n, round === r else { return }; log += ran
            if let fail, rounds < 30 { think("(This step failed: \(fail). Everything after it was not run. Continue the order.)", n, picture: rounds > 2, settle: true) }
            else if r.see || r.look || !info.isEmpty || (!r.ended && r.queued > 0), rounds < 30 { think((info.isEmpty ? "" : info.joined(separator: "\n") + "\n") + "(Steps run. Continue the order.)", n, picture: r.look, settle: true) }
            else { round = nil; if rounds >= 30 { show("I stopped after many tries. Tell me how to go on.") } else if answer.isEmpty, r.queued > 0 || rounds > 1 { lines.append(Line(who: .step, text: "Done")) }; settleDown() } } }
    }

    // MARK: giving way to you
    private func halt() { hands.stop(); brain.interrupt(); order += 1; round = nil; buf = ""; sayOpen = false; board.glow = false; if reply_ != nil { reply(false) } }
    /// You touched the mouse or keyboard: you have control, Sage waits.
    func takeover() { guard working, !log.isEmpty || round?.queued ?? 0 > 0, mood == .acting, question == nil, !paused else { return }; halt(); paused = true; doing = ""; mood = live ? .listening : .idle; lines.append(Line(who: .step, text: "Paused, you have control")) }
    func resume() { guard paused else { return }; paused = false; order += 1; rounds = 0; think("(\(name) took over for a moment and now says: continue. Steps already run: \(log.suffix(12).joined(separator: " / ")). Go on from the screen as it is now.)", order) }
    func stop() { let was = working || paused || mouth.speaking; halt(); paused = false; mouth.hush(); did = []; if was { lines.append(Line(who: .step, text: "Stopped")); doing = "Stopped" }; settleDown() }
    private func settleDown() { board.glow = false; if !mouth.speaking { rest() }; let n = order; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in if let c = self, c.order == n, !c.working { c.doing = "" } }; onFinish() }
    func rest() { partial = ""; if live { mood = .listening; if !ears.capturing { ears.listen() } } else { mood = .idle; ears.idle() } }
    func clean() { stop(); brain.quit(); answer = ""; log = []; board.marks = []; lines = [Line(who: .sage, text: "Fresh start. Tell me what to do.")]; warmUp() }
    func restartBrain() { if !working { brain.quit(); warm = false; warmUp() } }
    func setWake(_ on: Bool) { wake = on; ears.wakeOn = on; if mood == .idle { ears.idle() } }
    func setMuted(_ m: Bool) { muted = m; mouth.muted = m; if m { mouth.hush(); if mood == .speaking { rest() } } }

    /// "Calculator mein…", "and then…": you are only pausing.
    static func dangling(_ s: String) -> Bool {
        let w = bare(s).split(separator: " ").map(String.init); guard let l = w.last else { return false }
        if ["mein", "mei", "me", "ko", "ka", "ke", "ki", "se", "par", "pe", "aur", "ya", "phir", "fir", "toh", "matlab", "and", "or", "then", "to", "the", "a", "an", "in", "on", "for", "with", "of", "my", "from", "um", "uh", "में", "को", "का", "के", "की", "से", "पर", "और", "फिर"].contains(l) { return true }
        return w.count == 1 && !["hello", "hi", "hey", "thanks", "namaste", "stop", "shukriya", "dhanyavad", "ruko", "bas", "continue", "cancel"].contains(l)
    }
    static func yesNo(_ s: String) -> Bool? {
        let w = bare(s).components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
        if w.contains(where: ["no", "nope", "don", "not", "stop", "cancel", "wait", "never", "nahi", "nahin", "nai", "mat", "ruko", "rehne", "नहीं", "नही", "मत", "रुको", "रहने"].contains) { return false }
        return w.count <= 5 && w.contains(where: ["yes", "yeah", "yep", "sure", "approve", "approved", "haan", "han", "ha", "haa", "ji", "bilkul", "theek", "thik", "karo", "हाँ", "हां", "जी", "बिल्कुल", "ठीक", "करो"].contains) ? true : nil
    }

    // MARK: approval, only used when "Ask me before risky steps" is on
    private func confirm(_ q: String) -> Bool {
        let sem = DispatchSemaphore(value: 0); var yes = false; let t = hands.turn
        DispatchQueue.main.async { guard self.hands.turn == t else { sem.signal(); return }; self.reveal(); self.question = q; self.reply_ = { yes = $0; sem.signal() }; self.mood = .asking }
        if sem.wait(timeout: .now() + 90) == .timedOut { DispatchQueue.main.async { self.reply(false) }; return false }; return yes
    }
    func reply(_ y: Bool) { guard let a = reply_ else { return }; reply_ = nil; question = nil; mood = .acting; doing = y ? "Approved" : "Cancelled"; lines.append(Line(who: .step, text: y ? "You approved" : "You said no")); a(y) }
}
