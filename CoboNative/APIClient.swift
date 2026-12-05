import Foundation

enum WeiboError: LocalizedError {
    case server(String)
    case needLogin
    case network(String)

    var errorDescription: String? {
        switch self {
        case .server(let m): return m
        case .needLogin: return "需要登录后才能查看"
        case .network(let m): return "网络请求失败：\(m)"
        }
    }
}

/// Client for the m.weibo.cn web API (cookie session).
///
/// The container API on api.weibo.cn additionally requires client-private
/// signatures (s / i / cum) produced by Weibo's native library, so — like the
/// reference client's web mode — everything here goes through m.weibo.cn,
/// which authenticates with the SUB/SUBP cookies alone.
final class APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let base = "https://m.weibo.cn"
    private let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieStorage = .shared
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        cfg.timeoutIntervalForRequest = 25
        session = URLSession(configuration: cfg)
    }

    // MARK: Low level

    private func get(_ urlString: String) async throws -> JSONDict {
        guard let url = URL(string: urlString) else { throw WeiboError.network("bad url") }
        var req = URLRequest(url: url)
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("https://m.weibo.cn/", forHTTPHeaderField: "Referer")
        req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        req.setValue("1", forHTTPHeaderField: "MWeibo-Pwa")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw WeiboError.network(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 432 { throw WeiboError.needLogin }
            if !(200...299).contains(http.statusCode) {
                throw WeiboError.network("HTTP \(http.statusCode)")
            }
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data),
              let dict = obj as? JSONDict else {
            throw WeiboError.network("响应不是 JSON")
        }
        if let ok = dict["ok"] as? NSNumber, ok.intValue != 1 {
            let msg = dict.str("msg") ?? "请求失败"
            if msg.contains("登录") { throw WeiboError.needLogin }
            throw WeiboError.server(msg)
        }
        return dict
    }

    private func query(_ items: [String: String]) -> String {
        // Strict RFC 3986 unreserved set: composite container ids contain their own
        // '=' and '&' and must reach the server as ONE percent-encoded value.
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return items.map { key, value in
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(key)=\(v)"
        }.joined(separator: "&")
    }

    // MARK: Config

    struct Config {
        let login: Bool
        let uid: String?
        let st: String?
    }

    func fetchConfig() async throws -> Config {
        let root = try await get("\(base)/api/config")
        let data = root.dict("data") ?? [:]
        return Config(
            login: data.bool("login"),
            uid: data.str("uid"),
            st: data.str("st")
        )
    }

    // MARK: Container feeds (timeline / search / hot / profile)

    struct FeedPage {
        let items: [WeiboStatus]
        let nextSinceId: String?
    }

    /// Parse mblog cards out of a container/getIndex response.
    private func parseCards(_ root: JSONDict) -> FeedPage {
        let data = root.dict("data") ?? [:]
        var items: [WeiboStatus] = []
        func walk(_ cards: [JSONDict]) {
            for card in cards {
                if (card.str("itemid") ?? "").contains("is_ad_pos") { continue }
                if let mblog = card.dict("mblog"), let s = WeiboStatus(mblog) {
                    items.append(s)
                }
                if let subs = card["sub_cards"] as? [JSONDict] {
                    for sub in subs {
                        if let mblog = sub.dict("mblog"), let s = WeiboStatus(mblog) {
                            items.append(s)
                        }
                    }
                }
                if let group = card["card_group"] as? [JSONDict] {
                    walk(group)
                }
            }
        }
        walk(data.arr("cards"))
        var next: String?
        if let info = data.dict("cardlistInfo") {
            next = info.str("since_id")
            if next == "0" { next = nil }
        }
        return FeedPage(items: items, nextSinceId: next)
    }

    private func containerFeed(containerid: String, sinceId: String?, extra: [String: String] = [:]) async throws -> FeedPage {
        var params: [String: String] = ["containerid": containerid]
        if let sinceId, !sinceId.isEmpty { params["since_id"] = sinceId }
        for (k, v) in extra { params[k] = v }
        let root = try await get("\(base)/api/container/getIndex?\(query(params))")
        return parseCards(root)
    }

    /// 关注流 (home timeline), container 102803.
    func friendsTimeline(sinceId: String?) async throws -> FeedPage {
        try await containerFeed(containerid: "102803", sinceId: sinceId, extra: ["page_type": "03"])
    }

    /// 综合搜索, container 100103type=1.
    func search(keyword: String, page: Int, sinceId: String?) async throws -> FeedPage {
        try await containerFeed(
            containerid: "100103type=1&q=\(keyword)",
            sinceId: sinceId,
            extra: ["page_type": "searchall", "page": "\(page)"]
        )
    }

    // MARK: Hot search band

    func hotSearch() async throws -> [HotItem] {
        let cid = "106003type=25&t=3&disable_hot=1&filter_type=realtimehot"
        let root = try await get("\(base)/api/container/getIndex?\(query(["containerid": cid]))")
        let data = root.dict("data") ?? [:]
        var items: [HotItem] = []
        for card in data.arr("cards") {
            if let group = card["card_group"] as? [JSONDict] {
                for entry in group {
                    if let item = HotItem(entry) { items.append(item) }
                }
            } else if let item = HotItem(card) {
                items.append(item)
            }
        }
        return items
    }

    // MARK: Status detail + long text

    func statusDetail(id: String) async throws -> WeiboStatus {
        let root = try await get("\(base)/statuses/show?\(query(["id": id]))")
        guard var status = WeiboStatus(root.dict("data")) else {
            throw WeiboError.server("微博不存在或已删除")
        }
        if status.isLongText, status.longTextHTML == nil {
            if let ext = try? await get("\(base)/statuses/extend?\(query(["id": id]))"),
               let content = ext.dict("data")?.str("longTextContent") {
                status.longTextHTML = content
            }
        }
        return status
    }

    // MARK: Comments (hot flow)

    struct CommentPage {
        let items: [WeiboComment]
        let nextMaxId: String?
        let total: Int
    }

    func hotComments(mid: String, maxId: String?) async throws -> CommentPage {
        var params: [String: String] = ["id": mid, "mid": mid, "max_id_type": "0"]
        if let maxId, !maxId.isEmpty { params["max_id"] = maxId }
        let root = try await get("\(base)/comments/hotflow?\(query(params))")
        let data = root.dict("data") ?? [:]
        let items = data.arr("data").compactMap(WeiboComment.init)
        var next = data.str("max_id")
        if next == "0" { next = nil }
        return CommentPage(items: items, nextMaxId: next, total: data.int("total_number"))
    }

    // MARK: Profile

    func profile(uid: String) async throws -> WeiboUser? {
        let root = try await get("\(base)/api/container/getIndex?\(query(["containerid": "100505\(uid)"]))")
        let data = root.dict("data") ?? [:]
        return WeiboUser(data.dict("userInfo"))
    }
}
