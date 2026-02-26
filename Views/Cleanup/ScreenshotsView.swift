//
//  ScreenshotsView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

// MARK: - Screenshots View

struct ScreenshotsView: View {
    @Bindable var appState: AppState
    @State private var screenshots: [IndexedAsset] = []
    @State private var isLoading = true
    @State private var selectedForDeletion: Set<Int64> = []
    @State private var showingDeleteConfirmation = false
    
    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 150), spacing: 2)
    ]
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading screenshots...")
            } else if screenshots.isEmpty {
                ContentUnavailableView(
                    "No Screenshots",
                    systemImage: "camera.viewfinder",
                    description: Text("No screenshots found in your library")
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 2) {
                        ForEach(screenshots) { asset in
                            ScreenshotGridItem(
                                asset: asset,
                                isSelected: asset.id.map { selectedForDeletion.contains($0) } ?? false,
                                photoLibrary: appState.photoLibrary
                            ) {
                                toggleSelection(asset)
                            }
                        }
                    }
                }
                .overlay(alignment: .bottom) {
                    if !selectedForDeletion.isEmpty {
                        deleteToolbar
                    }
                }
            }
        }
        .navigationTitle("Screenshots (\(screenshots.count))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !screenshots.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(selectedForDeletion.count == screenshots.count ? "Deselect All" : "Select All") {
                        if selectedForDeletion.count == screenshots.count {
                            selectedForDeletion.removeAll()
                        } else {
                            selectedForDeletion = Set(screenshots.compactMap { $0.id })
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete \(selectedForDeletion.count) screenshots?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                deleteSelected()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will move the screenshots to Recently Deleted in Photos.")
        }
        .trackScreen("ScreenshotsView")
        .task {
            await loadScreenshots()
        }
    }
    
    private var deleteToolbar: some View {
        HStack {
            Text("\(selectedForDeletion.count) selected")
                .font(.headline)
            
            Spacer()
            
            Button(role: .destructive) {
                showingDeleteConfirmation = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
        .padding()
        .background(.ultraThinMaterial)
    }
    
    private func toggleSelection(_ asset: IndexedAsset) {
        guard let id = asset.id else { return }
        if selectedForDeletion.contains(id) {
            selectedForDeletion.remove(id)
        } else {
            selectedForDeletion.insert(id)
        }
    }
    
    private func loadScreenshots() async {
        do {
            screenshots = try appState.database.fetchScreenshots()
        } catch {
            CrashlyticsService.recordError(error, context: "load_screenshots")
            print("Error loading screenshots: \(error)")
        }
        isLoading = false
    }

    private func deleteSelected() {
        AnalyticsService.trackScreenshotsDeleted(count: selectedForDeletion.count)
        CrashlyticsService.logAction("delete_screenshots", parameters: [
            "count": "\(selectedForDeletion.count)"
        ])
        let identifiers = screenshots
            .filter { asset in
                guard let assetId = asset.id else { return false }
                return selectedForDeletion.contains(assetId)
            }
            .map { $0.localIdentifier }
        
        let fetchResult = appState.photoLibrary.fetchAssets(identifiers: identifiers)
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        
        Task {
            do {
                try await appState.photoLibrary.deleteAssets(assets)
            } catch {
                CrashlyticsService.recordError(error, context: "delete_screenshots")
                print("Error deleting screenshots: \(error)")
                return
            }
            await appState.syncDeletions()
            await loadScreenshots()
            selectedForDeletion.removeAll()
        }
    }
}

// MARK: - Screenshot Grid Item

private struct ScreenshotGridItem: View {
    let asset: IndexedAsset
    let isSelected: Bool
    let photoLibrary: PhotoLibraryService
    let onTap: () -> Void
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topTrailing) {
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
                .frame(minWidth: 100, minHeight: 100)
                .clipped()
                
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? .blue : .white.opacity(0.8))
                    .shadow(radius: 2)
                    .padding(8)
            }
            .aspectRatio(1, contentMode: .fill)
        }
        .buttonStyle(.plain)
        .task {
            await loadThumbnail()
        }
    }
    
    private func loadThumbnail() async {
        guard let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }
        thumbnail = await photoLibrary.requestThumbnail(for: phAsset, targetSize: CGSize(width: 200, height: 200))
    }
}
