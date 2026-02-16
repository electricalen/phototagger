//
//  PhotoGridItem.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// A single photo item in the grid view
struct PhotoGridItem: View {
    let asset: IndexedAsset
    let isSelected: Bool
    let isSelectionMode: Bool
    let photoLibrary: PhotoLibraryService
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Thumbnail
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Rectangle()
                        .fill(Color(.systemGray5))
                        .overlay {
                            ProgressView()
                                .scaleEffect(0.8)
                        }
                }
            }
            .frame(minWidth: 100, minHeight: 100)
            .clipped()
            
            // Type indicator badge
            if asset.assetType != .general {
                typeBadge
            }
            
            // Video duration badge
            if asset.isVideo {
                videoBadge
            }
            
            // Selection overlay
            if isSelectionMode {
                selectionOverlay
            }
        }
        .aspectRatio(1, contentMode: .fill)
        .clipShape(.rect(cornerRadius: 0))
        .task {
            await loadThumbnail()
        }
    }
    
    private var typeBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: asset.assetType.icon)
                .font(.caption2)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.ultraThinMaterial)
        .clipShape(.capsule)
        .padding(4)
    }
    
    private var videoBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "play.fill")
                .font(.caption2)
            Text(formatDuration(asset.duration))
                .font(.caption2)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.ultraThinMaterial)
        .clipShape(.capsule)
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }
    
    private var selectionOverlay: some View {
        ZStack {
            if isSelected {
                Color.blue.opacity(0.3)
            }
            
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? .white : .white.opacity(0.8))
                .shadow(radius: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(8)
        }
    }
    
    private func loadThumbnail() async {
        guard thumbnail == nil,
              let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }
        
        let size = CGSize(width: 200, height: 200)
        thumbnail = await photoLibrary.requestThumbnail(for: phAsset, targetSize: size)
    }
    
    private func formatDuration(_ seconds: Double) -> String {
        let minutes = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, secs)
    }
}

#Preview {
    PhotoGridItem(
        asset: IndexedAsset(
            localIdentifier: "test",
            assetType: .screenshot
        ),
        isSelected: false,
        isSelectionMode: false,
        photoLibrary: PhotoLibraryService()
    )
    .frame(width: 150, height: 150)
}
