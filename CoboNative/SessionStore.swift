import Foundation
import Security
import WebKit

// MARK: - Tiny Keychain wrapper (generic password)

enum Keychain {
    private static let service = "com.cobo.native"

    static func save(_ data: Data, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var attrs = query
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attrs as CFDictionary, nil)
    }

    static func load(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Session

/// Owns the Weibo web-session cookies.
///
/// Login happens in a WKWebView (passport.weibo.cn). Afterwards the cookies are
/// harvested from WKWebsiteDataStore, persisted to the Keychain, and mirrored into
/// HTTPCookieStorage.shared so plain URLSession requests carry the session.
/// A guest session (visitor SUB cookie) is harvested the same way from a hidden
/// web view that loads m.weibo.cn once.
@MainActor
final class SessionStore: ObservableObject {
    static let shared = SessionStore()

    @Published private(set) var isLoggedIn = false
    @Published private(set) var hasAnySession = false
    @Published var currentUser: WeiboUser?

    private let cookieAccount = "weibo-cookies-v1"
    private let defaults = UserDefaults.standard

    var uid: String? {
        get { defaults.string(forKey: "weibo_uid") }
        set { defaults.set(newValue, forKey: "weibo_uid") }
    }

    private init() {
        restoreCookies()
    }

    // MARK: Cookie persistence

    private struct StoredCookie: Codable {
        let name: String
        let value: String
        let domain: String
        let path: String
        let expires: TimeInterval?
        let secure: Bool
    }

    private func restoreCookies() {
        guard let data = Keychain.load(account: cookieAccount),
              let stored = try? JSONDecoder().decode([StoredCookie].self, from: data) else { return }
        let cookies = stored.compactMap { sc -> HTTPCookie? in
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: sc.name, .value: sc.value, .domain: sc.domain, .path: sc.path,
            ]
            if let e = sc.expires { props[.expires] = Date(timeIntervalSince1970: e) }
            if sc.secure { props[.secure] = "TRUE" }
            return HTTPCookie(properties: props)
        }
        for c in cookies { HTTPCookieStorage.shared.setCookie(c) }
        hasAnySession = cookies.contains { $0.name == "SUB" }
    }

    private func persistCookies(_ cookies: [HTTPCookie]) {
        let stored = cookies.map {
            StoredCookie(
                name: $0.name, value: $0.value, domain: $0.domain, path: $0.path,
                expires: $0.expiresDate?.timeIntervalSince1970, secure: $0.isSecure
            )
        }
        if let data = try? JSONEncoder().encode(stored) {
            Keychain.save(data, account: cookieAccount)
        }
        for c in cookies { HTTPCookieStorage.shared.setCookie(c) }
        hasAnySession = cookies.contains { $0.name == "SUB" }
    }

    /// All cookies currently held for weibo domains (from the shared storage).
    func allWeiboCookies() -> [HTTPCookie] {
        (HTTPCookieStorage.shared.cookies ?? []).filter {
            $0.domain.contains("weibo")
        }
    }

    func cookieHeader() -> String {
        allWeiboCookies().map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    // MARK: Harvesting from WebKit

    /// Pull every cookie out of the default WKWebsiteDataStore into our store.
    func harvestFromWebKit() async {
        let store = WKWebsiteDataStore.default().httpCookieStore
        let cookies = await store.allCookies()
        let weiboCookies = cookies.filter { $0.domain.contains("weibo") }
        if !weiboCookies.isEmpty {
            persistCookies(weiboCookies)
        }
    }

    // MARK: Login state

    /// Ask m.weibo.cn/api/config who we are; updates isLoggedIn / uid.
    func refreshLoginState() async {
        if let cfg = try? await APIClient.shared.fetchConfig() {
            isLoggedIn = cfg.login
            if cfg.login, let u = cfg.uid { uid = u }
            if !cfg.login { /* keep cookies; config can flap for guests */ }
        }
    }

    func markLoggedIn(uid newUID: String?) {
        isLoggedIn = true
        if let newUID { uid = newUID }
    }

    // MARK: Logout

    func logout() async {
        isLoggedIn = false
        currentUser = nil
        uid = nil
        Keychain.delete(account: cookieAccount)
        if let cookies = HTTPCookieStorage.shared.cookies {
            for c in cookies where c.domain.contains("weibo") {
                HTTPCookieStorage.shared.deleteCookie(c)
            }
        }
        hasAnySession = false
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        let weiboRecords = records.filter { $0.displayName.contains("weibo") }
        await store.removeData(ofTypes: types, for: weiboRecords)
    }
}
