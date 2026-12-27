// Voice: ears that follow Hindi, English and a mix of both, and a natural mouth. Both run on this Mac.
import AVFoundation
import Speech

/// One listening session. Sound goes in, words come out as they are recognised.
final class Listener: @unchecked Sendable {
    static let locale = Locale(identifier: "mul_IN")
    private let l = NSLock(); private var cont: AsyncStream<AnalyzerInput>.Continuation?, conv: AVAudioConverter?, fmt: AVAudioFormat?, held: [AVAudioPCMBuffer] = [], dead = false
    private var job: Task<Void, Never>?, an: SpeechAnalyzer?

    private static func make() -> SpeechTranscriber { SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: []) }
    /// Fetches Apple's Indian language model once if this Mac doesn't have it.
    static func prepare() async -> Bool {
        do { if let r = try await AssetInventory.assetInstallationRequest(supporting: [make()]) { try await r.downloadAndInstall() }; return true } catch { return false }
    }
    /// said(finished words, words still being worked out, this part is final)
    init(_ said: @escaping @Sendable (String, Bool) -> Void, failed: @escaping @Sendable () -> Void) {
        job = Task { [weak self] in
            do {
                let t = Listener.make(), a = SpeechAnalyzer(modules: [t]); guard let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { failed(); return }
                let ctx = AnalysisContext(); ctx.contextualStrings[.general] = ["Sage", "Hey Sage"]; try? await a.setContext(ctx)
                let (s, c) = AsyncStream<AnalyzerInput>.makeStream(); guard let self, self.open(c, f, a) else { return }
                try await a.start(inputSequence: s)
                for try await r in t.results { said(String(r.text.characters), r.isFinal) }
            } catch { if !Task.isCancelled { failed() } }
        }
    }
    private func open(_ c: AsyncStream<AnalyzerInput>.Continuation, _ f: AVAudioFormat, _ a: SpeechAnalyzer) -> Bool {
        l.lock(); defer { l.unlock() }; if dead { return false }; cont = c; fmt = f; an = a; let h = held; held = []; h.forEach(send); return true
    }
    func push(_ b: AVAudioPCMBuffer) { l.lock(); defer { l.unlock() }; if dead { return }; if cont == nil { if held.count < 200, let c = b.copy() as? AVAudioPCMBuffer { held.append(c) } } else { send(b) } }
    private func send(_ b: AVAudioPCMBuffer) {
        guard let fmt else { return }
        if conv == nil || conv!.inputFormat != b.format { conv = AVAudioConverter(from: b.format, to: fmt); conv?.primeMethod = .none }
        guard let conv, let o = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * fmt.sampleRate / b.format.sampleRate) + 32) else { return }
        var fed = false; conv.convert(to: o, error: nil) { _, s in if fed { s.pointee = .noDataNow; return nil }; fed = true; s.pointee = .haveData; return b }
        if o.frameLength > 0 { cont?.yield(AnalyzerInput(buffer: o)) }
    }
    /// Ask for the last words now, without closing the session.
    func settle() { l.lock(); let a = an; l.unlock(); Task { try? await a?.finalize(through: nil) } }
    func close() { l.lock(); dead = true; cont?.finish(); cont = nil; held = []; let a = an; an = nil; l.unlock(); job?.cancel(); Task { await a?.cancelAndFinishNow() } }
}

final class MicBox: @unchecked Sendable {
    private let l = NSLock(); private var to: Listener?, lev: Float = 0, floor: Float = 0.02, voiceAt = Date()
    func set(_ x: Listener?) { l.lock(); to = x; if x == nil { lev = 0 }; l.unlock() }
    var level: Float { l.lock(); defer { l.unlock() }; return lev }
    var silence: Double { l.lock(); defer { l.unlock() }; return Date().timeIntervalSince(voiceAt) }
    static func loud(_ b: AVAudioPCMBuffer) -> Float { let n = Int(b.frameLength); guard let c = b.floatChannelData?[0], n > 0 else { return 0 }; var s: Float = 0; for i in stride(from: 0, to: n, by: 4) { s += c[i] * c[i] }; return sqrt(s / Float(max(1, n / 4))) }
    func push(_ b: AVAudioPCMBuffer) { let s = min(1, MicBox.loud(b) * 9); l.lock(); lev = lev * 0.6 + s * 0.4; floor = s < floor ? floor * 0.7 + s * 0.3 : min(0.25, floor * 1.004 + 0.00002); if s > max(0.03, floor * 2.6) { voiceAt = Date() }; let q = to; l.unlock(); q?.push(b) }
}

