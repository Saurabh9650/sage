// Quick: everyday commands done on the spot, without asking the brain. Only whole, unmistakable commands count.
import AppKit

enum Quick {
    enum Do: Equatable { case app(String), site(String, String), mac(String, Double?, String), key(String, String), scroll(Double), quit(String) }
    static let sites = ["youtube": "https://www.youtube.com", "gmail": "https://mail.google.com", "google": "https://www.google.com", "instagram": "https://www.instagram.com", "whatsapp web": "https://web.whatsapp.com", "linkedin": "https://www.linkedin.com", "twitter": "https://x.com", "facebook": "https://www.facebook.com", "pinterest": "https://www.pinterest.com", "chatgpt": "https://chatgpt.com", "claude": "https://claude.ai", "github": "https://github.com", "google drive": "https://drive.google.com", "google docs": "https://docs.google.com", "google calendar": "https://calendar.google.com", "google maps": "https://maps.google.com", "netflix": "https://www.netflix.com", "amazon": "https://www.amazon.in", "youtube studio": "https://studio.youtube.com", "spotify": "https://open.spotify.com", "behance": "https://www.behance.net", "dribbble": "https://dribbble.com"]
    static let alias = ["chrome": "google chrome", "settings": "system settings", "vs code": "visual studio code", "facetime": "facetime", "कैलकुलेटर": "calculator", "सफारी": "safari", "यूट्यूब": "youtube", "क्रोम": "google chrome", "कैलेंडर": "calendar", "नोट्स": "notes"]
    /// The first half of "open X and …", caught while you are still talking.
    static func lead(_ s: String, app: (String) -> Bool) -> (Do, String)? {
        let l = s.lowercased().trimmingCharacters(in: .whitespaces)
        guard let x = m(#"(?:please )?((?:open|launch) (?:the )?.{2,24}?),? (?:and|then|aur|phir)(?: .*)?|((?:mera |meri )?.{2,24}? (?:kholo|khol do|खोलो|खोल दो)),? (?:aur|phir|fir|और|फिर)(?: .*)?"#, l) else { return nil }
        let w = x.dropFirst().first { !$0.isEmpty } ?? ""; guard let d = parse(w, app: app) else { return nil }
        switch d { case .app, .site: return (d, w); default: return nil }
    }
    static func words(_ d: Do) -> String { switch d { case .app(let n): "Opened \(n.capitalized)"; case .site(let n, _): "Opened \(n.capitalized)"; case .mac(_, _, let w), .key(_, let w): w.prefix(1).uppercased() + w.dropFirst(); case .scroll(let n): n > 0 ? "Scrolled down" : "Scrolled up"; case .quit(let n): "Closed \(n.capitalized)" } }
    private static func m(_ p: String, _ s: String) -> [String]? {
        guard let r = try? NSRegularExpression(pattern: "^(?:" + p + ")$", options: .caseInsensitive), let x = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<x.numberOfRanges).map { Range(x.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    }
    static func parse(_ raw: String, app: (String) -> Bool) -> Do? {
        var s = raw.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .!?।,\n")).replacingOccurrences(of: ",", with: "")
        s = s.replacingOccurrences(of: #"^(please|can you|could you|zara|jara|abhi|ab|ज़रा)\s+|\s+(please|now|for me|na|ना|zara)$"#, with: "", options: .regularExpression)
        let opened = m(#"(?:open|launch|start|go to)(?: up)?(?: the| my)? (.+?)(?: app)?"#, s)?[1] ?? m(#"(?:mera |meri |मेरा |मेरी )?(.+?)(?: app)? (?:ko )?(?:kholo|khol do|khol dijiye|open karo|open kar do|chalu karo|खोलो|खोल दो|ओपन करो)"#, s)?[1]
        if var n = opened, n.split(separator: " ").count <= 3 { n = alias[n] ?? n; if app(n) { return .app(n) }; if let u = sites[n] { return .site(n, u) }; return nil }
        if m(#"close (?:this |the )?tab|(?:ye |yeh )?tab band (?:karo|kar do)"#, s) != nil { return .key("cmd+w", "closed the tab") }
        if var n = m(#"(?:close|quit|exit)(?: the| my)? (.+?)(?: app)?"#, s)?[1] ?? m(#"(.+?)(?: app)? (?:ko )?(?:band karo|band kar do|close karo|close kar do|बंद करो|बंद कर दो)"#, s)?[1], n.split(separator: " ").count <= 3 { n = alias[n] ?? n; if app(n) { return .quit(n) }; return nil }
        func q(_ x: String) -> String { x.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        if let t = m(#"(?:search|find) (?:on )?youtube for (.+)|search (?:for )?(.+) on youtube|youtube (?:par|pe|पर) (.+?) (?:search karo|search kar do|dhundo|lagao|chalao)"#, s)?.dropFirst().first(where: { !$0.isEmpty }) { return .site("youtube", "https://www.youtube.com/results?search_query=" + q(t)) }
        if let t = m(#"google (?:search )?(?:for )?(.+)|search google for (.+)|google (?:par|pe|पर) (.+?) (?:search karo|search kar do|dhundo)"#, s)?.dropFirst().first(where: { !$0.isEmpty }), t.count > 2 { return .site("google", "https://www.google.com/search?q=" + q(t)) }
        if let v = m(#"(?:set |turn )?(?:the )?volume (?:to |at |ko )?(\d{1,3})(?: ?%| percent)?(?: karo| kar do| par karo)?"#, s), let n = Double(v[1]), n <= 100 { return .mac("volume", n, "volume \(Int(n))") }
        if m(#"(?:turn |turn the )?volume up|louder|turn it up|(?:volume|awaaz|awaz|aawaz|आवाज़|आवाज) (?:badhao|badha do|tez karo|tez kar do|बढ़ाओ|बढ़ा दो)"#, s) != nil { return .mac("up", nil, "volume up") }
        if m(#"(?:turn |turn the )?volume down|quieter|turn it down|(?:volume|awaaz|awaz|aawaz|आवाज़|आवाज) (?:kam karo|kam kar do|ghatao|कम करो|कम कर दो)"#, s) != nil { return .mac("down", nil, "volume down") }
        if m(#"mute(?: karo| kar do| the sound| the mac)?"#, s) != nil { return .mac("mute", nil, "muted") }
        if m(#"unmute(?: karo| kar do)?"#, s) != nil { return .mac("unmute", nil, "unmuted") }
        if m(#"(?:play|pause|resume)(?: the)?(?: music| song| video)?|(?:music|gaana|gana|song|video) (?:roko|rok do|chalao|chala do|pause karo|play karo)"#, s) != nil { return .mac("playpause", nil, "play or pause") }
        if m(#"next(?: song| track)|skip(?: this)?(?: song| track)?|(?:agla|next) (?:gaana|gana|song)(?: chalao| lagao)?"#, s) != nil { return .mac("next", nil, "next track") }
        if m(#"previous(?: song| track)|(?:pichla|previous) (?:gaana|gana|song)(?: chalao| lagao)?"#, s) != nil { return .mac("previous", nil, "previous track") }
        if m(#"scroll down|(?:neeche|niche|नीचे) (?:scroll )?(?:karo|jao|करो|जाओ)|scroll (?:karo|neeche karo)"#, s) != nil { return .scroll(14) }
        if m(#"scroll up|(?:upar|ऊपर) (?:scroll )?(?:karo|jao|करो|जाओ)"#, s) != nil { return .scroll(-14) }
        if m(#"(?:open (?:a )?)?new tab(?: kholo)?|naya tab kholo"#, s) != nil { return .key("cmd+t", "new tab") }
        if m(#"go back|(?:peeche|piche|wapas) (?:jao|chalo)"#, s) != nil { return .key("cmd+[", "went back") }
        if m(#"(?:go )?full ?screen(?: karo)?"#, s) != nil { return .key("ctrl+cmd+f", "full screen") }
        return nil
    }
}
