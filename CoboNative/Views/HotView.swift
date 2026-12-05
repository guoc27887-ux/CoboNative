import SwiftUI

struct HotView: View {
    @State private var items: [HotItem] = []
    @State private var isLoading = false
    @State private var errorText: String?

    var body: some View {
        Group {
            if let errorText, items.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.largeTitle).foregroundStyle(.secondary)
                    Text(errorText)
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("重试") { Task { await load() } }
                        .buttonStyle(.bordered)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(Array(items.enumerated()), id: \.element.id) { index, item in
                    NavigationLink {
                        SearchResultsView(keyword: item.word)
                    } label: {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(index < 3 ? .red : .secondary)
                                .frame(width: 28)
                            Text(item.word)
                                .font(.system(size: 16))
                                .lineLimit(1)
                            Spacer()
                            Text(item.heatText)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.plain)
                .refreshable { await load() }
            }
        }
        .navigationTitle("热搜")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isLoading && items.isEmpty { ProgressView("加载中…") }
        }
        .task {
            if items.isEmpty { await load() }
        }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorText = nil
        do {
            items = try await APIClient.shared.hotSearch()
            if items.isEmpty { errorText = "热搜榜暂时为空，稍后再试" }
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        isLoading = false
    }
}
