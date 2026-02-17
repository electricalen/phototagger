//
//  CleanupModule.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

/// Enum representing the different cleanup module types
enum CleanupModule: String, CaseIterable, Identifiable {
    case duplicates = "Duplicates"
    case screenshots = "Screenshots"
    case largeVideos = "Large Videos"
    case untagged = "Untagged"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .duplicates: "square.on.square"
        case .screenshots: "camera.viewfinder"
        case .largeVideos: "film"
        case .untagged: "tag.slash"
        }
    }
    
    var color: Color {
        switch self {
        case .duplicates: .orange
        case .screenshots: .purple
        case .largeVideos: .red
        case .untagged: .gray
        }
    }
    
    var description: String {
        switch self {
        case .duplicates: "Find similar and duplicate photos"
        case .screenshots: "Review and clean up screenshots"
        case .largeVideos: "Find videos taking up space"
        case .untagged: "Photos without any tags"
        }
    }
}

// MARK: - Storage Stats Card

struct StorageStatsCard: View {
    @Bindable var appState: AppState
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Library Overview")
                        .font(.headline)
                    
                    Text("\(appState.statistics.totalAssets) total items")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "photo.stack.fill")
                    .font(.title)
                    .foregroundStyle(.blue)
            }
            
            // Progress indicators
            HStack(spacing: 20) {
                StatIndicator(
                    value: appState.statistics.taggedAssets,
                    total: max(appState.statistics.totalAssets, 1),
                    label: "Tagged",
                    color: .green
                )
                
                StatIndicator(
                    value: appState.statistics.untaggedAssets,
                    total: max(appState.statistics.totalAssets, 1),
                    label: "Untagged",
                    color: .gray
                )
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 16))
        .padding(.horizontal)
    }
}

struct StatIndicator: View {
    let value: Int
    let total: Int
    let label: String
    let color: Color
    
    private var percentage: Double {
        Double(value) / Double(total)
    }
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.2), lineWidth: 6)
                
                Circle()
                    .trim(from: 0, to: percentage)
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                
                Text("\(value)")
                    .font(.headline)
            }
            .frame(width: 60, height: 60)
            
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Cleanup Module Card

struct CleanupModuleCard: View {
    let module: CleanupModule
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        NavigationLink(value: module) {
            HStack(spacing: 16) {
                Image(systemName: module.icon)
                    .font(.title2)
                    .foregroundStyle(module.color)
                    .frame(width: 50, height: 50)
                    .background(module.color.opacity(0.15))
                    .clipShape(.rect(cornerRadius: 12))
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(module.rawValue)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    
                    Text(module.description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
