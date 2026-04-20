//
//  PhototaggerApp.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import FirebaseCore

@main
struct PhototaggerApp: App {
    @State private var appState: AppState?
    @State private var initializationError: Error?
    @State private var isInitializing = false

    init() {
        if DiagnosticsConfiguration.isCrashReportingEnabled {
            FirebaseApp.configure()
        }
        AnalyticsService.initialize()
    }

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
                            guard appState == nil,
                                  initializationError == nil,
                                  !isInitializing else { return }
                            isInitializing = true
                            defer { isInitializing = false }
                            do {
                                let state = try AppState()
                                appState = state
                                AnalyticsService.trackAppLaunched()
                                CrashlyticsService.logState("app_initialized")
                                CrashlyticsService.setUserId(
                                    UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
                                )
                            } catch {
                                CrashlyticsService.recordError(error, context: "app_initialization")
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
