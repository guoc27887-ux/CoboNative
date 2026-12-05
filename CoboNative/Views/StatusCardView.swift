import SwiftUI

/// One微博 card: header, rich text, picture grid, retweet block, counts footer.
struct StatusCardView: View {
    let status: WeiboStatus
    @State private var viewerIndex: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Text(RichText.attributed(status.longTextHTML ?? status.textHTML))
                .font(.system(size: 16))
                .lineSpacing(3)
            if !status.pics.isEmpty {
                picGrid(status.pics) { viewerIndex = $0 }
            }
            if let rt = status.retweeted {
                retweetBlock(rt)
            }
            footer
        }
        .padding(.vertical, 10)
        .fullScreenCover(item: viewerBinding) { box in
            ImageViewerView(urls: status.pics.compactMap { $0.largeURL ?? $0.thumbURL }, startIndex: box.value)
        }
    }

    private var viewerBinding: Binding<IntBox?> {
        Binding(
            get: { viewerIndex.map(IntBox.init) },
            set: { viewerIndex = $0?.value }
        )
    }

    private var header: some View {
        HStack(spacing: 10) {
            AsyncImage(url: status.user?.avatarURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.25)
            }
            .frame(width: 42, height: 42)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(status.user?.screenName ?? "")
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    if status.user?.verified == true {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.orange)
                    }
                }
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var subtitle: String {
        let time = status.displayTime
        return status.source.isEmpty ? time : "\(time) 来自 \(status.source)"
    }

    private func picGrid(_ pics: [WeiboPic], onTap: @escaping (Int) -> Void) -> some View {
        Group {
            if pics.count == 1, let pic = pics.first {
                Button { onTap(0) } label: {
                    AsyncImage(url: pic.largeURL ?? pic.thumbURL) { img in
                        img.resizable().scaledToFit()
                    } placeholder: {
                        Rectangle().fill(Color.gray.opacity(0.15)).frame(height: 180)
                    }
                    .frame(maxHeight: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            } else {
                let cols = pics.count == 2 || pics.count == 4 ? 2 : 3
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: cols), spacing: 4) {
                    ForEach(Array(pics.enumerated()), id: \.element.id) { index, pic in
                        Button { onTap(index) } label: {
                            AsyncImage(url: pic.thumbURL) { img in
                                img.resizable().scaledToFill()
                            } placeholder: {
                                Color.gray.opacity(0.15)
                            }
                            .aspectRatio(1, contentMode: .fill)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func retweetBlock(_ rt: WeiboStatus) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(RichText.attributed(retweetText(rt)))
                .font(.system(size: 15))
                .lineSpacing(3)
            if !rt.pics.isEmpty {
                picGrid(rt.pics) { _ in }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func retweetText(_ rt: WeiboStatus) -> String {
        let name = rt.user?.screenName ?? ""
        let prefix = name.isEmpty ? "" : "@\(name):"
        return prefix + (rt.longTextHTML ?? rt.textHTML)
    }

    private var footer: some View {
        HStack {
            Label(formatCount(status.repostsCount), systemImage: "arrow.2.squarepath")
            Spacer()
            Label(formatCount(status.commentsCount), systemImage: "bubble.left")
            Spacer()
            Label(formatCount(status.attitudesCount), systemImage: "hand.thumbsup")
        }
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .padding(.top, 2)
    }
}

struct IntBox: Identifiable {
    let value: Int
    var id: Int { value }
}
