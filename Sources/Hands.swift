// Hands: everything Sage can do to the Mac, and the checks that run before it does it.
import AppKit
import ApplicationServices
import ScreenCaptureKit
import EventKit
import Carbon.HIToolbox

final class Hands {
    static let tag: Int64 = 0x4A525653                       // marks our own events, so we can tell them from yours
    var asks: Bool { UserDefaults.standard.bool(forKey: "askFirst") }      // off: the user approved their orders in advance
    var confirm: (String) -> Bool = { _ in false }           // blocks until you answer
    var note: (String) -> Void = { _ in }                    // short line for the HUD
    var clear: (CGPoint?) -> Void = { _ in }                 // lets clicks pass through our own window
    var onTimer: (Int, String) -> Void = { _, _ in }
    private let lock = NSLock(); private var _turn = 0, _user = Date.distantPast
    var turn: Int { lock.lock(); defer { lock.unlock() }; return _turn }
    func stop() { lock.lock(); _turn += 1; lock.unlock() }
    func userMoved() { lock.lock(); _user = Date(); lock.unlock() }
    private var sinceUser: Double { lock.lock(); defer { lock.unlock() }; return Date().timeIntervalSince(_user) }

    struct El { let ax: AXUIElement; let role, label: String; let rect: CGRect }
    let queue = DispatchQueue(label: "sage.hands", qos: .userInitiated)
    var prepare: () -> Void = {}                             // gives the keyboard back to the app you were in
    private var _last: NSRunningApplication?                 // the app you were using before Sage's window came forward
    func seen(_ a: NSRunningApplication) { if a.processIdentifier != getpid(), a.activationPolicy == .regular { lock.lock(); _last = a; lock.unlock() } }
    private var last: NSRunningApplication? { lock.lock(); defer { lock.unlock() }; return _last }
    private var primed: (Date, pid_t, String)?
    private var els: [El] = []
    private var origin = CGPoint.zero, scale: CGFloat = 1    // image pixels -> screen points
    struct Fail: Error { let m: String; init(_ m: String) { self.m = m } }

