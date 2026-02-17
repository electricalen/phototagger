//
//  DuplicatesView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

// MARK: - Full Screen Selection Model

private struct DuplicateFullScreenSelection: Identifiable {
    let asset: IndexedAsset
    let group: [IndexedAsset]
    
    var id: Int64 { asset.id ?? 0 }
}

// MARK: - Duplicates View

struct DuplicatesView: View {
    @Bindable var appState: AppState
    let onOpenSettings: () -> Void
    @State private var duplicateGroups: [[IndexedAsset]] = []
    @State private var isLoading = false
    @State private var isScanning = false
    @State private var isGeneratingHashes = false
    @State private var checkedAssetIds: Set<Int64> = []
    @State private var showingDeleteConfirmation = false
    @State private var fullScreenSelection: DuplicateFullScreenSelection?
    
    /// Returns true if a group has at least one checked item
    private func groupHasCheckedItem(group: [IndexedAsset]) -> Bool {
        group.contains { asset in
            guard let id = asset.id else { return false }
            return checkedAssetIds.contains(id)
        }
    }
    
    /// Returns the count of unchecked items that will be deleted
    private var uncheckedItemsToDeleteCount: Int {
        duplicateGroups.reduce(0) { count, group in
            guard groupHasCheckedItem(group: group) else { return count }
            return count + group.filter { asset in
                guard let id = asset.id else { return true }
                return !checkedAssetIds.contains(id)
            }.count
        }
    }
    
