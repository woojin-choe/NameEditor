import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: CategoryStore
    @Environment(AuthManager.self) private var authManager
    @StateObject private var contactsManager = ContactsManager()

    @State private var showHistorySheet = false
    @State private var showCategoriesSheet = false
    @State private var showSettingsSheet = false
    @State private var showQuickAddCategory = false
    @State private var showContactsSheet = false

    @State private var toastText: String?
    @State private var canUndoContacts = false

    private var activeTint: Color {
        store.selectedCategory?.color ?? NametagPalette.accent
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            NametagPalette.canvas
                .ignoresSafeArea()

            Circle()
                .fill(activeTint.opacity(0.22))
                .frame(width: 360, height: 360)
                .blur(radius: 90)
                .offset(y: -20)
                .animation(.easeInOut(duration: 0.45), value: store.selectedCategoryID)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar

                Spacer(minLength: 16)

                ConvertView(
                    onQuickAddCategory: {
                        showQuickAddCategory = true
                    },
                    onOpenContacts: {
                        showContactsSheet = true
                    }
                )
                .frame(maxWidth: 480)
                .padding(.horizontal, 20)

                Spacer(minLength: 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let toastText {
                HStack(spacing: 12) {
                    Text(toastText)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(NametagPalette.inkPrimary)

                    if canUndoContacts && !contactsManager.lastUndoRecords.isEmpty {
                        Button("되돌리기") {
                            undoContactsRename()
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(NametagPalette.accentDeep)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(NametagPalette.surface)
                        .overlay(Capsule().stroke(NametagPalette.border, lineWidth: 1))
                        .shadow(color: Color(hex: "7C6B4B").opacity(0.14), radius: 16, y: 6)
                )
                .padding(.bottom, 26)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: toastText)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showContactsSheet) {
            ContactBatchRenameSheet(
                contactsManager: contactsManager,
                category: store.selectedCategory
            ) { updatedCount in
                showToast("\(updatedCount)명 연락처를 한 번에 통일했어요", undoable: true)
            }
            .environmentObject(store)
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showHistorySheet) {
            HistorySheetView()
                .environmentObject(store)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showCategoriesSheet) {
            CategoryManagementView()
                .environmentObject(store)
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsView()
                .environmentObject(store)
                .environment(authManager)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showQuickAddCategory) {
            AddEditCategoryView(mode: .add)
                .environmentObject(store)
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Top Bar (Left: Identity / Right: All Secondary Actions)

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 9) {
                LogoView(size: 32)
                Text("Nametag")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(NametagPalette.inkPrimary)
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                topIconButton(
                    systemImage: "clock.arrow.circlepath",
                    badgeCount: store.history.count,
                    label: "최근 기록"
                ) {
                    showHistorySheet = true
                }

                topIconButton(
                    systemImage: "folder",
                    badgeCount: 0,
                    label: "카테고리 관리"
                ) {
                    showCategoriesSheet = true
                }

                topIconButton(
                    systemImage: "gearshape",
                    badgeCount: 0,
                    label: "설정"
                ) {
                    showSettingsSheet = true
                }
            }
        }
        .frame(maxWidth: 680)
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private func topIconButton(
        systemImage: String,
        badgeCount: Int,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemImage)
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundStyle(NametagPalette.inkPrimary.opacity(0.85))
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(NametagPalette.surface)
                            .overlay(Circle().stroke(NametagPalette.border, lineWidth: 1))
                            .shadow(color: Color(hex: "7C6B4B").opacity(0.06), radius: 8, y: 3)
                    )

                if badgeCount > 0 {
                    Circle()
                        .fill(NametagPalette.accent)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(NametagPalette.surface, lineWidth: 1.5))
                        .offset(x: -5, y: 5)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func showToast(_ message: String, undoable: Bool = false) {
        canUndoContacts = undoable
        toastText = message
        let delay: TimeInterval = undoable ? 6.0 : 3.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if toastText == message {
                toastText = nil
                canUndoContacts = false
            }
        }
    }

    private func undoContactsRename() {
        Task {
            if let restored = try? await contactsManager.undoLastBatch(), restored > 0 {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showToast("\(restored)명 연락처를 원래대로 되돌렸어요", undoable: false)
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(CategoryStore())
        .environment(AuthManager())
}
