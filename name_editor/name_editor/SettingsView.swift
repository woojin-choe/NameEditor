import SwiftUI
import AuthenticationServices

struct SettingsView: View {
    @Environment(AuthManager.self) private var authManager
    @EnvironmentObject var store: CategoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var showResetConfirm = false

    private var userName: String? {
        if case .signedIn(_, let name) = authManager.authState { return name }
        return nil
    }

    private var isSignedIn: Bool {
        if case .signedIn = authManager.authState { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            List {
                Section("계정") {
                    HStack(spacing: 14) {
                        Circle()
                            .fill(NametagPalette.accentSoft)
                            .frame(width: 44, height: 44)
                            .overlay(
                                Text((userName?.prefix(1)).map(String.init) ?? "N")
                                    .font(.system(size: 17, weight: .bold, design: .rounded))
                                    .foregroundStyle(NametagPalette.accentDeep)
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(userName ?? "로컬 사용 중")
                                .font(.system(size: 15.5, weight: .semibold))
                                .foregroundStyle(NametagPalette.inkPrimary)
                            Text(isSignedIn ? "Apple로 로그인됨" : "로그인 없이 기기 저장")
                                .font(.caption)
                                .foregroundStyle(NametagPalette.inkMuted)
                        }
                    }
                    .padding(.vertical, 4)

                    if !isSignedIn {
                        SignInWithAppleButton(.signIn) { request in
                            request.requestedScopes = [.fullName, .email]
                        } onCompletion: { result in
                            authManager.handleSignIn(result: result)
                        }
                        .signInWithAppleButtonStyle(.black)
                        .frame(height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    } else {
                        Button("로그아웃") {
                            authManager.signOut()
                        }
                        .foregroundStyle(NametagPalette.inkSecondary)
                    }
                }
                .listRowBackground(NametagPalette.surface)

                Section("앱 정보") {
                    HStack {
                        Text("버전")
                            .foregroundStyle(NametagPalette.inkPrimary)
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                            .foregroundStyle(NametagPalette.inkMuted)
                            .monospacedDigit()
                    }
                }
                .listRowBackground(NametagPalette.surface)

                Section {
                    Button(isSignedIn ? "계정 및 데이터 초기화" : "모든 데이터 초기화") {
                        showResetConfirm = true
                    }
                    .foregroundStyle(NametagPalette.rose)
                }
                .listRowBackground(NametagPalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(NametagPalette.canvas.ignoresSafeArea())
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                        .foregroundStyle(NametagPalette.inkPrimary)
                }
            }
            .alert("데이터를 초기화할까요?", isPresented: $showResetConfirm) {
                Button("초기화", role: .destructive) {
                    authManager.deleteAccount(clearing: store)
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("저장된 카테고리와 최근 변환 기록이 초기 상태로 되돌아갑니다.")
            }
        }
    }
}

#Preview {
    SettingsView()
        .environment(AuthManager())
        .environmentObject(CategoryStore())
}
