//
//  name_editorApp.swift
//  name_editor
//

import SwiftUI

@main
struct name_editorApp: App {
    @StateObject private var store = CategoryStore()
    @State private var authManager = AuthManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environment(authManager)
        }
    }
}
