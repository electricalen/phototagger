//
//  PhototaggerApp.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

@main
struct PhototaggerApp: App {
    @State private var appState: AppState?
    @State private var initializationError: Error?
    
    var body: some Scene {
        WindowGroup {
            Group {
                if let appState {
                    RootView(appState: appState)
                } else if let error = initializationError {
                    ErrorView(error: error)
                } else {
                    ProgressView("Loading...")
                        .task {
                            do {
                                appState = try AppState()
                            } catch {
                                initializationError = error
                            }
                        }
                }
            }
        }
    }
}

// MARK: - Root View

struct RootView: View {
    @Bindable var appState: AppState
    
    var body: some View {
        Group {
            if appState.hasCompletedOnboarding {
                MainTabView(appState: appState)
            } else {
                OnboardingView(appState: appState)
            }
        }
        .environment(\.appState, appState)
    }
}

// MARK: - Error View

struct ErrorView: View {
    let error: Error
    
    var body: some View {
        ContentUnavailableView {
            Label("Unable to Start", systemImage: "exclamationmark.triangle")
        } description: {
            Text(error.localizedDescription)
        } actions: {
            Button("Quit") {
                exit(1)
            }
            .buttonStyle(.bordered)
        }
    }
}
