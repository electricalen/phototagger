//
//  CleanupView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

/// The cleanup view for finding duplicates, screenshots, and large files
struct CleanupView: View {
    @Bindable var appState: AppState
    let onOpenSettings: () -> Void
    @State private var selectedModule: CleanupModule = .duplicates
    @State private var permissionIssue: PhotoPermissionIssue?
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Storage stats header
                    StorageStatsCard(appState: appState)
                    
                    // Cleanup modules
                    VStack(spacing: 16) {
                        ForEach(CleanupModule.allCases) { module in
                            CleanupModuleCard(
                                module: module,
                                isSelected: selectedModule == module
                            ) {
                                selectedModule = module
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Cleanup")
            .navigationDestination(for: CleanupModule.self) { module in
                moduleDetailView(for: module)
            }
            .task {
                checkPermissions()
            }
            .photoPermissionAlert(issue: $permissionIssue)
            .trackScreen("CleanupView")
        }
    }
    
    private func checkPermissions() {
        if let issue = appState.checkPhotoPermission() {
            permissionIssue = issue
        }
    }
    
    @ViewBuilder
    private func moduleDetailView(for module: CleanupModule) -> some View {
        switch module {
        case .duplicates:
            DuplicatesView(
                appState: appState,
                onOpenSettings: onOpenSettings
            )
        case .screenshots:
            ScreenshotsView(appState: appState)
        case .largeVideos:
            LargeVideosView(appState: appState)
        }
    }
}

#Preview {
    CleanupView(
        appState: try! AppState(),
        onOpenSettings: {}
    )
}