final class Ears {
    var onWake: () -> Void = {}, onPartial: (String) -> Void = { _ in }, onDone: (String) -> Void = { _ in }, onProblem: (String) -> Void = { _ in }
    let box = MicBox()
    private(set) var capturing = false                 // you are talking to Sage right now
    var wakeOn = false, fake = false            // fake: checks feed in recorded sound instead of the microphone
    private var engine = AVAudioEngine(), ear: Listener?, gen = 0, done = "", text = "", quiet: Timer?, running = false, obs: NSObjectProtocol?, fails = 0

    static var allowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    /// "Sage" counts only at the start of what you say, because it is also an ordinary word.
    static let wake = try! NSRegularExpression(pattern: #"(?:^|[.!?।,]\s*)(?:(?:hey|hi|hello|ok|okay|a|he|hay|suno|are|arey|हे|अरे|सुनो)[,\s]+)?(?:sage|saje|sej|seij|sayj|सेज|सेज़|सेजे|(?<=hey[, ]|hey, )say)\b[,.!?।\s]*"#, options: .caseInsensitive)
    static func afterWake(_ s: String) -> String? { let m = wake.matches(in: s, range: NSRange(s.startIndex..., in: s)); guard let r = m.last.flatMap({ Range($0.range, in: s) }) else { return nil }; return String(s[r.upperBound...]) }

    /// Sit quietly and wait for the name. Only ever done on this Mac, never online.
    func idle() { capturing = false; quiet?.invalidate(); if wakeOn, Ears.allowed { begin() } else { off() } }
    func listen() { guard fake || Ears.allowed else { onProblem("I need the microphone permission first."); return }; capturing = true; begin(); if running || fake { arm(8) } }
    func off() { capturing = false; gen += 1; quiet?.invalidate(); early?.invalidate(); box.set(nil); ear?.close(); ear = nil; if running { engine.inputNode.removeTap(onBus: 0); engine.stop(); running = false } }
    /// stay: hand over what you said and keep the microphone open for more.
    var stay = false
    func finish() { guard capturing else { return }; let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !stay { off(); onDone(t); return }; if t.isEmpty { return }
        let clean = final; done = ""; text = ""; asked = false; final = false; early?.invalidate(); quiet?.invalidate(); if !clean { begin() }; onDone(t) }
    private func arm(_ s: Double) { quiet?.invalidate(); quiet = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.finish() } }

    private func begin() {
        gen += 1; let g = gen; ear?.close(); text = ""; done = ""; asked = false; final = false; early?.invalidate()
        ear = Listener({ [weak self] s, fin in DispatchQueue.main.async { self?.heard(g, s, fin) } }, failed: { [weak self] in DispatchQueue.main.async { self?.broke(g) } }); box.set(ear)
        if fake { return }
        if !running {
            let f = engine.inputNode.outputFormat(forBus: 0); guard f.sampleRate > 0, f.channelCount > 0 else { off(); onProblem("I can't find a microphone."); return }
            let b = box; engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: f) { @Sendable buf, _ in b.push(buf) }
            engine.prepare(); do { try engine.start(); running = true } catch { engine.inputNode.removeTap(onBus: 0); off(); onProblem("The microphone wouldn't start."); return }
            if obs == nil { obs = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] n in
                guard let self, self.running, (n.object as? AVAudioEngine) === self.engine else { return }; let c = self.capturing; self.off(); self.engine = AVAudioEngine(); if c { self.listen() } else { self.idle() } } }
        }
    }
    private var changed = Date(), early: Timer?
    var unfinished: (String) -> Bool = { _ in false }
    private var asked = false, final = false
    /// A short quiet moment: ask for the last words. Still quiet once they are in: you have finished. If you carry on, so does Sage.
    private func watchEnd() { guard early?.isValid != true else { return }; early = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] t in guard let s = self, s.capturing else { t.invalidate(); return }
        let q = s.box.silence; if q < 0.3 { s.asked = false; return }
        if !s.asked { s.asked = true; s.final = false; s.ear?.settle() }
        let ended = s.text.trimmingCharacters(in: .whitespaces).last.map { ".?!।".contains($0) } == true
        if q > (s.unfinished(s.text) ? 1.5 : s.final ? (ended ? 0.42 : 0.55) : 1.2), Date().timeIntervalSince(s.changed) > 0.05 { t.invalidate(); s.finish() } } }
    private func broke(_ g: Int) {
        guard g == gen else { return }; let c = capturing; off(); fails += 1
        if c { onProblem("I couldn't hear that. The Hindi and English listening files may still be downloading, so try again in a minute.") }
        else { DispatchQueue.main.asyncAfter(deadline: .now() + min(60, Double(fails * fails * 2))) { [weak self] in if let self, self.gen == g + 1 { self.idle() } } }
    }
    private func heard(_ g: Int, _ s: String, _ fin: Bool) {
        guard g == gen else { return }; fails = 0; let all = done + s; if fin { done = all + " " }
        if !capturing {
            guard let rest = Ears.afterWake(all) else { if fin { done = "" }; return }
            capturing = true; onWake(); text = rest
        } else { text = Ears.afterWake(all) ?? all }
        onPartial(text); changed = Date(); let empty = text.trimmingCharacters(in: .whitespaces).isEmpty; arm(empty ? 6 : 2.5); if fin, asked { final = true }; if !empty { watchEnd() }
    }
}

