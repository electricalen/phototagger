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
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .duplicates: "square.on.square"
        case .screenshots: "camera.viewfinder"
        case .largeVideos: "film"
        }
    }
    
    var color: Color {
        switch self {
        case .duplicates: .orange
        case .screenshots: .purple
        case .largeVideos: .red
        }
    }
    
    var description: String {
        switch self {
        case .duplicates: "Find similar and duplicate photos"
        case .screenshots: "Review and clean up screenshots"
        case .largeVideos: "Find videos taking up space"
        }
    }
}

// MARK: - Storage Stats Card

struct StorageStatsCard: View {
    @Bindable var appState: AppState
    
    private var stats: LibraryStatistics {
        appState.statistics
    }
    
    var body: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Library Overview")
                        .font(.headline)
                    
                    Text("\(stats.totalAssets) total items")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                // Storage badge
                if stats.totalStorageBytes > 0 {
                    Text(stats.formattedTotalStorage)
                        .font(.caption)
                        .fontWeight(.medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.blue.opacity(0.15))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                }
            }
            
            // Media Type Breakdown Bar
            if stats.totalAssets > 0 {
                MediaTypeBreakdownBar(stats: stats)
            }
            
            // Stats Grid
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 16) {
                CompactStatItem(
                    icon: "photo.fill",
                    value: stats.photoCount,
                    label: "Photos",
                    color: .blue
                )
                
                CompactStatItem(
                    icon: "video.fill",
                    value: stats.videoCount,
                    label: "Videos",
                    color: .pink
                )
                
                CompactStatItem(
                    icon: "camera.viewfinder",
                    value: stats.screenshotCount,
                    label: "Screenshots",
                    color: .purple
                )
                
                CompactStatItem(
                    icon: "livephoto",
                    value: stats.livePhotoCount,
                    label: "Live Photos",
                    color: .orange
                )
                
                CompactStatItem(
                    icon: "heart.fill",
                    value: stats.favoritedCount,
                    label: "Favorites",
                    color: .red
                )
                
                CompactStatItem(
                    icon: "text.quote",
                    value: stats.withDescriptionCount,
                    label: "Described",
                    color: .green
                )
            }
            
            // Storage Comparison
            if stats.totalStorageBytes > 0 {
                StorageComparisonBar(stats: stats)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 16))
        .padding(.horizontal)
    }
}

// MARK: - Media Type Breakdown Bar

struct MediaTypeBreakdownBar: View {
    let stats: LibraryStatistics
    
    private var segments: [(color: Color, value: Int, label: String)] {
        [
            (.blue, stats.photoCount, "Photos"),
            (.pink, stats.videoCount, "Videos"),
            (.purple, stats.screenshotCount, "Screenshots"),
            (.orange, stats.livePhotoCount, "Live Photos")
        ].filter { $0.value > 0 }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Media Types")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(segments.indices, id: \.self) { index in
                        let segment = segments[index]
                        let width = geometry.size.width * CGFloat(segment.value) / CGFloat(max(stats.totalAssets, 1))
                        
                        RoundedRectangle(cornerRadius: index == 0 ? 4 : 2)
                            .fill(segment.color)
                            .frame(width: max(width - 2, 4))
                            .clipShape(
                                .rect(
                                    topLeadingRadius: index == 0 ? 4 : 0,
                                    bottomLeadingRadius: index == 0 ? 4 : 0,
                                    bottomTrailingRadius: index == segments.count - 1 ? 4 : 0,
                                    topTrailingRadius: index == segments.count - 1 ? 4 : 0
                                )
                            )
                    }
                }
            }
            .frame(height: 12)
            
            // Legend
            HStack(spacing: 12) {
                ForEach(segments.indices, id: \.self) { index in
                    let segment = segments[index]
                    HStack(spacing: 4) {
                        Circle()
                            .fill(segment.color)
                            .frame(width: 8, height: 8)
                        Text("\(segment.label)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

// MARK: - Compact Stat Item

struct CompactStatItem: View {
    let icon: String
    let value: Int
    let label: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
            
            Text("\(value)")
                .font(.headline)
                .fontWeight(.semibold)
            
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Storage Comparison Bar

struct StorageComparisonBar: View {
    let stats: LibraryStatistics
    
    private var photoPercentage: Double {
        guard stats.totalStorageBytes > 0 else { return 0 }
        return Double(stats.photoStorageBytes) / Double(stats.totalStorageBytes)
    }
    
    private var videoPercentage: Double {
        guard stats.totalStorageBytes > 0 else { return 0 }
        return Double(stats.videoStorageBytes) / Double(stats.totalStorageBytes)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Storage Usage")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    if stats.photoStorageBytes > 0 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.blue)
                            .frame(width: max(geometry.size.width * photoPercentage - 1, 4))
                    }
                    
                    if stats.videoStorageBytes > 0 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.pink)
                            .frame(width: max(geometry.size.width * videoPercentage - 1, 4))
                    }
                }
            }
            .frame(height: 12)
            
            // Storage legend
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 8, height: 8)
                    Text("Photos: \(stats.formattedPhotoStorage)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.pink)
                        .frame(width: 8, height: 8)
                    Text("Videos: \(stats.formattedVideoStorage)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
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
