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
    @State private var selectedTab: TabItem = .inbox
    
    enum TabItem: String, CaseIterable {
        case inbox = "Inbox"
        case browse = "Browse"
        case cleanup = "Cleanup"
        case capture = "Capture"
        case settings = "Settings"
        
        var icon: String {
            switch self {
            case .inbox: "tray"
            case .browse: "magnifyingglass"
            case .cleanup: "sparkles"
            case .capture: "camera"
            case .settings: "gearshape"
            }
        }
        
        var selectedIcon: String {
            switch self {
            case .inbox: "tray.fill"
            case .browse: "magnifyingglass"
            case .cleanup: "sparkles"
            case .capture: "camera.fill"
            case .settings: "gearshape.fill"
            }
        }
    }
    
    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(value: TabItem.inbox) {
                InboxView(appState: appState)
            } label: {
                Label(TabItem.inbox.rawValue, systemImage: TabItem.inbox.icon)
            }
            
            Tab(value: TabItem.browse) {
                BrowseView(appState: appState)
            } label: {
                Label(TabItem.browse.rawValue, systemImage: TabItem.browse.icon)
            }
            
            Tab(value: TabItem.cleanup) {
                CleanupView(
                    appState: appState,
                    onOpenSettings: { selectedTab = .settings }
                )
            } label: {
                Label(TabItem.cleanup.rawValue, systemImage: TabItem.cleanup.icon)
            }
            
            Tab(value: TabItem.capture) {
                CaptureView(appState: appState)
            } label: {
                Label(TabItem.capture.rawValue, systemImage: TabItem.capture.icon)
            }
            
            Tab(value: TabItem.settings) {
                SettingsView(appState: appState)
            } label: {
                Label(TabItem.settings.rawValue, systemImage: TabItem.settings.icon)
            }
        }
        .tint(.blue)
        .onChange(of: selectedTab) { _, newTab in
            AnalyticsService.trackScreen("MainTab.\(newTab.rawValue)")
            CrashlyticsService.logScreen("MainTab/\(newTab.rawValue)")
        }
    }
}

#Preview {
    MainTabView(appState: try! AppState())
}

#Preview("Inbox Selected") {
    MainTabView(appState: try! AppState())
}

#Preview("Browse Selected") {
    let view = MainTabView(appState: try! AppState())
    return view
}