/// Speaks sentence by sentence: the next one is prepared while the current one plays.
final class Mouth {
    var onStart: () -> Void = {}, onQuiet: () -> Void = {}, muted = false
    private let work = DispatchQueue(label: "sage.mouth", qos: .userInitiated), engine = AVAudioEngine(), node = AVAudioPlayerNode(), fmt = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private let lock = NSLock(); private var _gen = 0, _lev: Float = 0
    private var brain: Neural?, buf = "", waiting = 0
    var speaking: Bool { waiting > 0 }
    var level: Float { lock.lock(); defer { lock.unlock() }; return waiting > 0 ? _lev : 0 }
    private var gen: Int { lock.lock(); defer { lock.unlock() }; return _gen }

    static var voice: String { let v = UserDefaults.standard.string(forKey: "voice2") ?? "M4"; return Neural.voices.contains(v) ? v : "M4" }
    static var feminine: Bool { voice.hasPrefix("F") }
    static func label(_ v: String) -> String { (v.hasPrefix("F") ? "Female " : "Male ") + v.dropFirst() }
    static var folder: String { (Bundle.main.resourcePath ?? "") + "/voice" }

    func silent() { engine.mainMixerNode.outputVolume = 0 }     // for checks
    init() {
        engine.attach(node); engine.connect(node, to: engine.mainMixerNode, format: fmt)
        node.installTap(onBus: 0, bufferSize: 1024, format: fmt) { [weak self] b, _ in let s = min(1, MicBox.loud(b) * 6); guard let m = self else { return }; m.lock.lock(); m._lev = m._lev * 0.5 + s * 0.5; m.lock.unlock() }
        work.async { [self] in brain = Neural(dir: Mouth.folder); _ = brain?.speak("Hello.", voice: Mouth.voice, steps: 2) }     // warm up
    }
    func add(_ s: String) { buf += s; while let r = buf.range(of: #"[.!?…।]["')”]?\s|\n"#, options: .regularExpression) { let p = String(buf[..<r.upperBound]); buf = String(buf[r.upperBound...]); say(p) }
        if waiting == 0, buf.count > 40, let r = buf.range(of: #"[,;:]\s"#, options: .regularExpression), buf.distance(from: buf.startIndex, to: r.upperBound) > 14 { let p = String(buf[..<r.upperBound]); buf = String(buf[r.upperBound...]); say(p) } }     // start talking at the first comma
    func flush() { let b = buf; buf = ""; say(b) }
    func say(_ s: String) {
        guard !muted, s.rangeOfCharacter(from: .alphanumerics) != nil else { return }
        let g = gen, v = Mouth.voice; waiting += 1; let first = waiting == 1; if first { onStart() }
        work.async { [self] in
            guard gen == g else { return }
            guard let w = brain?.speak(s, voice: v, steps: first ? 6 : 8), gen == g, let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(w.count + 5300)) else { DispatchQueue.main.async { self.ended(g) }; return }
            b.frameLength = AVAudioFrameCount(w.count + 5300); let p = b.floatChannelData![0]; w.withUnsafeBufferPointer { p.update(from: $0.baseAddress!, count: w.count) }; (p + w.count).update(repeating: 0, count: 5300)   // a short breath between sentences
            DispatchQueue.main.async { [self] in
                guard gen == g else { return }
                if !engine.isRunning { engine.prepare(); do { try engine.start() } catch { ended(g); return } }
                node.scheduleBuffer(b, completionCallbackType: .dataPlayedBack) { [weak self] _ in DispatchQueue.main.async { self?.ended(g) } }; if !node.isPlaying { node.play() }; Hands.tick("voice starts")
            }
        }
    }
    func hush() { lock.lock(); _gen += 1; lock.unlock(); buf = ""; waiting = 0; node.stop() }
    private func ended(_ g: Int) { guard g == gen, waiting > 0 else { return }; waiting -= 1; if waiting == 0 { engine.pause(); onQuiet() } }
}