    static let clock = ProcessInfo.processInfo.environment["SAGE_CLOCK"] != nil
    static func tick(_ s: String) { if clock { print(String(format: "      %.2f ", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000)) + s); fflush(stdout) } }
    /// How long to rest between steps, in microseconds (Settings: action speed).
    private var gap: UInt32 { switch UserDefaults.standard.string(forKey: "pace") ?? "fast" { case "careful": 350_000; case "balanced": 90_000; default: 18_000 } }
    var draw: (Mark?) -> Void = { _ in }

    // MARK: running one line
    enum Out { case ok, info(String), fail(String) }
    /// Runs one command line from the brain. Runs on the hands queue.
    func run(_ line: String, turn t: Int) -> Out {
        let verb = String(line.prefix { $0 != " " }).lowercased(), rest = String(line.dropFirst(verb.count)).trimmingCharacters(in: .whitespaces); primed = nil; Hands.tick("> " + line.prefix(60)); defer { Hands.tick("< " + verb) }
        do {
            try alive(t)
            switch verb {
            case "open": _ = try open(rest, t)
            case "click", "double", "right": try ready(t); try act(["do": verb == "click" ? "click" : verb + "_click"].merging(try target(rest, t)) { a, _ in a }, t)
            case "type": try ready(t); try act(["do": "type", "text": rest.replacingOccurrences(of: "\\n", with: "\n")], t)
            case "key": try ready(t); try act(["do": "key", "key": rest], t)
            case "menu": try ready(t); try act(["do": "menu", "path": rest.components(separatedBy: rest.contains(" > ") ? " > " : ">").map { $0.trimmingCharacters(in: .whitespaces) }], t)
            case "scroll": try ready(t); let w = rest.split(separator: " ").map(String.init), n = w.dropFirst().compactMap(Double.init); var s: [String: Any] = ["do": "scroll", "amount": (n.first ?? 10) * (w.first == "up" ? -1 : 1)]; if n.count > 1 { s["id"] = Int(n[1]) }; try act(s, t)
            case "drag": try ready(t); let p = rest.components(separatedBy: "->"); guard p.count == 2 else { throw Fail("drag needs from -> to") }; let a = try target(p[0], t), b = Hands.xy(p[1]); guard let b else { throw Fail("drag needs a point to go to") }; try act(a.merging(["do": "drag", "to_x": b.0, "to_y": b.1]) { a, _ in a }, t)
            case "wait": if rest.hasPrefix("\"") { if named(rest.trimmingCharacters(in: ["\""]), 8, t) == nil { throw Fail("\(rest) did not appear") } } else { usleep(UInt32(min(10, max(0, Double(rest) ?? 0.5)) * 1_000_000)) }
            case "mac": let w = rest.split(separator: " ").map(String.init); _ = try mac(w.first ?? "", w.dropFirst().first.flatMap(Double.init))
            case "status": return .info(try mac("status", nil))
            case "find": return .info(files(rest))
            case "clipboard": let pb = NSPasteboard.general; if pb.types?.contains(.init("org.nspasteboard.ConcealedType")) == true { return .info("The clipboard holds a password, so Sage left it alone.") }; note("Reading the clipboard"); return .info("Clipboard: " + String((pb.string(forType: .string) ?? "(no text)").prefix(20000)))
            case "quit":
                let q = rest.lowercased(), all = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
                guard let a = all.first(where: { $0.localizedName?.lowercased() == q }) ?? all.first(where: { q.count > 3 && $0.localizedName?.lowercased().contains(q) == true }) else { throw Fail("\(rest) is not running") }
                note("Quitting \(a.localizedName ?? rest)"); a.terminate()
            case "copy": NSPasteboard.general.clearContents(); NSPasteboard.general.setString(rest.replacingOccurrences(of: "\\n", with: "\n"), forType: .string); note("Copied")
            case "timer": let w = rest.split(separator: " ", maxSplits: 1).map(String.init); guard let n = w.first.flatMap(Double.init) else { throw Fail("timer needs seconds") }; note("Timer set"); onTimer(max(1, Int(n)), w.count > 1 ? w[1] : "")
            case "remind": let p = rest.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }; _ = try remind(p.last ?? "", p.count > 1 ? p[0] : nil)
            case "remember": Memory.save(Memory.all.filter { $0 != rest } + [rest]); note("Noted")
            case "forget": guard rest.count > 1 else { throw Fail("Say what to forget.") }; Memory.save(Memory.all.filter { !$0.lowercased().contains(rest.lowercased()) }); note("Forgotten")
            case "point": let q = rest.split(separator: " ", maxSplits: 1).map(String.init); let isName = rest.hasPrefix("\""), parts = rest.components(separatedBy: "\""); let (p, _) = try point(try target(isName ? "\"\(parts[1])\"" : q.first ?? "", t)); draw(Mark(at: p, to: nil, text: isName ? parts.dropFirst(2).joined().trimmingCharacters(in: .whitespaces) : q.count > 1 ? q[1] : "")); note("Showing you")
            case "arrow": let p = rest.components(separatedBy: "->"); guard p.count == 2, let a = Hands.xy(p[0]), let b = Hands.xy(p[1]) else { throw Fail("arrow needs x,y -> x,y") }; let txt = p[1].trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1).dropFirst().joined(); draw(Mark(at: real(a), to: real(b), text: txt)); note("Showing you")
            case "clear": draw(nil)
            default: throw Fail("There is no command \"\(verb)\"")
            }
            return .ok
        } catch let f as Fail { return .fail(f.m) } catch { return .fail(error.localizedDescription) }
    }
    static func isVerb(_ l: String) -> Bool { ["open", "quit", "click", "double", "right", "type", "key", "menu", "scroll", "drag", "wait", "mac", "status", "find", "clipboard", "copy", "timer", "remind", "remember", "forget", "point", "arrow", "clear"].contains(l.prefix { $0 != " " }.lowercased()) }
    private func ready(_ t: Int) throws { try needAX(); if NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() { yieldFront() } else { let s = DispatchSemaphore(value: 0); DispatchQueue.main.async { self.prepare(); s.signal() }; _ = s.wait(timeout: .now() + 0.3) }; try yield(t) }
    private func act(_ s: [String: Any], _ t: Int) throws { defer { clear(nil) }; try step(s, t); usleep(gap) }
    static func xy(_ s: String) -> (Double, Double)? { let n = s.trimmingCharacters(in: .whitespaces).prefix { $0 != " " }.split(separator: ",").compactMap { Double($0) }; return n.count == 2 ? (n[0], n[1]) : nil }
    private func real(_ p: (Double, Double)) -> CGPoint { CGPoint(x: origin.x + p.0 * scale, y: origin.y + p.1 * scale) }
    private func target(_ s: String, _ t: Int) throws -> [String: Any] {
        let q = s.trimmingCharacters(in: .whitespaces); if let p = Hands.xy(q) { return ["x": p.0, "y": p.1] }; if let i = Int(q) { return ["id": i] }
        let n = q.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”")); guard !n.isEmpty else { throw Fail("click what?") }
        guard let e = named(n, 3, t) else { throw Fail("There is no “\(n)” on this screen") }; found = e; return ["id": -1]
    }
    private var found: El?
    /// Look for a control by name on the live screen, waiting for it to appear.
    private func named(_ n: String, _ limit: Double, _ t: Int) -> El? {
        let end = Date().addingTimeInterval(limit), q = n.lowercased(), keep = els; defer { els = keep }
        repeat {
            if t != turn { return nil }
            if let a = appAX() { wake(a); if let w = el(get(a, kAXFocusedWindowAttribute)) ?? el(get(a, kAXMainWindowAttribute)), let f = frame(w) {
                els = []; scan(w, clip: f, limit: 700); let c = els.filter { !$0.role.contains("disabled") }.sorted { ($0.role == "text" ? 1 : 0) < ($1.role == "text" ? 1 : 0) }
                if let e = c.first(where: { $0.label.lowercased() == q }) ?? c.first(where: { $0.label.lowercased().hasPrefix(q) }) ?? c.first(where: { $0.label.lowercased().contains(q) }) { return e }
            } }
            usleep(90_000)
        } while Date() < end
        return nil
    }
    private func files(_ n: String) -> String {
        let q = n.filter { !"'\"\\*".contains($0) }; note("Searching for \(q)")
        let r = shell("/usr/bin/mdfind", ["-onlyin", NSHomeDirectory(), "kMDItemDisplayName == '*\(q)*'cd"]).split(separator: "\n").filter { !$0.contains("/Library/") }.map(String.init)
        let d = { (p: String) in (try? FileManager.default.attributesOfItem(atPath: p)[.modificationDate] as? Date) ?? .distantPast }
        let top = r.prefix(400).map { ($0, d($0)) }.sorted { $0.1 > $1.1 }.prefix(15); return top.isEmpty ? "No files found." : top.map { "\($0.0)  (changed \($0.1.formatted(date: .abbreviated, time: .shortened)))" }.joined(separator: "\n")
    }

    private func alive(_ t: Int) throws { if t != turn { throw Fail("The user pressed stop. Do nothing more.") } }
    private func needAX() throws { if !AXIsProcessTrusted() { throw Fail("Sage does not have the Accessibility permission yet. Ask the user to switch it on in the Systems check in Sage's window.") } }
    /// If you are using the mouse or trackpad, wait for you.
    private func yield(_ t: Int) throws { let s = Date(); while sinceUser < 0.35 { try alive(t); if Date().timeIntervalSince(s) > 4 { throw Fail("The user is using the mouse, so I paused.") }; usleep(60_000) } }
    private func ask(_ q: String, _ t: Int) throws { try alive(t); if !asks { return }; if !confirm(q) { throw Fail("The user said no to: \(q) Do not try another way.") }; try alive(t); yieldFront(); usleep(120_000) }

    // MARK: seeing
    private func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
    private func el(_ v: CFTypeRef?) -> AXUIElement? { guard let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }; return (v as! AXUIElement) }
    private func frame(_ p: CFTypeRef?, _ s: CFTypeRef?) -> CGRect? {
        guard let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var o = CGPoint.zero, z = CGSize.zero; AXValueGetValue(p as! AXValue, .cgPoint, &o); AXValueGetValue(s as! AXValue, .cgSize, &z); return CGRect(origin: o, size: z)
    }
    private func frame(_ e: AXUIElement) -> CGRect? { frame(get(e, kAXPositionAttribute), get(e, kAXSizeAttribute)) }
    /// The app in front, never Sage itself: reading our own window from here would freeze both.
    private var front: NSRunningApplication? { let f = NSWorkspace.shared.frontmostApplication; return f?.processIdentifier == getpid() ? last : f }
    private func yieldFront() {
        let s = DispatchSemaphore(value: 0); let back = last
        DispatchQueue.main.async { self.prepare(); if NSApp.isActive, let back, !back.isTerminated { NSApp.yieldActivation(to: back); back.activate(from: .current) }; s.signal() }
        _ = s.wait(timeout: .now() + 0.5)
        for _ in 0..<25 { if NSWorkspace.shared.frontmostApplication?.processIdentifier != getpid() { return }; usleep(20_000) }
    }
    /// Wait only until the window stops changing.
    func settled() { settle(); page() }
    /// In a browser, wait until the page has loaded (3 seconds at most).
    private func page() {
        guard let a = appAX(), ["Safari", "Google Chrome", "Arc", "Microsoft Edge", "Brave Browser"].contains(front?.localizedName ?? ""), let w = el(get(a, kAXFocusedWindowAttribute)) else { return }
        var q = [w], i = 0, web: AXUIElement?; while i < q.count, i < 260 { let e = q[i]; i += 1; if get(e, kAXRoleAttribute) as? String == "AXWebArea" { web = e; break }; q += (get(e, kAXChildrenAttribute) as? [AXUIElement] ?? []).prefix(40) }
        guard let web else { usleep(200_000); return }; for _ in 0..<30 { let p = (get(web, "AXLoadingProgress") as? NSNumber)?.doubleValue ?? ((get(web, "AXLoaded") as? Bool ?? true) ? 1 : 0); if p >= 0.98 { return }; usleep(100_000) }
    }
    private func settle() {
        guard let a = appAX() else { usleep(150_000); return }; var was = ""
        for i in 0..<10 { usleep(45_000); let w = el(get(a, kAXFocusedWindowAttribute)), f = el(get(a, kAXFocusedUIElementAttribute)); let now = "\(w.flatMap { get($0, kAXTitleAttribute) as? String } ?? "")|\(f.map { CFHash($0) } ?? 0)|\(f.flatMap { get($0, kAXValueAttribute) as? String } ?? "")"; if i > 1, now == was { return }; was = now }
    }
    /// Read the screen ahead of time, so the brain has it the moment you pause.
    func prime() { queue.async { [self] in guard AXIsProcessTrusted(), let p = front?.processIdentifier else { return }; primed = (Date(), p, view(picture: false).0) } }
    /// What the brain is shown: the controls, and a picture when asked for or when there are too few names. Runs on the hands queue.
    func context(picture: Bool) -> (String, Data?) {
        if !picture, let p = primed, Date().timeIntervalSince(p.0) < 1.5, p.1 == front?.processIdentifier, els.count >= 6 { primed = nil; return (p.2, nil) }
        primed = nil; let v = view(picture: picture); return v
    }
    func quick(_ d: Quick.Do) -> Bool { primed = nil; do { switch d {
        case .app(let n): _ = try open(n, turn)
        case .site(_, let u): _ = try open(u, turn)
        case .mac("up", _, _), .mac("down", _, _): let v = Double((try? script("output volume of (get volume settings)")) ?? "50") ?? 50; if case .mac(let k, _, _) = d { _ = try mac("volume", v + (k == "up" ? 12 : -12)) }
        case .mac(let k, let v, _): _ = try mac(k, v)
        case .key(let k, _): try needAX(); yieldFront(); try key(k)
        case .quit(let n): if case .fail = run("quit " + n, turn: turn) { return false }
        case .scroll(let n): try needAX(); yieldFront(); for _ in 0..<Int(abs(n)) { post(CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: n > 0 ? -3 : 3, wheel2: 0, wheel3: 0)); usleep(9_000) }
        }; return true } catch { return false } }
    func hasApp(_ n: String) -> Bool { exact(n) != nil }
    private func appAX() -> AXUIElement? { guard let f = front, f.processIdentifier != getpid() else { return nil }; let e = AXUIElementCreateApplication(f.processIdentifier); AXUIElementSetMessagingTimeout(e, 0.6); return e }
    private var woke = Set<pid_t>()

    private func wake(_ app: AXUIElement) {        // browsers and Electron apps only describe their pages when asked
        guard let f = front, woke.insert(f.processIdentifier).inserted else { return }; let n = f.localizedName ?? ""
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        if ["Chrome", "Edge", "Brave", "Arc"].contains(where: n.contains) { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
        if ["Chrome", "Edge", "Brave", "Arc", "Slack", "Figma", "Discord", "Notion", "WhatsApp", "Code"].contains(where: n.contains) { usleep(300_000) }
    }
    private func view(picture: Bool) -> (String, Data?) {
        var lines: [String] = [], win: AXUIElement?, wf = CGRect.null; els = []; let name = front?.localizedName ?? "nothing"
        if AXIsProcessTrusted(), let app = appAX() { wake(app); win = el(get(app, kAXFocusedWindowAttribute)) ?? el(get(app, kAXMainWindowAttribute)); if let w = win { wf = frame(w) ?? .null } }
        let mb = CGDisplayBounds(CGMainDisplayID()), mid = wf.isNull ? CGPoint(x: mb.midX, y: mb.midY) : CGPoint(x: wf.midX, y: wf.midY)
        var did = CGMainDisplayID(), n: UInt32 = 0; CGGetDisplaysWithPoint(mid, 1, &did, &n); if n == 0 { did = CGMainDisplayID() }
        let b = CGDisplayBounds(did), w = min(1280, b.width); origin = b.origin; scale = b.width / w
        if let win { scan(win, clip: wf.intersection(b)) }
        var pic: Data?
        if picture || (els.count < 6 && win != nil) { if CGPreflightScreenCaptureAccess() { pic = shot(did, Int(w), Int(b.height / scale)) } else { lines.append("No picture: Sage still needs the Screen Recording permission.") } }
        lines.append("Front app: \(name)" + (win.flatMap { get($0, kAXTitleAttribute) as? String }.map { ", window \"\($0.prefix(100))\"" } ?? ", no open window"))
        if !AXIsProcessTrusted() { lines.append("No controls: Sage still needs the Accessibility permission.") }
        for (i, e) in els.enumerated() { lines.append("\(i + 1) \(e.role) \"\(e.label)\"" + (pic == nil ? "" : " @\(Int((e.rect.midX - origin.x) / scale)),\(Int((e.rect.midY - origin.y) / scale))")) }
        return (lines.joined(separator: "\n"), pic)
    }

    private static let useful: Set<String> = ["AXButton", "AXTextField", "AXTextArea", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXComboBox", "AXSlider", "AXTab", "AXMenuItem", "AXDisclosureTriangle", "AXRow", "AXCell", "AXSwitch", "AXIncrementor", "AXStaticText", "AXHeading"]
    private func scan(_ root: AXUIElement, clip: CGRect, limit: Int = 170) {
        let keys = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute, "AXPlaceholderValue", kAXHelpAttribute, kAXEnabledAttribute, kAXSubroleAttribute]
        var q: [(AXUIElement, Bool)] = [(root, false)], i = 0, texts = 0; let end = Date().addingTimeInterval(0.6)
        while i < q.count, els.count < limit, Date() < end {
            let (e, inside) = q[i]; i += 1; var out: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(e, keys as CFArray, [], &out) == .success, let v = out as? [AnyObject], v.count == keys.count else { continue }
            let role = v[0] as? String ?? "", f = frame(v[4], v[5]) ?? .null, vis = f.intersection(clip)
            if i > 1, !f.isNull, f.width > 0, f.height > 0, vis.isNull || vis.width < 3 || vis.height < 3 { continue }
            let secure = v[10] as? String == "AXSecureTextField"
            var lab = ([v[1], v[2], secure ? "password field" as NSString : v[3], v[7], v[8]].compactMap { $0 as? String }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ?? ""
            // For text and fields, what they show matters more than what they are called.
            if !secure, ["AXStaticText", "AXTextField", "AXTextArea", "AXComboBox", "AXSlider", "AXPopUpButton", "AXCheckBox", "AXSwitch"].contains(role) { let val = (v[3] as? String) ?? (v[3] as? NSNumber).map { "\($0)" } ?? ""; if !val.isEmpty, val != lab { lab = lab.isEmpty || role == "AXStaticText" ? val : "\(lab.prefix(40)): \(val)" } }
            lab = String(lab.replacingOccurrences(of: "\n", with: " ").prefix(90))
            var here = inside
            if Hands.useful.contains(role), !vis.isNull, vis.width >= 3 {
                let isText = role == "AXStaticText" || role == "AXHeading"; let field = role == "AXTextField" || role == "AXTextArea" || role == "AXComboBox"
                if isText { if !inside, !lab.isEmpty, texts < 70 { texts += 1; els.append(El(ax: e, role: "text", label: lab, rect: vis)) } }
                else if !lab.isEmpty || field { els.append(El(ax: e, role: role.dropFirst(2).lowercased() + ((v[9] as? Bool) == false ? " (disabled)" : ""), label: lab, rect: vis)); here = role != "AXRow" && role != "AXCell" }
            }
            if let k = v[6] as? [AXUIElement] { q.append(contentsOf: k.prefix(250).map { ($0, here) }) }
        }
    }

    private func shot(_ id: CGDirectDisplayID, _ w: Int, _ h: Int) -> Data? {
        let sem = DispatchSemaphore(value: 0); var out: Data?
        Task.detached {
            defer { sem.signal() }
            guard let c = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true), let d = c.displays.first(where: { $0.displayID == id }) else { return }
            let mine = c.applications.filter { $0.processID == getpid() }, k = SCStreamConfiguration(); k.width = w; k.height = h; k.showsCursor = true
            guard let im = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: d, excludingApplications: mine, exceptingWindows: []), configuration: k) else { return }
            out = NSBitmapImageRep(cgImage: im).representation(using: .jpeg, properties: [.compressionFactor: 0.62])
        }
        return sem.wait(timeout: .now() + 6) == .success ? out : nil
    }

    // MARK: safety rules. These live here, in code, whatever the brain decides.
    static let risky = try! NSRegularExpression(pattern: #"\b(send|post|publish|tweet|delete|remove|erase|trash|bin|buy|pay|purchase|order|checkout|check out|confirm|transfer|subscribe|unsubscribe|submit|reply all|install|uninstall|sign out|log out|shut down|restart|empty|allow|authori[sz]e|donate|book|reserve|discard|don.t save|overwrite|replace|reset|deactivate)\b"#, options: .caseInsensitive)
    static func isRisky(_ label: String) -> Bool { label.count <= 40 && risky.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)) != nil }
    static let shells = ["Terminal", "iTerm2", "iTerm", "Warp", "Ghostty", "Script Editor", "Automator", "kitty", "Alacritty"]
    static let papers = ["TextEdit", "Notes", "Pages", "Numbers", "Keynote", "Stickies", "Microsoft Word", "Microsoft Excel"]   // Return is only a new line here
    static let chats = ["Messages", "WhatsApp", "Slack", "Telegram", "Discord", "Mail", "Microsoft Teams", "Signal", "ChatGPT", "Claude"]

    /// The question to ask first, or nil when the step is harmless.
    func question(_ s: [String: Any], app: String, target: String, focus: String) -> String? {
        if let c = s["confirm"] as? String, !c.isEmpty { return c }
        let d = s["do"] as? String ?? ""
        if d == "wait" || d == "scroll" { return nil }
        if Hands.shells.contains(app) { return "\(app) can run commands. Allow this: \(d) \((s["text"] ?? s["key"] ?? target) as? String ?? "")?" }
        if ["click", "double_click", "right_click", "menu"].contains(d), Hands.isRisky(target) { return "Click “\(target)” in \(app)?" }
        let key = (s["key"] as? String ?? "").lowercased().replacingOccurrences(of: " ", with: "")
        let enter = (d == "key" && (key.hasSuffix("return") || key.hasSuffix("enter"))) || (d == "type" && (s["text"] as? String ?? "").contains("\n"))
        if enter, !key.contains("+"), Hands.papers.contains(app) { return nil }
        if enter, Hands.chats.contains(app) || focus == "AXTextArea" || key.contains("+") { return "Press Return in \(app)? It may send what's typed." }
        if d == "key", key.contains("+"), key.hasSuffix("delete") || key.hasSuffix("backspace") { return "Press \(key) in \(app)? It may delete something." }
        return nil
    }

    // MARK: doing
    private func num(_ s: [String: Any], _ k: String) -> CGFloat? { (s[k] as? NSNumber).map { CGFloat($0.doubleValue) } }
    private func point(_ s: [String: Any]) throws -> (CGPoint, String) {
        if let i = (s["id"] as? NSNumber)?.intValue {
            if i == -1, let e = found, let f = frame(e.ax) { return (CGPoint(x: f.intersection(e.rect).isNull ? f.midX : f.intersection(e.rect).midX, y: f.intersection(e.rect).isNull ? f.midY : f.intersection(e.rect).midY), e.label) }
            guard i >= 1, i <= els.count else { throw Fail("There is no control \(i) any more. Look again.") }
            let e = els[i - 1]; guard let f = frame(e.ax) else { throw Fail("\"\(e.label)\" is gone. Look again.") }
            let r = f.intersection(e.rect); return (r.isNull || r.isEmpty ? CGPoint(x: f.midX, y: f.midY) : CGPoint(x: r.midX, y: r.midY), e.label)
        }
        guard let x = num(s, "x"), let y = num(s, "y") else { throw Fail("That step needs an id or x and y.") }
        let p = CGPoint(x: origin.x + x * scale, y: origin.y + y * scale); return (p, labelAt(p))
    }
    private func labelAt(_ p: CGPoint) -> String {
        guard let a = appAX() else { return "" }; var h: AXUIElement?
        guard AXUIElementCopyElementAtPosition(a, Float(p.x), Float(p.y), &h) == .success else { return "" }
        for _ in 0..<3 { guard let e = h else { break }
            for k in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] { if let s = get(e, k) as? String, !s.isEmpty { return s } }
            h = el(get(e, kAXParentAttribute)) }
        return ""
    }
    private let src = CGEventSource(stateID: .hidSystemState)
    private func post(_ e: CGEvent?) { e?.setIntegerValueField(.eventSourceUserData, value: Hands.tag); e?.post(tap: .cghidEventTap) }
    private func mouse(_ t: CGEventType, _ p: CGPoint, _ b: CGMouseButton = .left, _ n: Int64 = 1) { let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: b); e?.setIntegerValueField(.mouseEventClickState, value: n); post(e) }
    private func glide(_ to: CGPoint, drag: Bool = false) {
        let from = CGEvent(source: nil)?.location ?? to
        for i in 1...5 { let k = CGFloat(i) / 5, e = k * k * (3 - 2 * k); mouse(drag ? .leftMouseDragged : .mouseMoved, CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e)); usleep(7_000) }
    }

    private func step(_ s: [String: Any], _ t: Int) throws {
        let d = s["do"] as? String ?? "", app = front?.localizedName ?? ""; var p = CGPoint.zero, target = ""
        if ["click", "double_click", "right_click", "drag"].contains(d) || s["id"] != nil || s["x"] != nil { (p, target) = try point(s) }
        let path = s["path"] as? [String] ?? []; if d == "menu" { target = path.last ?? "" }
        let f = appAX().flatMap { el(get($0, kAXFocusedUIElementAttribute)) }, role = f.flatMap { get($0, kAXRoleAttribute) as? String } ?? ""
        let short = target.isEmpty ? "" : " “\(target.prefix(34))”"
        if asks, let q = question(s, app: app, target: target, focus: role) {
            try ask(q, t)
            if front?.localizedName != app { throw Fail("A different app came to the front while waiting. Look again.") }
        }
        switch d {
        case "click", "double_click", "right_click":
            note("Clicking" + short); clear(p); glide(p)
            let r = d == "right_click", b: CGMouseButton = r ? .right : .left
            for n in 1...(d == "double_click" ? 2 : 1) { mouse(r ? .rightMouseDown : .leftMouseDown, p, b, Int64(n)); usleep(12_000); mouse(r ? .rightMouseUp : .leftMouseUp, p, b, Int64(n)); usleep(15_000) }
        case "drag":
            guard let x = num(s, "to_x"), let y = num(s, "to_y") else { throw Fail("drag needs to_x and to_y.") }
            note("Dragging" + short); clear(p); glide(p); mouse(.leftMouseDown, p); usleep(60_000)
            let q = CGPoint(x: origin.x + x * scale, y: origin.y + y * scale); glide(q, drag: true); usleep(60_000); mouse(.leftMouseUp, q)
        case "type":
            if let f, get(f, kAXSubroleAttribute) as? String == "AXSecureTextField" { throw Fail("That is a password field. The user must type it.") }
            note("Typing"); try type(s["text"] as? String ?? "", t)
        case "key": note("Pressing \(s["key"] as? String ?? "")"); try key(s["key"] as? String ?? "")
        case "scroll":
            note("Scrolling"); if s["id"] != nil || s["x"] != nil { clear(p); glide(p) }
            let n = Int(num(s, "amount") ?? 10); for _ in 0..<min(60, abs(n)) { post(CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: n > 0 ? -1 : 1, wheel2: 0, wheel3: 0)); usleep(8_000) }
        case "menu": note("Menu: \(path.joined(separator: " › "))"); try menu(path)
        case "wait": usleep(UInt32(min(10, max(0, num(s, "amount") ?? 1)) * 1_000_000))
        default: throw Fail("Unknown step \(d).")
        }
    }

    private func type(_ s: String, _ t: Int) throws {
        for (i, line) in s.components(separatedBy: "\n").enumerated() {
            if i > 0 { try key("return") }
            // Short plain text goes key by key, like a real keyboard, because some apps read the key and not the letter.
            if line.count <= 160, line.allSatisfy({ Hands.keyFor($0) != nil }) {
                for c in line { try alive(t); let (code, shift) = Hands.keyFor(c)!, u = Array(String(c).utf16)
                    for down in [true, false] { let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: down); e?.flags = shift ? .maskShift : []; e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u); post(e) }; usleep(4_000) }
                continue
            }
            let u = Array(line.utf16); var k = 0
            while k < u.count {
                try alive(t); var n = min(16, u.count - k); if k + n < u.count, UTF16.isLeadSurrogate(u[k + n - 1]) { n -= 1 }
                let c = Array(u[k..<(k + n)])
                for down in [true, false] { let e = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: down); e?.flags = []; e?.keyboardSetUnicodeString(stringLength: n, unicodeString: c); post(e) }
                k += n; usleep(9_000)
            }
        }
    }

    static let codes: [String: Int] = {
        var m = ["return": kVK_Return, "enter": kVK_Return, "tab": kVK_Tab, "space": kVK_Space, "delete": kVK_Delete, "backspace": kVK_Delete, "forwarddelete": kVK_ForwardDelete, "escape": kVK_Escape, "esc": kVK_Escape, "up": kVK_UpArrow, "down": kVK_DownArrow, "left": kVK_LeftArrow, "right": kVK_RightArrow, "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown, "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "plus": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket, ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash, ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, "`": kVK_ANSI_Grave, "\\": kVK_ANSI_Backslash]
        let l = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z]
        for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() { m[String(c)] = l[i] }
        for (i, c) in [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9].enumerated() { m["\(i)"] = c }
        for (i, c) in [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12].enumerated() { m["f\(i + 1)"] = c }
        return m
    }()
    static func keyFor(_ c: Character) -> (Int, Bool)? {
        if c == " " { return (kVK_Space, false) }; let s = String(c)
        if let k = codes[s], s.count == 1 { return (k, false) }; if c.isUppercase, let k = codes[s.lowercased()] { return (k, true) }
        let up: [Character: String] = ["!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0", "_": "-", "+": "=", "{": "[", "}": "]", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/", "~": "`", "|": "\\"]
        return up[c].flatMap { codes[$0] }.map { ($0, true) }
    }
    private func key(_ k: String) throws {
        var f: CGEventFlags = [], code: Int?
        for p in k.lowercased().replacingOccurrences(of: " ", with: "").split(separator: "+").map(String.init) {
            switch p { case "cmd", "command": f.insert(.maskCommand); case "shift": f.insert(.maskShift); case "alt", "option", "opt": f.insert(.maskAlternate); case "ctrl", "control": f.insert(.maskControl); case "fn": f.insert(.maskSecondaryFn)
            default: code = Hands.codes[p] }
        }
        guard let code else { throw Fail("I don't know the key \(k).") }
        for down in [true, false] { let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: down); e?.flags = f; post(e); usleep(15_000) }
    }
    private func menu(_ path: [String]) throws {
        guard !path.isEmpty, let a = appAX(), var cur = el(get(a, kAXMenuBarAttribute)) else { throw Fail("No menu there.") }
        func norm(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "…", with: "").replacingOccurrences(of: "...", with: "").trimmingCharacters(in: .whitespaces) }
        for name in path {
            var kids = get(cur, kAXChildrenAttribute) as? [AXUIElement] ?? []
            if kids.count == 1, get(kids[0], kAXRoleAttribute) as? String == "AXMenu" { kids = get(kids[0], kAXChildrenAttribute) as? [AXUIElement] ?? [] }
            let names = kids.map { get($0, kAXTitleAttribute) as? String ?? "" }
            guard let i = names.firstIndex(where: { norm($0) == norm(name) }) else { throw Fail("No “\(name)” in that menu. It has: \(names.filter { !$0.isEmpty }.joined(separator: ", ")).") }
            cur = kids[i]
        }
        if get(cur, kAXEnabledAttribute) as? Bool == false { throw Fail("“\(path.last!)” is greyed out right now.") }
        AXUIElementPerformAction(cur, kAXPressAction as CFString)
    }

    // MARK: Mac
    private func open(_ w: String, _ t: Int) throws -> String {
        let s = w.trimmingCharacters(in: .whitespaces), ws = NSWorkspace.shared
        if s.contains("://") || s.hasPrefix("mailto:") || (s.range(of: #"^[\w-]+(\.[\w-]+)*\.[a-z]{2,}(/\S*)?$"#, options: .regularExpression) != nil && app(s) == nil) {
            guard let u = URL(string: s.contains(":") ? s : "https://" + s) else { throw Fail("That address doesn't look right.") }
            if !["https", "http", "mailto"].contains(u.scheme ?? "") { try ask("Open this special link: \(s.prefix(80))?", t) }
            note("Opening \(u.host ?? "mail")"); ws.open(u); let was = front?.processIdentifier; for _ in 0..<12 { usleep(40_000); if front?.processIdentifier != was { break } }; usleep(120_000); return "Opened \(u.absoluteString). Front app: \(front?.localizedName ?? "?")."
        }
        if s.hasPrefix("/") || s.hasPrefix("~") {
            let u = URL(fileURLWithPath: (s as NSString).expandingTildeInPath); guard FileManager.default.fileExists(atPath: u.path) else { throw Fail("There is nothing at \(s).") }
            var dir: ObjCBool = false; FileManager.default.fileExists(atPath: u.path, isDirectory: &dir)
            let safe = ["jpg", "jpeg", "png", "heic", "gif", "webp", "svg", "pdf", "txt", "md", "csv", "mov", "mp4", "m4v", "mp3", "wav", "m4a", "pages", "numbers", "key", "docx", "xlsx", "pptx", "psd", "ai", "fig", "swift", "json", "css"]
            if !safe.contains(u.pathExtension.lowercased()), !(dir.boolValue && u.pathExtension.isEmpty) { try ask("Open the file \(u.lastPathComponent)? This type can run code.", t) }
            note("Opening \(u.lastPathComponent)"); ws.open(u); usleep(500_000); return "Opened. Front app: \(front?.localizedName ?? "?")."
        }
        guard let u = app(s) else { throw Fail("I can't find an app called \(s).") }
        note("Opening \(u.deletingPathExtension().lastPathComponent)")
        let c = NSWorkspace.OpenConfiguration(); c.activates = true; ws.openApplication(at: u, configuration: c)
        for _ in 0..<100 { usleep(40_000); if front?.bundleURL?.standardizedFileURL == u.standardizedFileURL { usleep(60_000); return "open" } }
        return "Asked \(s) to open, but it isn't in front yet."
    }
    private func apps() -> [URL] { var all: [URL] = []
        for d in ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", NSHomeDirectory() + "/Applications", "/System/Library/CoreServices", "/System/Cryptexes/App/System/Applications"] { all += (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: d), includingPropertiesForKeys: nil).filter { $0.pathExtension == "app" }) ?? [] }
        return all }
    private func exact(_ n: String) -> URL? { let q = n.lowercased(); return apps().first { $0.deletingPathExtension().lastPathComponent.lowercased() == q } }
    private func app(_ n: String) -> URL? {
        let q = n.lowercased().replacingOccurrences(of: ".app", with: ""); let all = apps()
        let nm = { (u: URL) in u.deletingPathExtension().lastPathComponent.lowercased() }
        return all.first { nm($0) == q } ?? (q.count > 3 ? all.first { nm($0).hasSuffix(q) || nm($0).hasPrefix(q) } : nil)
    }
    private func shell(_ p: String, _ a: [String]) -> String {
        let x = Process(), o = Pipe(); x.executableURL = URL(fileURLWithPath: p); x.arguments = a; x.standardOutput = o; x.standardError = FileHandle.nullDevice
        guard (try? x.run()) != nil else { return "" }; let d = o.fileHandleForReading.readDataToEndOfFile(); x.waitUntilExit(); return String(decoding: d, as: UTF8.self)
    }
    private func script(_ s: String) throws -> String { let x = Process(), o = Pipe(), e = Pipe(); x.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); x.arguments = ["-e", s]; x.standardOutput = o; x.standardError = e; try x.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); x.waitUntilExit()
        if x.terminationStatus != 0 { throw Fail("macOS refused: " + String(decoding: e.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).prefix(200)) }
        return String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
    private func media(_ k: Int32) throws { try needAX(); for down in [true, false] { let f = down ? 0xA00 : 0xB00
        post(NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(f)), timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: (Int(k) << 16) | f, data2: -1)?.cgEvent) } }
    private func mac(_ d: String, _ v: Double?) throws -> String {
        switch d {
        case "status":
            note("Checking the systems"); let batt = shell("/usr/bin/pmset", ["-g", "batt"]).split(separator: "\n").dropFirst().first.map(String.init)?.components(separatedBy: "\t").last ?? "no battery"
            let vol = (try? script("output volume of (get volume settings)")) ?? "?"
            let free = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage).flatMap { $0 }.map { "\($0 / 1_000_000_000) GB" } ?? "?"
            return "Time: \(Date().formatted(date: .complete, time: .shortened))\nBattery: \(batt)\nVolume: \(vol)%\nFree disk: \(free)\nFront app: \(front?.localizedName ?? "?")\nRunning: \(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.localizedName).joined(separator: ", "))"
        case "volume": let n = Int(min(100, max(0, v ?? 50))); note("Volume \(n)%"); _ = try script("set volume output volume \(n)"); return "Volume is \(n)%."
        case "mute": note("Muting"); _ = try script("set volume with output muted"); return "Muted."
        case "unmute": note("Unmuting"); _ = try script("set volume without output muted"); return "Unmuted."
        case "playpause": note("Play / pause"); try media(16); return "Pressed play/pause."
        case "next": note("Next track"); try media(17); return "Skipped."
        case "previous": note("Previous track"); try media(18); return "Went back."
        case "dark_mode", "light_mode": note("Changing appearance"); _ = try script("tell application \"System Events\" to tell appearance preferences to set dark mode to \(d == "dark_mode")"); return "Done."
        case "lock": note("Locking"); try needAX(); try key("ctrl+cmd+q"); return "Locked."
        case "sleep_display": note("Display off"); _ = shell("/usr/bin/pmset", ["displaysleepnow"]); return "Display is off."
        default: throw Fail("Unknown control.")
        }
    }
    private func remind(_ title: String, _ when: String?) throws -> String {
        let st = EKEventStore(), sem = DispatchSemaphore(value: 0); var ok = false
        st.requestFullAccessToReminders { g, _ in ok = g; sem.signal() }; _ = sem.wait(timeout: .now() + 60)
        guard ok, let cal = st.defaultCalendarForNewReminders() else { throw Fail("Sage isn't allowed to use Reminders. The user can switch it on in System Settings, Privacy & Security, Reminders.") }
        let r = EKReminder(eventStore: st); r.title = title; r.calendar = cal
        if let when { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; guard let d = f.date(from: when) else { throw Fail("Give the time as yyyy-MM-dd HH:mm.") }
            r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: d); r.addAlarm(EKAlarm(absoluteDate: d)) }
        note("Adding a reminder"); try st.save(r, commit: true); return "Reminder saved" + (when.map { " for \($0)." } ?? ".")
    }
}
