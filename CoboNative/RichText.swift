import Foundation

/// Converts Weibo's HTML-flavoured status text into displayable content.
///
/// Weibo text contains <a> links (mentions / topics / URLs), <span class="url-icon">
/// wrappers around emoji <img alt="[xx]">, and HTML entities. We flatten it to plain
/// text (keeping emoji alt text) and then highlight @mentions, #topics# and URLs.
enum RichText {
    static func plain(_ html: String) -> String {
        var s = html
        // Emoji images -> their alt text, e.g. [微笑]
        s = replace(s, pattern: #"<img[^>]*alt="([^"]*)"[^>]*>"#, with: "$1")
        s = replace(s, pattern: #"<img[^>]*>"#, with: "")
        // Line breaks
        s = s.replacingOccurrences(of: "<br />", with: "\n")
            .replacingOccurrences(of: "<br/>", with: "\n")
            .replacingOccurrences(of: "<br>", with: "\n")
        // Strip every remaining tag, keeping inner text
        s = replace(s, pattern: #"<[^>]+>"#, with: "")
        return decodeEntities(s)
    }

    static func stripTags(_ html: String) -> String {
        replace(html, pattern: #"<[^>]+>"#, with: "")
    }

    static func attributed(_ html: String, baseSize: CGFloat = 16) -> AttributedString {
        let text = plain(html)
        var result = AttributedString(text)
        let ns = text as NSString

        func highlight(_ pattern: String) {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                guard let range = Range(match.range, in: result) else { continue }
                result[range].foregroundColor = .accentColor
            }
        }
        highlight(#"@[^\s@/:：，。！？!?,;；\[\]]+"#)          // @mention
        highlight(#"#[^#\s]+#"#)                             // #topic#
        highlight(#"https?://[^\s]+"#)                       // bare URLs
        return result
    }

    private static func replace(_ s: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return s }
        return regex.stringByReplacingMatches(
            in: s,
            range: NSRange(location: 0, length: (s as NSString).length),
            withTemplate: template
        )
    }

    private static func decodeEntities(_ s: String) -> String {
        var out = s
        let map: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
        ]
        for (from, to) in map { out = out.replacingOccurrences(of: from, with: to) }
        // Numeric entities &#123; / &#x1F600;
        if let regex = try? NSRegularExpression(pattern: #"&#(x?[0-9a-fA-F]+);"#) {
            let ns = out as NSString
            var result = ""
            var last = 0
            for m in regex.matches(in: out, range: NSRange(location: 0, length: ns.length)) {
                result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let code = ns.substring(with: m.range(at: 1))
                let value: UInt32?
                if code.hasPrefix("x") || code.hasPrefix("X") {
                    value = UInt32(code.dropFirst(), radix: 16)
                } else {
                    value = UInt32(code, radix: 10)
                }
                if let v = value, let scalar = Unicode.Scalar(v) {
                    result.append(Character(scalar))
                }
                last = m.range.location + m.range.length
            }
            result += ns.substring(from: last)
            out = result
        }
        return out
    }
}
