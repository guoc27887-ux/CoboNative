import SwiftUI

struct SearchResultsView: View {
    let keyword: String

    @State private var items: [WeiboStatus] = []
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorText: String?
    @State private var page = 1
    @State private var sinceId: String?
    @State private var reachedEnd = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let errorText, items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.largeTitle).foregroundStyle(.secondary)
                        Text(errorText)
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("重试") { Task { await refresh() } }
                            .buttonStyle(.bordered)
                    }
                    .padding(32)
                }
                ForEach(items) { status in
                    NavigationLink {
                        DetailView(statusID: status.id, preview: status)
                    } label: {
                        StatusCardView(status: status)
                            .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if status.id == items.last?.id {
                            Task { await loadMore() }
                        }
                    }
                    Divider()
                }
                if isLoadingMore {
                    ProgressView().padding()
                } else if reachedEnd && !items.isEmpty {
                    Text("没有更多了")
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding()
                }
            }
        }
        .navigationTitle(keyword)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await refresh() }
        .overlay {
            if isLoading && items.isEmpty { ProgressView("搜索中…") }
        }
        .task {
            if items.isEmpty { await refresh() }
        }
    }

    private func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorText = nil
        page = 1
        sinceId = nil
        reachedEnd = false
        do {
            let result = try await APIClient.shared.search(keyword: keyword, page: 1, sinceId: nil)
            items = result.items
            sinceId = result.nextSinceId
            if result.items.isEmpty { errorText = "没有搜到相关微博" }
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    private func loadMore() async {
        guard !isLoading, !isLoadingMore, !reachedEnd, !items.isEmpty else { return }
        isLoadingMore = true
        page += 1
        do {
            let result = try await APIClient.shared.search(keyword: keyword, page: page, sinceId: sinceId)
            let known = Set(items.map(\.id))
            let fresh = result.items.filter { !known.contains($0.id) }
            items.append(contentsOf: fresh)
            sinceId = result.nextSinceId
            if fresh.isEmpty { reachedEnd = true }
        } catch {
            reachedEnd = true
        }
        isLoadingMore = false
    }
}
