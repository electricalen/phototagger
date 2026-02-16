//
//  ContentView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.appState) private var appState
    
    var body: some View {
        Group {
            if let appState {
                if appState.hasCompletedOnboarding {
                    MainTabView(appState: appState)
                } else {
                    OnboardingView(appState: appState)
                }
            } else {
                ProgressView("Loading...")
            }
        }
    }
}

#Preview {
    ContentView()
}
