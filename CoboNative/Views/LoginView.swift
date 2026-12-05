import SwiftUI
import WebKit

/// Web login: passport.weibo.cn inside a WKWebView. When navigation lands back on
/// m.weibo.cn we harvest the cookies and confirm via /api/config that the session
/// is a real login (a guest SUB cookie alone doesn't count).
struct LoginView: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var checking = false

    private let loginURL = URL(string: "https://passport.weibo.cn/signin/login?entry=mweibo&res=wel&wm=3349&r=https%3A%2F%2Fm.weibo.cn%2F")!

    var body: some View {
        NavigationStack {
            ZStack {
                LoginWebView(url: loginURL) {
                    Task { await verify() }
                }
                if checking {
                    ProgressView("确认登录状态…")
                        .padding(16)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .navigationTitle("微博登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func verify() async {
        guard !checking else { return }
        checking = true
        await session.harvestFromWebKit()
        await session.refreshLoginState()
        checking = false
        if session.isLoggedIn {
            if let uid = session.uid {
                session.currentUser = try? await APIClient.shared.profile(uid: uid)
            }
            dismiss()
        }
    }
}

private struct LoginWebView: UIViewRepresentable {
    let url: URL
    let onPageFinished: () -> Void

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPageFinished: onPageFinished) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onPageFinished: () -> Void
        init(onPageFinished: @escaping () -> Void) { self.onPageFinished = onPageFinished }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Login success bounces back to m.weibo.cn — that's our cue to verify.
            if let host = webView.url?.host, host == "m.weibo.cn" {
                onPageFinished()
            }
        }
    }
}
