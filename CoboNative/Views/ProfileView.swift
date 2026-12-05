import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var showLogin = false
    @State private var confirmLogout = false

    var body: some View {
        Group {
            if session.isLoggedIn {
                loggedIn
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 56))
                        .foregroundStyle(.secondary)
                    Text("尚未登录")
                        .font(.headline)
                    Button("去登录") { showLogin = true }
                        .buttonStyle(.borderedProminent)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("我")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLogin) { LoginView() }
        .task(id: session.isLoggedIn) {
            if session.isLoggedIn, session.currentUser == nil, let uid = session.uid {
                session.currentUser = try? await APIClient.shared.profile(uid: uid)
            }
        }
    }

    private var loggedIn: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    AsyncImage(url: session.currentUser?.avatarHDURL ?? session.currentUser?.avatarURL) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Color.gray.opacity(0.25)
                    }
                    .frame(width: 60, height: 60)
                    .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.currentUser?.screenName ?? "已登录")
                            .font(.system(size: 18, weight: .semibold))
                        if let uid = session.uid {
                            Text("UID \(uid)")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        if let desc = session.currentUser?.desc, !desc.isEmpty {
                            Text(desc)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            if let user = session.currentUser {
                Section {
                    HStack {
                        stat(value: user.statusesCount, label: "微博")
                        Divider()
                        stat(value: user.followCount, label: "关注")
                        Divider()
                        stat(value: user.followersCount, label: "粉丝")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
            }
            Section {
                Button(role: .destructive) {
                    confirmLogout = true
                } label: {
                    Text("退出登录")
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .confirmationDialog("确定退出登录？", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) {
                Task { await session.logout() }
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func stat(value: Int, label: String) -> some View {
        VStack(spacing: 2) {
            Text(formatCount(value))
                .font(.system(size: 16, weight: .semibold))
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
