import SwiftUI

@MainActor
final class FeedViewModel: ObservableObject {
    @Published var items: [WeiboStatus] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var errorText: String?
    private var sinceId: String?
    private var reachedEnd = false

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorText = nil
        do {
            let page = try await APIClient.shared.friendsTimeline(sinceId: nil)
            items = page.items
            sinceId = page.nextSinceId
            reachedEnd = page.nextSinceId == nil
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    func loadMore() async {
        guard !isLoading, !isLoadingMore, !reachedEnd, !items.isEmpty else { return }
        isLoadingMore = true
        do {
            let page = try await APIClient.shared.friendsTimeline(sinceId: sinceId)
            let known = Set(items.map(\.id))
            items.append(contentsOf: page.items.filter { !known.contains($0.id) })
            sinceId = page.nextSinceId
            reachedEnd = page.nextSinceId == nil
        } catch {
            // Silent on pagination errors; pull-to-refresh can recover.
        }
        isLoadingMore = false
    }
}

struct FeedView: View {
    @EnvironmentObject private var session: SessionStore
    @StateObject private var model = FeedViewModel()
    @State private var showLogin = false

    var body: some View {
        Group {
            if session.isLoggedIn {
                timeline
            } else {
                loggedOut
            }
        }
        .navigationTitle("信息流")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) {
            LoginView()
        }
        .task(id: session.isLoggedIn) {
            if session.isLoggedIn, model.items.isEmpty {
                await model.refresh()
            }
        }
    }

    private var loggedOut: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("登录后查看关注流")
                .font(.headline)
            Text("用你的微博账号登录，Cookie 只保存在本机钥匙串里。\n热搜页无需登录即可浏览。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("去登录") { showLogin = true }
                .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var timeline: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let error = model.errorText, model.items.isEmpty {
                    errorView(error)
                }
                ForEach(model.items) { status in
                    NavigationLink {
                        DetailView(statusID: status.id, preview: status)
                    } label: {
                        StatusCardView(status: status)
                            .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if status.id == model.items.last?.id {
                            Task { await model.loadMore() }
                        }
                    }
                    Divider()
                }
                if model.isLoadingMore {
                    ProgressView().padding()
                }
            }
        }
        .refreshable { await model.refresh() }
        .overlay {
            if model.isLoading && model.items.isEmpty {
                ProgressView("加载中…")
            }
        }
    }

    private func errorView(_ text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("重试") { Task { await model.refresh() } }
                .buttonStyle(.bordered)
        }
        .padding(32)
    }
}
