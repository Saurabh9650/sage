// Developer checks, only used when SAGE_TEST is set: draws the HUD to files, checks the safety rules, asks the questions given.
import AppKit
import SwiftUI
import AVFoundation

enum Test {
    static func run(_ d: AppDelegate) {
        let c = d.core, env = ProcessInfo.processInfo.environment, out = env["SAGE_TEST"]!; c.mouth.muted = true
        func q(_ s: [String: Any], _ app: String = "Safari", _ t: String = "", _ f: String = "") -> Bool { c.hands.question(s, app: app, target: t, focus: f) != nil }
        let checks: [(String, Bool)] = [
            ("send asks", q(["do": "click"], "Mail", "Send")), ("place order asks", q(["do": "click"], "Safari", "Place order")), ("don't save asks", q(["do": "click"], "Pages", "Don’t Save")),
            ("menu bin asks", q(["do": "menu"], "Finder", "Move to Bin")), ("terminal asks", q(["do": "type", "text": "ls"], "Terminal")), ("return in chat asks", q(["do": "key", "key": "return"], "WhatsApp")),
            ("newline in chat asks", q(["do": "type", "text": "hi\n"], "Messages")), ("cmd return asks", q(["do": "key", "key": "cmd+return"])), ("cmd delete asks", q(["do": "key", "key": "cmd+delete"], "Finder")),
            ("model question asks", q(["do": "click", "confirm": "Sure?"], "Safari", "OK")), ("plain click free", !q(["do": "click"], "Safari", "Search")), ("search return free", !q(["do": "key", "key": "return"], "Safari", "", "AXTextField")), ("sender free", !q(["do": "click"], "Mail", "Sender")),
            ("yes", Core.yesNo("Yes, go ahead.") == true), ("no", Core.yesNo("no don't") == false), ("yes but not", Core.yesNo("yes actually don't") == false), ("haan", Core.yesNo("haan kar do") == true), ("haan hindi", Core.yesNo("हाँ, भेज दो") == true), ("nahi", Core.yesNo("nahi rehne do") == false), ("haan mat", Core.yesNo("haan mat karo") == false), ("nahi hindi", Core.yesNo("नहीं") == false),
            ("wake", Ears.afterWake("Hey Sage, open my calendar") == "open my calendar"), ("wake hindi", Ears.afterWake("Sage mera calendar kholo") == "mera calendar kholo"), ("hey say", Ears.afterWake("Hey, say. ") == ""), ("say alone", Ears.afterWake("say hello") == nil), ("wake not mid", Ears.afterWake("she gave sage advice") == nil), ("not usage", Ears.afterWake("usage is high") == nil),
            ("pause mein", Core.dangling("Calculator mein")), ("pause and", Core.dangling("open safari and")), ("whole", !Core.dangling("what time is it?")), ("whole hindi", !Core.dangling("aaj ka mausam kaisa hai")),
            ("unclear", Core.yesNo("what is it") == nil)]
        let has: (String) -> Bool = { ["safari", "google chrome", "system settings", "notes"].contains($0) }
        for (t, w) in [("Open Safari.", Quick.Do.app("safari")), ("safari kholo", .app("safari")), ("mera notes khol do", .app("notes")), ("open youtube", .site("youtube", Quick.sites["youtube"]!)), ("volume 40", .mac("volume", 40, "volume 40")), ("awaaz kam karo", .mac("down", nil, "volume down")), ("scroll down", .scroll(14)), ("open the last email from Priya", nil), ("open safari and find flights", nil), ("mute the call with mum", nil), ("play the video about cats", nil), ("go back to the plan we made", nil)] as [(String, Quick.Do?)] { let g = Quick.parse(t, app: has); if g != w { print("FAIL quick", t, String(describing: g)) } }
        for (t, w) in [("open safari and", true), ("safari kholo aur", true), ("open safari", false), ("open the last mail and reply", false), ("open safari and find flights", true)] { if (Quick.lead(t, app: has) != nil) != w { print("FAIL lead", t) } }
        for (n, ok) in checks { print(ok ? "ok  " : "FAIL", n) }
        func snap(_ n: String, _ w: CGFloat, _ h: CGFloat) { let v = NSHostingView(rootView: Root(core: c)); v.frame = CGRect(x: 0, y: 0, width: w, height: h); let win = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false); win.isReleasedWhenClosed = false; win.backgroundColor = .clear; win.contentView = v; v.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.35)); let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(n).png")) }
        if env["SAGE_SNAP"] != nil {
            let keep = c.lines, p = c.perms
            c.perms = .init(mic: true, ax: true, screen: true)
            c.lines = [Line(who: .you, text: "Open Notes and add milk and coffee to my shopping list"), Line(who: .sage, text: "On it."), Line(who: .step, text: "Opening Notes"), Line(who: .step, text: "Typing milk, coffee"), Line(who: .sage, text: "Milk and coffee are on your shopping list.")]; c.mood = .speaking; snap("2-chat", 420, 680)
            c.compact = false; snap("2-full", 420, 680); c.compact = true
            c.live = true; c.mood = .listening; snap("3-listen", 560, 66); c.partial = "calculator kholo aur pacchis guna"; snap("4-hear", 560, 66); c.partial = ""; c.live = false
            c.mood = .acting; c.doing = "Clicking “Compose”"; snap("5-work", 560, 66); c.doing = ""; c.mood = .idle; c.paused = true; snap("6-paused", 560, 120); c.paused = false; c.answer = "भारत की राजधानी नई दिल्ली है।"; snap("7-answer", 560, 120); c.answer = ""
            c.compact = false; c.showSettings = true; c.mood = .idle; snap("8-settings", 420, 680); c.showSettings = false; c.lines = keep; c.perms = p; c.rest()
        }
        if let secs = env["SAGE_GET"].flatMap(Double.init) {      // tries the free brain's download for this many seconds
            let f = Free.shared, t = Date(); print("before:", f.state); f.download(); var last = Date.distantPast
            while Date().timeIntervalSince(t) < secs { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); if Date().timeIntervalSince(last) > 2 { last = Date(); print(String(format: "%.0fs", Date().timeIntervalSince(t)), f.state) }; if f.state == .ready { break }; if case .failed = f.state { break } }
            print("after:", f.state); fflush(stdout)
        }
        if env["SAGE_MOUTH"] != nil {
            c.mouth.silent(); c.mouth.muted = false; let q = c.mouth.onQuiet, t = Date(); var top: Float = 0, quiet = 0; c.mouth.onQuiet = { quiet += 1; print(String(format: "finished speaking after %.1fs", Date().timeIntervalSince(t))); q() }
            c.mouth.add("नमस्ते। आपकी meeting पाँच बजे है। "); c.mouth.flush()
            while quiet == 0, Date().timeIntervalSince(t) < 15 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)); top = max(top, c.mouth.level) }
            print("loudness seen", top > 0.05 ? "ok" : "FAIL"); c.mouth.say("यह वाक्य बीच में रुक जाना चाहिए, क्योंकि यह बहुत लंबा है और चलता ही रहता है।"); RunLoop.main.run(until: Date().addingTimeInterval(1.8)); c.mouth.hush(); print("stopped", c.mouth.speaking ? "FAIL" : "ok")
            c.mouth.say("फिर से।"); RunLoop.main.run(until: Date().addingTimeInterval(3)); print("speaks again", quiet == 2 ? "ok" : "FAIL \(quiet)"); c.mouth.muted = true
        }
        if let says = env["SAGE_VOICE"], let n = Neural(dir: Mouth.folder) {
            c.ears.fake = true; c.mouth.silent(); c.mouth.muted = false; let f = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
            for s in says.components(separatedBy: "|") {
                var w: [Float] = []; for part in s.components(separatedBy: "~") { if !w.isEmpty { w += [Float](repeating: 0, count: 22000) }; w += part.trimmingCharacters(in: .whitespaces).isEmpty ? [] : n.speak(part, voice: "M2") ?? [] }     // ~ is a half-second pause
                let end = Double(w.lastIndex { abs($0) > 0.02 } ?? 0) / 44100; w += [Float](repeating: 0, count: 44100 * 12); for i in w.indices { w[i] += Float.random(in: -0.003...0.003) }
                var begun = 0.0, heard = 0.0, spoke = 0.0, got = "", i = 0; let done = c.ears.onDone, count = c.lines.count; c.ears.onDone = { t in heard = Date().timeIntervalSince1970; got += (got.isEmpty ? "" : " + ") + t + String(format: " [%.2fs]", heard - begun - end); done(t) }
                c.setLive(true); let t0 = Date().timeIntervalSince1970; begun = t0
                while Date().timeIntervalSince1970 - t0 < end + 9, spoke == 0 { while Double(i) / 44100 < Date().timeIntervalSince1970 - t0, i + 1024 < w.count { let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 1024)!; b.frameLength = 1024; for k in 0..<1024 { b.floatChannelData![0][k] = w[i + k] }; c.ears.box.push(b); i += 1024 }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.01)); if Date().timeIntervalSince1970 - t0 > end + 0.9, c.mouth.level > 0.03 || (heard > 0 && !c.working && c.mood == .listening) { spoke = Date().timeIntervalSince1970 } }
                print(String(format: "VOICE \"%@\"\n   heard \"%@\" %.2fs after you stop, answered at %.2fs", s, got, heard - t0 - end, spoke - t0 - end)); for l in c.lines.dropFirst(count) where l.who != .you { print("   \(l.who): \(l.text)") }
                c.ears.onDone = done; c.stop(); c.setLive(false); RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            }
            c.setLive(false); c.mouth.muted = true
        }
        var asks = (env["SAGE_ASK"] ?? "").components(separatedBy: "|").filter { !$0.isEmpty }, t0 = Date(), shown = 0
        c.hands.confirm = { print("CONFIRM? \($0) -> no"); return false }
        func next() { if asks.isEmpty { print("END"); fflush(stdout); NSApp.terminate(nil); return }; let a = asks.removeFirst(); t0 = Date(); c.voiced = ""; shown = c.lines.count; if env["SAGE_REAL"] != nil { NSApp.activate(ignoringOtherApps: true); d.panel.makeKeyAndOrderFront(nil) }; let bits = a.components(separatedBy: " >> "); c.typed(bits[0])        // "a >> b": says b while a is still running; "a >> @": you take over, then continue
            guard bits.count > 1 else { return }; var fired = false
            Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { t in guard !fired, c.mood == .acting else { return }; fired = true; t.invalidate()
                if bits[1] == "@" { c.takeover(); print("  taken over, paused:", c.paused, "working:", c.working); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { print("  still paused:", c.paused); c.typed("continue") } } else { c.typed(bits[1]) } } }
        c.onFinish = { let at = Date().timeIntervalSince(t0); print("ORDER", c.lines.dropFirst(shown).first?.text ?? "?"); for l in c.lines.dropFirst(shown + 1) { print("  \(l.who): \(l.text)") }; print("  SPOKEN:", c.voiced.isEmpty ? "nothing" : c.voiced, String(format: "(%.2fs)", at)); if !c.board.marks.isEmpty { print("  DRAWN:", c.board.marks.map { "\($0.text) at \(Int($0.at.x)),\(Int($0.at.y))" }, "overlay visible:", d.glass.isVisible) }; fflush(stdout); Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { _ in next() } }
        print("permissions:", Core.Perms.now(), "trouble:", c.lines.filter { $0.who == .trouble }.map(\.text))
        if env["SAGE_REAL"] != nil { print("sage window active:", NSApp.isActive, "key:", d.panel.isKeyWindow) }
        next()
    }
}
