// Neural: a natural voice for Hindi and English that runs on this Mac (Supertonic 3, OpenRAIL-M licence).
import Foundation
import Engine

final class Neural {
    struct Tensor { var f: [Float]; var i: [Int64]; var d: [Int64]; init(f: [Float] = [], i: [Int64] = [], d: [Int64]) { self.f = f; self.i = i; self.d = d } }
    static let voices = ["M1", "M2", "M3", "M4", "M5", "F1", "F2", "F3", "F4", "F5"]
    let rate = 44100.0
    private let dur, enc, vec, voc: UnsafeMutableRawPointer, index: [Int64], dir: String, chunk = 512 * 6, dims = 24 * 6
    private var styles: [String: (Tensor, Tensor)] = [:]

    init?(dir: String) {
        self.dir = dir; let t = Int32(4), o = dir + "/onnx/"
        guard let d = try? Data(contentsOf: URL(fileURLWithPath: o + "unicode_indexer.json")), let ix = try? JSONDecoder().decode([Int64].self, from: d),
              let a = net_open(o + "duration_predictor.onnx", t), let b = net_open(o + "text_encoder.onnx", t), let c = net_open(o + "vector_estimator.onnx", t), let e = net_open(o + "vocoder.onnx", t) else { return nil }
        index = ix; dur = a; enc = b; vec = c; voc = e
    }
    private func style(_ v: String) -> (Tensor, Tensor)? {
        if let s = styles[v] { return s }
        struct S: Decodable { struct C: Decodable { let data: [[[Float]]]; let dims: [Int64] }; let style_ttl, style_dp: C }
        guard let d = try? Data(contentsOf: URL(fileURLWithPath: "\(dir)/voice_styles/\(v).json")), let s = try? JSONDecoder().decode(S.self, from: d) else { return nil }
        let r = (Tensor(f: s.style_ttl.data.flatMap { $0.flatMap { $0 } }, d: s.style_ttl.dims), Tensor(f: s.style_dp.data.flatMap { $0.flatMap { $0 } }, d: s.style_dp.dims)); styles[v] = r; return r
    }
    private func run(_ net: UnsafeMutableRawPointer, _ ins: [(String, Tensor)], _ out: String) -> [Float]? {
        var keep: [UnsafeMutableRawPointer] = [], a: [NetIn] = []; defer { keep.forEach { free($0) } }
        for (n, t) in ins {
            let name = strdup(n)!, dm = UnsafeMutablePointer<Int64>(OpaquePointer(malloc(t.d.count * 8)!)); for (i, x) in t.d.enumerated() { dm[i] = x }
            let isI = !t.i.isEmpty, bytes = isI ? t.i.count * 8 : t.f.count * 4, p = malloc(max(8, bytes))!
            if isI { t.i.withUnsafeBytes { _ = memcpy(p, $0.baseAddress!, bytes) } } else { t.f.withUnsafeBytes { _ = memcpy(p, $0.baseAddress!, bytes) } }
            keep.append(UnsafeMutableRawPointer(name)); keep.append(UnsafeMutableRawPointer(dm)); keep.append(p); a.append(NetIn(name: name, data: p, dims: dm, rank: Int32(t.d.count), isInt: isI ? 1 : 0))
        }
        var o: UnsafeMutablePointer<Float>?; let n = net_run(net, a, Int32(a.count), out, &o); guard n >= 0, let o else { return nil }; defer { free(o) }
        return Array(UnsafeBufferPointer(start: o, count: Int(n)))
    }

    static func isHindi(_ s: String) -> Bool { s.unicodeScalars.contains { (0x900...0x97F).contains($0.value) } }
    static func clean(_ s: String) -> String {
        var t = s
        for (a, b) in [("॥", "।"), ("—", ", "), ("–", "-"), ("‑", "-"), ("“", "\""), ("”", "\""), ("‘", "'"), ("’", "'"), ("₹", " रुपये "), ("%", isHindi(s) ? " प्रतिशत" : " percent"), ("&", isHindi(s) ? " और " : " and "), ("@", " at "), ("…", "...")] { t = t.replacingOccurrences(of: a, with: b) }
        t = t.replacingOccurrences(of: #"[*_`#>\[\]|\\/→←~^{}<]"#, with: " ", options: .regularExpression)
        t = String(String.UnicodeScalarView(t.unicodeScalars.filter { !($0.properties.isEmojiPresentation || (0x2600...0x27BF).contains($0.value) || $0.value >= 0x1F000) }))
        t = t.replacingOccurrences(of: #"\s+([,.!?;:])"#, with: "$1", options: .regularExpression).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        if let l = t.last, !"।.!?;:,'\")".contains(l) { t += "." }
        return t
    }

    /// One sentence in, sound out (mono, 44.1 kHz). Nil when there is nothing to say.
    func speak(_ text: String, voice: String, speed: Float = 1.05, steps: Int = 8) -> [Float]? {
        let t = Neural.clean(text); guard t.rangeOfCharacter(from: .alphanumerics) != nil, let (ttl, dp) = style(voice) else { return nil }
        let l = Neural.isHindi(t) ? "hi" : "en", s = "<\(l)>\(t)</\(l)>".decomposedStringWithCompatibilityMapping
        let ids = s.unicodeScalars.map { Int($0.value) < index.count ? index[Int($0.value)] : -1 }.filter { $0 >= 0 }, n = Int64(ids.count)
        let id = Tensor(i: ids, d: [1, n]), tm = Tensor(f: [Float](repeating: 1, count: ids.count), d: [1, 1, n])
        guard let d = run(dur, [("text_ids", id), ("style_dp", dp), ("text_mask", tm)], "duration")?.first, d > 0, d < 60, let em = run(enc, [("text_ids", id), ("style_ttl", ttl), ("text_mask", tm)], "text_emb") else { return nil }
        let len = Int(d / speed * Float(rate)), L = (len + chunk - 1) / chunk; guard L > 0 else { return nil }
        let emb = Tensor(f: em, d: [1, Int64(em.count) / n, n]), lm = Tensor(f: [Float](repeating: 1, count: L), d: [1, 1, Int64(L)]), total = Tensor(f: [Float(steps)], d: [1])
        var x = (0..<(dims * L)).map { _ in sqrt(-2 * log(Float.random(in: 0.0001...1))) * cos(2 * .pi * Float.random(in: 0...1)) }
        let shape = [1, Int64(dims), Int64(L)]
        for k in 0..<steps { guard let y = run(vec, [("noisy_latent", Tensor(f: x, d: shape)), ("text_emb", emb), ("style_ttl", ttl), ("latent_mask", lm), ("text_mask", tm), ("current_step", Tensor(f: [Float(k)], d: [1])), ("total_step", total)], "denoised_latent") else { return nil }; x = y }
        guard let w = run(voc, [("latent", Tensor(f: x, d: shape))], "wav_tts") else { return nil }
        return Array(w.prefix(len))
    }
}
