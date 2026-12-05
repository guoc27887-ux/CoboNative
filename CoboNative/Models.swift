import Foundation

// MARK: - Small helpers for Weibo's loosely-typed JSON

extension Dictionary where Key == String, Value == Any {
    func str(_ key: String) -> String? {
        if let s = self[key] as? String { return s }
        if let n = self[key] as? NSNumber { return n.stringValue }
        return nil
    }
    func int(_ key: String) -> Int {
        if let n = self[key] as? NSNumber { return n.intValue }
        if let s = self[key] as? String { return Int(s) ?? 0 }
        return 0
    }
    func bool(_ key: String) -> Bool {
        if let b = self[key] as? Bool { return b }
        if let n = self[key] as? NSNumber { return n.boolValue }
        return false
    }
    func dict(_ key: String) -> [String: Any]? {
        self[key] as? [String: Any]
    }
    func arr(_ key: String) -> [[String: Any]] {
        (self[key] as? [[String: Any]]) ?? []
    }
}

typealias JSONDict = [String: Any]

// MARK: - User

struct WeiboUser: Identifiable {
    let id: String
    let screenName: String
    let avatarURL: URL?
    let avatarHDURL: URL?
    let verified: Bool
    let followersCount: Int
    let followCount: Int
    let statusesCount: Int
    let desc: String

    init?(_ d: JSONDict?) {
        guard let d else { return nil }
        let uid = d.str("idstr") ?? d.str("id") ?? ""
        guard !uid.isEmpty else { return nil }
        id = uid
        screenName = d.str("screen_name") ?? "微博用户"
        avatarURL = (d.str("profile_image_url")).flatMap(URL.init(string:))
        avatarHDURL = (d.str("avatar_hd") ?? d.str("avatar_large")).flatMap(URL.init(string:))
        verified = d.bool("verified")
        followersCount = d.int("followers_count")
        followCount = d.int("follow_count")
        statusesCount = d.int("statuses_count")
        desc = d.str("description") ?? ""
    }
}

// MARK: - Picture

struct WeiboPic: Identifiable {
    let pid: String
    let thumbURL: URL?
    let largeURL: URL?
    var id: String { pid }

    init?(_ d: JSONDict) {
        pid = d.str("pid") ?? UUID().uuidString
        thumbURL = d.str("url").flatMap(URL.init(string:))
        if let large = d.dict("large") {
            largeURL = large.str("url").flatMap(URL.init(string:))
        } else if let bmiddle = d.str("bmiddle") {
            largeURL = URL(string: bmiddle)
        } else {
            largeURL = thumbURL
        }
    }
}

// MARK: - Status (mblog)

// Reference type: a status recursively embeds its retweeted status.
final class WeiboStatus: Identifiable {
    let id: String
    let createdAtRaw: String
    let textHTML: String
    let source: String
    let user: WeiboUser?
    let pics: [WeiboPic]
    let retweeted: WeiboStatus?
    let repostsCount: Int
    let commentsCount: Int
    let attitudesCount: Int
    let isLongText: Bool
    var longTextHTML: String?

    var createdDate: Date? { WeiboDate.parse(createdAtRaw) }
    var displayTime: String { WeiboDate.display(createdAtRaw) }
    var plainText: String { RichText.plain(textHTML) }

    init?(_ d: JSONDict?) {
        guard let d else { return nil }
        let sid = d.str("idstr") ?? d.str("id") ?? d.str("mid") ?? ""
        guard !sid.isEmpty else { return nil }
        id = sid
        createdAtRaw = d.str("created_at") ?? ""
        textHTML = d.str("text") ?? ""
        source = RichText.stripTags(d.str("source") ?? "")
        user = WeiboUser(d.dict("user"))
        pics = d.arr("pics").compactMap(WeiboPic.init)
        if let rt = d.dict("retweeted_status") {
            retweeted = WeiboStatus(rt)
        } else {
            retweeted = nil
        }
        repostsCount = d.int("reposts_count")
        commentsCount = d.int("comments_count")
        attitudesCount = d.int("attitudes_count")
        isLongText = d.bool("isLongText") || (d.dict("longText") != nil)
        if let lt = d.dict("longText") {
            longTextHTML = lt.str("longTextContent")
        }
    }
}

// MARK: - Comment

struct WeiboComment: Identifiable {
    let id: String
    let createdAtRaw: String
    let textHTML: String
    let user: WeiboUser?
    let likeCount: Int
    let replyCount: Int
    let pic: WeiboPic?

    var displayTime: String { WeiboDate.display(createdAtRaw) }

    init?(_ d: JSONDict?) {
        guard let d else { return nil }
        let cid = d.str("idstr") ?? d.str("id") ?? ""
        guard !cid.isEmpty else { return nil }
        id = cid
        createdAtRaw = d.str("created_at") ?? ""
        textHTML = d.str("text") ?? ""
        user = WeiboUser(d.dict("user"))
        likeCount = d.int("like_count")
        replyCount = d.int("total_number")
        if let p = d.dict("pic") {
            pic = WeiboPic(p)
        } else {
            pic = nil
        }
    }
}

// MARK: - Hot search item

struct HotItem: Identifiable {
    let word: String
    let heatText: String
    let note: String
    var id: String { word }

    init?(_ d: JSONDict) {
        // card_group entries of the realtime hot band container (field usage
        // cross-checked against the reference client's parser):
        // desc = the hot word, title_sub = heat text, itemid marks ad slots.
        if (d.str("itemid") ?? "").contains("is_ad_pos") { return nil }
        let descWord = d.str("desc") ?? ""
        let sub = d.str("title_sub") ?? ""
        let w = !descWord.isEmpty ? descWord : sub
        guard !w.isEmpty else { return nil }
        word = w
        heatText = !descWord.isEmpty ? sub : (d.str("desc_extr") ?? "")
        note = d.str("card_type_name") ?? ""
    }
}

// MARK: - Dates

enum WeiboDate {
    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE MMM dd HH:mm:ss Z yyyy"
        return f
    }()

    static func parse(_ raw: String) -> Date? {
        parser.date(from: raw)
    }

    static func display(_ raw: String) -> String {
        guard let date = parse(raw) else { return raw }
        let now = Date()
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60))分钟前" }
        if seconds < 86400 { return "\(Int(seconds / 3600))小时前" }
        let sameYear = Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: now)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = sameYear ? "M月d日 HH:mm" : "yyyy年M月d日"
        return f.string(from: date)
    }
}

// MARK: - Count formatting

func formatCount(_ n: Int) -> String {
    if n <= 0 { return "0" }
    if n < 10_000 { return "\(n)" }
    let v = Double(n) / 10_000.0
    return v >= 100 ? String(format: "%.0f万", v) : String(format: "%.1f万", v)
}
