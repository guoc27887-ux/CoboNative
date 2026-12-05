import SwiftUI

struct DetailView: View {
    let statusID: String
    let preview: WeiboStatus?

    @State private var status: WeiboStatus?
    @State private var comments: [WeiboComment] = []
    @State private var totalComments = 0
    @State private var nextMaxId: String?
    @State private var isLoadingStatus = false
    @State private var isLoadingComments = false
    @State private var isLoadingMore = false
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let status {
                    StatusCardView(status: status)
                        .padding(.horizontal, 16)
                    Divider()
                    Text("评论 \(totalComments > 0 ? formatCount(totalComments) : "")")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    Divider()
                    ForEach(comments) { comment in
                        CommentRowView(comment: comment)
                            .padding(.horizontal, 16)
                            .onAppear {
                                if comment.id == comments.last?.id {
                                    Task { await loadMoreComments() }
                                }
                            }
                        Divider()
                    }
                    if isLoadingComments {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    } else if comments.isEmpty && errorText == nil {
                        Text("暂无评论")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .padding(16)
                    }
                    if isLoadingMore {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    }
                } else if let errorText {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle).foregroundStyle(.orange)
                        Text(errorText)
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("重试") { Task { await loadAll() } }
                            .buttonStyle(.bordered)
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity)
                } else {
                    ProgressView("加载中…")
                        .frame(maxWidth: .infinity)
                        .padding(40)
                }
            }
        }
        .navigationTitle("微博详情")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if status == nil { await loadAll() }
        }
    }

    private func loadAll() async {
        isLoadingStatus = true
        errorText = nil
        do {
            status = try await APIClient.shared.statusDetail(id: statusID)
        } catch {
            if let preview {
                status = preview
            } else {
                errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
        isLoadingStatus = false
        await loadComments()
    }

    private func loadComments() async {
        isLoadingComments = true
        do {
            let page = try await APIClient.shared.hotComments(mid: statusID, maxId: nil)
            comments = page.items
            totalComments = page.total
            nextMaxId = page.nextMaxId
        } catch {
            // Comments failing shouldn't hide the status itself.
        }
        isLoadingComments = false
    }

    private func loadMoreComments() async {
        guard !isLoadingComments, !isLoadingMore, let maxId = nextMaxId else { return }
        isLoadingMore = true
        do {
            let page = try await APIClient.shared.hotComments(mid: statusID, maxId: maxId)
            let known = Set(comments.map(\.id))
            comments.append(contentsOf: page.items.filter { !known.contains($0.id) })
            nextMaxId = page.nextMaxId
            if page.total > 0 { totalComments = page.total }
        } catch {
            nextMaxId = nil
        }
        isLoadingMore = false
    }
}

struct CommentRowView: View {
    let comment: WeiboComment

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: comment.user?.avatarURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.25)
            }
            .frame(width: 34, height: 34)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(comment.user?.screenName ?? "")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Spacer()
                    if comment.likeCount > 0 {
                        Label(formatCount(comment.likeCount), systemImage: "hand.thumbsup")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(RichText.attributed(comment.textHTML, baseSize: 15))
                    .font(.system(size: 15))
                    .lineSpacing(2)
                HStack(spacing: 10) {
                    Text(comment.displayTime)
                    if comment.replyCount > 0 {
                        Text("\(comment.replyCount) 条回复")
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
