//
//  MainTabView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

/// The main tab-based navigation view
struct MainTabView: View {
    @Bindable var appState: AppState
    @State private var selectedTab: TabItem = .library
    
    enum TabItem: String, CaseIterable {
        case library = "Library"
        case tags = "Tags"
        case cleanup = "Cleanup"
        case capture = "Capture"
        
        var icon: String {
            switch self {
            case .library: "photo.on.rectangle"
            case .tags: "tag"
            case .cleanup: "sparkles"
            case .capture: "camera"
            }
        }
        
        var selectedIcon: String {
            switch self {
            case .library: "photo.on.rectangle.fill"
            case .tags: "tag.fill"
            case .cleanup: "sparkles"
            case .capture: "camera.fill"
            }
        }
    }
    
    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(value: TabItem.library) {
                LibraryView(appState: appState)
            } label: {
                Label(TabItem.library.rawValue, systemImage: TabItem.library.icon)
            }
            
            Tab(value: TabItem.tags) {
                TagsView(appState: appState)
            } label: {
                Label(TabItem.tags.rawValue, systemImage: TabItem.tags.icon)
            }
            
            Tab(value: TabItem.cleanup) {
                CleanupView(appState: appState)
            } label: {
                Label(TabItem.cleanup.rawValue, systemImage: TabItem.cleanup.icon)
            }
            
            Tab(value: TabItem.capture) {
                CaptureView(appState: appState)
            } label: {
                Label(TabItem.capture.rawValue, systemImage: TabItem.capture.icon)
            }
        }
        .tint(.blue)
    }
}

#Preview {
    MainTabView(appState: try! AppState())
}
