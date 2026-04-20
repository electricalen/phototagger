//
//  OnboardingView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// The onboarding flow for first-time users
struct OnboardingView: View {
    @Bindable var appState: AppState
    @State private var currentPage = 0
    @State private var isRequestingPermission = false
    
    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $currentPage) {
                WelcomePage()
                    .tag(0)

                PermissionPage(
                    authStatus: appState.authorizationStatus,
                    isRequesting: isRequestingPermission,
                    onRequestAccess: requestAccess,
                    onComplete: completeOnboarding
                )
                .tag(1)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.easeInOut, value: currentPage)

            // Page indicator and navigation
            HStack {
                if currentPage > 0 {
                    Button("Back") {
                        withAnimation { currentPage -= 1 }
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer()

                PageIndicator(currentPage: currentPage, totalPages: 2)

                Spacer()

                if currentPage < 1 {
                    Button("Next") {
                        withAnimation { currentPage += 1 }
                    }
                    .fontWeight(.semibold)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .trackScreen("OnboardingView")
    }
    
    private func requestAccess() {
        isRequestingPermission = true
        CrashlyticsService.logAction("onboarding_request_access")
        Task {
            await appState.requestPhotoAuthorization()
            isRequestingPermission = false
        }
    }

    private func completeOnboarding() {
        AnalyticsService.trackOnboardingCompleted()
        CrashlyticsService.logAction("onboarding_completed")
        appState.hasCompletedOnboarding = true
        Task {
            await appState.startIndexing()
        }
    }
}

// MARK: - Welcome Page

private struct WelcomePage: View {
    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            
            Image(systemName: "photo.stack")
                .font(.system(size: 80))
                .foregroundStyle(.blue)
                .symbolEffect(.pulse)
            
            VStack(spacing: 16) {
                Text("Welcome to Phototagger")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                
                Text("Organize your photos with powerful tags, find anything instantly, and clean up your library.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            
            Spacer()
            
            // Features list
            VStack(alignment: .leading, spacing: 18) {
                FeatureRow(
                    icon: "tag.fill",
                    color: .blue,
                    title: "Custom Tags",
                    description: "Create unlimited tags to organize photos your way"
                )

                FeatureRow(
                    icon: "camera.fill",
                    color: .orange,
                    title: "Quick Capture",
                    description: "Snap photos with tags and descriptions applied instantly"
                )

                FeatureRow(
                    icon: "magnifyingglass",
                    color: .green,
                    title: "Instant Search",
                    description: "Find photos by tags, types, and dates"
                )

                FeatureRow(
                    icon: "sparkles",
                    color: .purple,
                    title: "Smart Cleanup",
                    description: "Find duplicates, large videos, and old screenshots"
                )
            }
            .padding(.horizontal, 20)
            
            Spacer()
        }
        .padding()
    }
}

private struct FeatureRow: View {
    let icon: String
    let color: Color
    let title: String
    let description: String
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 40)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Permission Page

private struct PermissionPage: View {
    let authStatus: PHAuthorizationStatus
    let isRequesting: Bool
    let onRequestAccess: () -> Void
    let onComplete: () -> Void
    
    var hasAccess: Bool {
        authStatus == .authorized || authStatus == .limited
    }
    
    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            
            Image(systemName: hasAccess ? "checkmark.shield.fill" : "photo.badge.plus")
                .font(.system(size: 80))
                .foregroundStyle(hasAccess ? .green : .blue)
                .symbolEffect(.bounce, value: hasAccess)
            
            VStack(spacing: 16) {
                Text(hasAccess ? "You're All Set!" : "Photo Access Required")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Text(hasAccess
                     ? "Phototagger can now organize your photos. Tap below to get started."
                     : "Phototagger needs access to your photos to help you organize and find them.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            
            Spacer()
            
            if hasAccess {
                if authStatus == .limited {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                        Text("Limited access granted. You can add more photos in Settings.")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
                    .background(Color(.tertiarySystemFill))
                    .clipShape(.rect(cornerRadius: 12))
                }
                
                Button(action: onComplete) {
                    Text("Get Started")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .clipShape(.rect(cornerRadius: 14))
                }
                .padding(.horizontal)
            } else {
                VStack(spacing: 12) {
                    Button(action: onRequestAccess) {
                        HStack {
                            if isRequesting {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(isRequesting ? "Requesting..." : "Allow Photo Access")
                        }
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .clipShape(.rect(cornerRadius: 14))
                    }
                    .disabled(isRequesting)
                    
                    if authStatus == .denied {
                        Text("Access was denied. Please enable it in Settings.")
                            .font(.caption)
                            .foregroundStyle(.red)
                        
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.horizontal)
            }
            
            Spacer()
        }
        .padding()
    }
}

// MARK: - Page Indicator

private struct PageIndicator: View {
    let currentPage: Int
    let totalPages: Int
    
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<totalPages, id: \.self) { index in
                Circle()
                    .fill(index == currentPage ? Color.blue : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
                    .animation(.easeInOut, value: currentPage)
            }
        }
    }
}

#Preview {
    OnboardingView(appState: try! AppState())
}
