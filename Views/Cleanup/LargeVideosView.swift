//
//  LargeVideosView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos
import AVKit

// MARK: - Large Video Selection Model

private struct LargeVideoSelection: Identifiable, Equatable {
    let video: PHAsset
    var id: String { video.localIdentifier }
    
    static func == (lhs: LargeVideoSelection, rhs: LargeVideoSelection) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Large Videos View

struct LargeVideosView: View {
    @Bindable var appState: AppState
    @State private var videos: [PHAsset] = []
    @State private var isLoading = true
    @State private var selectedForDeletion: Set<String> = []
    @State private var showingDeleteConfirmation = false
    @State private var fullScreenVideo: LargeVideoSelection?
    
    private var canDelete: Bool {
        !selectedForDeletion.isEmpty
    }
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView("Scanning videos...")
            } else if videos.isEmpty {
                ContentUnavailableView(
                    "No Large Videos",
                    systemImage: "film",
                    description: Text("No videos over 100MB found")
                )
            } else {
                VStack(spacing: 0) {
                    deleteButton
                        .padding()
                        .disabled(!canDelete)
                    
                    List {
                        ForEach(videos, id: \.localIdentifier) { video in
                            let isSelected = selectedForDeletion.contains(video.localIdentifier)
                            LargeVideoRow(
                                video: video,
                                photoLibrary: appState.photoLibrary,
                                isSelected: isSelected,
                                onToggleSelection: {
                                    toggleSelection(video)
                                },
                                onVideoTap: {
                                    fullScreenVideo = LargeVideoSelection(video: video)
                                }
                            )
                            .listRowBackground(
                                isSelected ? Color.red.opacity(0.15) : nil
                            )
                        }
                    }
                }
            }
        }
        .navigationTitle("Large Videos")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete Selected Videos?", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete \(selectedForDeletion.count) Videos", role: .destructive) {
                deleteSelectedVideos()
            }
        } message: {
            Text("Selected videos will be moved to Recently Deleted. This action cannot be undone.")
        }
        .onChange(of: fullScreenVideo) { oldValue, newValue in
            if let selection = newValue {
                presentVideoPlayer(for: selection.video)
            }
        }
        .trackScreen("LargeVideosView")
        .task {
            await loadVideos()
        }
    }
    
    private var deleteButton: some View {
        Button(role: .destructive) {
            showingDeleteConfirmation = true
        } label: {
            HStack {
                Image(systemName: "trash")
                if canDelete {
                    Text("Delete \(selectedForDeletion.count) Videos")
                } else {
                    Text("Delete Videos")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
    }
    
    private func toggleSelection(_ video: PHAsset) {
        if selectedForDeletion.contains(video.localIdentifier) {
            selectedForDeletion.remove(video.localIdentifier)
        } else {
            selectedForDeletion.insert(video.localIdentifier)
        }
    }
    
    private func deleteSelectedVideos() {
        AnalyticsService.trackLargeVideosDeleted(count: selectedForDeletion.count)
        CrashlyticsService.logAction("delete_large_videos", parameters: [
            "count": "\(selectedForDeletion.count)"
        ])
        let identifiers = Array(selectedForDeletion)
        let fetchResult = appState.photoLibrary.fetchAssets(identifiers: identifiers)
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        
        Task {
            do {
                try await appState.photoLibrary.deleteAssets(assets)
            } catch {
                CrashlyticsService.recordError(error, context: "delete_large_videos")
                print("Error deleting selected videos: \(error)")
                return
            }
            await appState.syncDeletions()
            selectedForDeletion.removeAll()
            await loadVideos()
        }
    }
    
    private func loadVideos() async {
        videos = appState.photoLibrary.fetchLargeVideos(overMB: 100)
        isLoading = false
    }
    
    private func presentVideoPlayer(for video: PHAsset) {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        
        PHImageManager.default().requestPlayerItem(forVideo: video, options: options) { playerItem, _ in
            Task { @MainActor in
                guard let playerItem else { return }
                
                let player = AVPlayer(playerItem: playerItem)
                let playerVC = AVPlayerViewController()
                playerVC.player = player
                playerVC.allowsPictureInPicturePlayback = true
                
                // Find the root view controller and present from there
                guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                      let rootVC = windowScene.windows.first?.rootViewController else {
                    return
                }
                
                // Get the topmost presented controller
                var topVC = rootVC
                while let presented = topVC.presentedViewController {
                    topVC = presented
                }
                
                topVC.present(playerVC, animated: true) {
                    player.play()
                }
                
                // Clear our state when player is dismissed
                self.fullScreenVideo = nil
            }
        }
    }
}

// MARK: - Large Video Row

private struct LargeVideoRow: View {
    let video: PHAsset
    let photoLibrary: PhotoLibraryService
    let isSelected: Bool
    let onToggleSelection: () -> Void
    let onVideoTap: () -> Void
    
    @State private var thumbnail: UIImage?
    @State private var fileSize: Int64 = 0
    
    var body: some View {
        HStack(spacing: 12) {
            // Checkbox
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? .blue : .secondary)
            
            // Video thumbnail - tapping opens full screen player
            Button(action: onVideoTap) {
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let thumbnail {
                            Image(uiImage: thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            Rectangle()
                                .fill(Color(.systemGray5))
                        }
                    }
                    .frame(width: 80, height: 60)
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay(
                        Image(systemName: "play.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .shadow(radius: 2)
                    )
                    
                    Text(formatDuration(video.duration))
                        .font(.caption2)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial)
                        .clipShape(.capsule)
                        .padding(4)
                }
            }
            .buttonStyle(.plain)
            
            // Info section
            VStack(alignment: .leading, spacing: 4) {
                if let date = video.creationDate {
                    Text(date, style: .date)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                }
                
                Text(formatFileSize(fileSize))
                    .font(.caption)
                    .foregroundStyle(.red)
                
                if isSelected {
                    Text("Will be deleted")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.red)
                        .clipShape(.capsule)
                }
            }
            
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleSelection)
        .task {
            await loadInfo()
        }
    }
    
    private func loadInfo() async {
        thumbnail = await photoLibrary.requestThumbnail(for: video, targetSize: CGSize(width: 160, height: 120))
        
        let resources = PHAssetResource.assetResources(for: video)
        for resource in resources {
            if let size = resource.value(forKey: "fileSize") as? Int64 {
                fileSize = size
                break
            }
        }
    }
    
    private func formatDuration(_ seconds: Double) -> String {
        let minutes = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, secs)
    }
    
    private func formatFileSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