    /// Returns whether the delete button should be enabled
    private var canDelete: Bool {
        uncheckedItemsToDeleteCount > 0
    }
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView("Scanning for duplicates...")
            } else {
                VStack(spacing: 0) {
                    if !duplicateGroups.isEmpty {
                        deleteUncheckedButton
                            .padding()
                            .disabled(!canDelete)
                    }
                    
                    SensitivityIndicator(
                        threshold: appState.duplicateSimilarityThreshold,
                        algorithm: appState.duplicateHashAlgorithm,
                        onOpenSettings: onOpenSettings
                    )
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    
                    if duplicateGroups.isEmpty {
                        ContentUnavailableView(
                            "No Duplicates Found",
                            systemImage: "checkmark.circle",
                            description: Text("Your library appears to be duplicate-free!")
                        )
                    } else {
                        List {
                            ForEach(duplicateGroups.enumerated(), id: \.offset) { index, group in
                                Section("Group \(index + 1) (\(group.count) similar)") {
                                    let groupHasSelection = groupHasCheckedItem(group: group)
                                    ForEach(group) { asset in
                                        let isChecked = asset.id.map { checkedAssetIds.contains($0) } ?? false
                                        DuplicateAssetRow(
                                            asset: asset,
                                            photoLibrary: appState.photoLibrary,
                                            isChecked: isChecked,
                                            isPendingDelete: groupHasSelection && !isChecked,
                                            onToggleCheck: {
                                                toggleCheck(asset)
                                            },
                                            onImageTap: {
                                                fullScreenSelection = DuplicateFullScreenSelection(asset: asset, group: group)
                                            }
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Duplicates")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isLoading || isGeneratingHashes {
                    ProgressView()
                } else {
                    Button("Rescan") {
                        Task { await scan() }
                    }
                }
            }
        }
        .alert("Delete Unchecked Photos?", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete \(uncheckedItemsToDeleteCount) Photos", role: .destructive) {
                deleteUncheckedPhotos()
            }
        } message: {
            Text("All unchecked photos in groups where at least one photo is checked will be moved to Recently Deleted. This action cannot be undone.")
        }
        .fullScreenCover(item: $fullScreenSelection) { selection in
            let initialIndex = selection.group.firstIndex(where: { $0.id == selection.asset.id }) ?? 0
            DuplicateFullScreenView(
                group: selection.group,
                initialIndex: initialIndex,
                photoLibrary: appState.photoLibrary,
                checkedAssetIds: $checkedAssetIds,
                onDismiss: {
                    fullScreenSelection = nil
                }
            )
        }
        .task {
            await scan()
        }
    }
    
    private var deleteUncheckedButton: some View {
        Button(role: .destructive) {
            showingDeleteConfirmation = true
        } label: {
            HStack {
                Image(systemName: "trash")
                if canDelete {
                    Text("Delete \(uncheckedItemsToDeleteCount) Unchecked")
                } else {
                    Text("Delete Unchecked")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
    }
    
    private func toggleCheck(_ asset: IndexedAsset) {
        guard let id = asset.id else { return }
        if checkedAssetIds.contains(id) {
            checkedAssetIds.remove(id)
        } else {
            checkedAssetIds.insert(id)
        }
    }
    
    private func deleteUncheckedPhotos() {
        var identifiersToDelete: [String] = []
        
        for group in duplicateGroups {
            guard groupHasCheckedItem(group: group) else { continue }
            
            for asset in group {
                guard let id = asset.id else { continue }
                if !checkedAssetIds.contains(id) {
                    identifiersToDelete.append(asset.localIdentifier)
                }
            }
        }
        
        guard !identifiersToDelete.isEmpty else { return }
        
        let fetchResult = appState.photoLibrary.fetchAssets(identifiers: identifiersToDelete)
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        
        Task {
            try? await appState.photoLibrary.deleteAssets(assets)
            await appState.syncDeletions()
            checkedAssetIds.removeAll()
            await scan()
        }
    }
    
    @MainActor
    private func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }
        let startTime = ContinuousClock.now
        let minimumLoadingDisplay = Duration.milliseconds(350)
        isLoading = true
        defer { isLoading = false }
        duplicateGroups = [] // Clear previous results
        checkedAssetIds = [] // Clear selections
        await Task.yield()
        
        // Generate feature prints for any new assets
        isGeneratingHashes = true
        defer { isGeneratingHashes = false }
        await Task.yield()
        do {
            try await appState.indexingService.generateHashes(limit: 500)
        } catch {
        }
        
        // Find duplicates using the selected algorithm
        do {
            let threshold = Int(appState.duplicateSimilarityThreshold)
            let algorithm = appState.duplicateHashAlgorithm.rawValue
            duplicateGroups = try appState.database.fetchPotentialDuplicates(
                similarityThreshold: threshold,
                algorithm: algorithm
            )
        } catch {
        }
        
        let elapsed = ContinuousClock.now - startTime
        if elapsed < minimumLoadingDisplay {
            let remaining = minimumLoadingDisplay - elapsed
            try? await Task.sleep(for: remaining)
        }
    }
}

// MARK: - Sensitivity Indicator

private struct SensitivityIndicator: View {
    let threshold: Double
    let algorithm: AppState.HashAlgorithm
    let onOpenSettings: () -> Void
    
    private var sensitivityLabel: String {
        switch Int(threshold) {
        case 0...2:
            return "Strict"
        case 3...5:
            return "Normal"
        case 6...8:
            return "Relaxed"
        default:
            return "Very relaxed"
        }
    }
    
    private var sensitivityColor: Color {
        switch Int(threshold) {
        case 0...2:
            return .green
        case 3...5:
            return .blue
        case 6...8:
            return .orange
        default:
            return .red
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(sensitivityColor)
                        .frame(width: 8, height: 8)
                    Text("\(algorithm.shortName) · \(sensitivityLabel)")
                        .font(.subheadline)
                        .fontWeight(.medium)
                }
                
                Text("Threshold: \(Int(threshold))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            
            Spacer()
            
            Button(action: onOpenSettings) {
                HStack(spacing: 4) {
                    Text("Adjust in Settings")
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(algorithm.shortName) sensitivity: \(sensitivityLabel), threshold \(Int(threshold)). Adjust in Settings.")
    }
}

// MARK: - Duplicate Asset Row

private struct DuplicateAssetRow: View {
    let asset: IndexedAsset
    let photoLibrary: PhotoLibraryService
    let isChecked: Bool
    let isPendingDelete: Bool
    let onToggleCheck: () -> Void
    let onImageTap: () -> Void
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
        HStack(spacing: 12) {
            // Checkbox
            Button(action: onToggleCheck) {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isChecked ? .blue : .secondary)
            }
            .buttonStyle(.plain)
            
            Button(action: onImageTap) {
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
                .frame(width: 60, height: 60)
                .clipShape(.rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            
            VStack(alignment: .leading, spacing: 4) {
                Text("\(asset.pixelWidth) × \(asset.pixelHeight)")
                    .font(.subheadline)
                
                if let date = asset.creationDate {
                    Text(date, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                if isPendingDelete {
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
        .listRowBackground(
            isPendingDelete ? Color.red.opacity(0.15) : nil
        )
        .task {
            await loadThumbnail()
        }
    }
    
    private func loadThumbnail() async {
        guard let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }
        thumbnail = await photoLibrary.requestThumbnail(for: phAsset, targetSize: CGSize(width: 120, height: 120))
    }
}

// MARK: - Duplicate Full Screen View

private struct DuplicateFullScreenView: View {
    let group: [IndexedAsset]
    let initialIndex: Int
    let photoLibrary: PhotoLibraryService
    @Binding var checkedAssetIds: Set<Int64>
    let onDismiss: () -> Void
    
    @State private var currentIndex: Int
    
    init(group: [IndexedAsset], initialIndex: Int, photoLibrary: PhotoLibraryService, checkedAssetIds: Binding<Set<Int64>>, onDismiss: @escaping () -> Void) {
        self.group = group
        self.initialIndex = initialIndex
        self.photoLibrary = photoLibrary
        self._checkedAssetIds = checkedAssetIds
        self.onDismiss = onDismiss
        self._currentIndex = State(initialValue: initialIndex)
    }
    
    private var currentAsset: IndexedAsset? {
        guard currentIndex >= 0 && currentIndex < group.count else { return nil }
        return group[currentIndex]
    }
    
    private var isCurrentChecked: Bool {
        guard let asset = currentAsset, let id = asset.id else { return false }
        return checkedAssetIds.contains(id)
    }
    
    var body: some View {
        NavigationStack {
            TabView(selection: $currentIndex) {
                ForEach(Array(group.enumerated()), id: \.element.id) { index, asset in
                    DuplicateFullScreenPage(
                        asset: asset,
                        photoLibrary: photoLibrary
                    )
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color.black)
            .ignoresSafeArea()
            .navigationTitle("\(currentIndex + 1) of \(group.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(Color.black.opacity(0.8), for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.headline)
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: toggleCurrentCheck) {
                        HStack(spacing: 6) {
                            Image(systemName: isCurrentChecked ? "checkmark.circle.fill" : "circle")
                            Text(isCurrentChecked ? "Selected" : "Select")
                        }
                    }
                    .tint(isCurrentChecked ? .blue : .white)
                }
            }
        }
    }
    
    private func toggleCurrentCheck() {
        guard let asset = currentAsset, let id = asset.id else { return }
        if checkedAssetIds.contains(id) {
            checkedAssetIds.remove(id)
        } else {
            checkedAssetIds.insert(id)
        }
    }
}

// MARK: - Duplicate Full Screen Page

private struct DuplicateFullScreenPage: View {
    let asset: IndexedAsset
    let photoLibrary: PhotoLibraryService
    
    @State private var fullImage: UIImage?
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                
                if let fullImage {
                    Image(uiImage: fullImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: geometry.size.width, maxHeight: geometry.size.height)
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
        }
        .task {
            await loadFullImage()
        }
    }
    
    private func loadFullImage() async {
        guard let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }
        fullImage = await photoLibrary.requestFullSizeImage(for: phAsset)
    }
}
