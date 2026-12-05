import SwiftUI
import WebKit

@main
struct CoboNativeApp: App {
    @StateObject private var session = SessionStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(session)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var bootstrapped = false

    var body: some View {
        ZStack {
            TabView {
                NavigationStack { FeedView() }
                    .tabItem { Label("信息流", systemImage: "house") }
                NavigationStack { HotView() }
                    .tabItem { Label("热搜", systemImage: "flame") }
                NavigationStack { ProfileView() }
                    .tabItem { Label("我", systemImage: "person") }
            }
            // One-time hidden web view: lets m.weibo.cn's visitor system hand us a
            // guest SUB cookie so public endpoints (hot band / search) work pre-login.
            if !bootstrapped && !session.hasAnySession {
                GuestBootstrapView {
                    bootstrapped = true
                    Task {
                        await session.harvestFromWebKit()
                        await session.refreshLoginState()
                    }
                }
                .frame(width: 1, height: 1)
                .opacity(0.01)
            }
        }
        .task {
            if session.hasAnySession {
                bootstrapped = true
                await session.refreshLoginState()
            }
        }
    }
}

/// Loads m.weibo.cn once in a real WebKit view so the visitor JS can set cookies.
struct GuestBootstrapView: UIViewRepresentable {
    let onDone: () -> Void

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        if let url = URL(string: "https://m.weibo.cn/") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onDone: () -> Void
        private var fired = false
        init(onDone: @escaping () -> Void) { self.onDone = onDone }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !fired else { return }
            fired = true
            // Give the visitor flow a beat to finish setting cookies.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [onDone] in onDone() }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            guard !fired else { return }
            fired = true
            onDone()
        }
    }
}
