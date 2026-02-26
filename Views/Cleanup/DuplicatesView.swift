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
    
    var id: String { asset.localIdentifier }
}

// MARK: - Duplicates View

struct DuplicatesView: View {
    @Bindable var appState: AppState
    let onOpenSettings: () -> Void
    @State private var duplicateGroups: [[IndexedAsset]] = []
    @State private var isLoading = false
    @State private var isScanning = false
    @State private var isGeneratingHashes = false
    @State private var scanTask: Task<Void, Never>?
    @State private var scanProgressDetail = "Preparing scan..."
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
        ZStack {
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
                        ForEach(Array(duplicateGroups.enumerated()), id: \.offset) { index, group in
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
                            .listSectionSeparator(.hidden)
                        }
                    }
                }
            }
            .opacity(isLoading ? 0 : 1)
            
            if isLoading {
                Color.black.opacity(0.2)
                    .ignoresSafeArea()
                DuplicateScanProgressView(
                    detailText: scanProgressDetail,
                    onCancel: {
                        cancelScan()
                    }
                )
                .transition(.opacity)
            }
        }
        .navigationTitle("Duplicates")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isLoading || isGeneratingHashes {
                    ProgressView()
                } else {
                    Button("Rescan") {
                        startScan(forceRescan: true)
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
        .trackScreen("DuplicatesView")
        .task {
            startScan()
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
        AnalyticsService.trackPhotosDeleted(context: "duplicates", count: uncheckedItemsToDeleteCount)
        CrashlyticsService.logAction("delete_duplicate_unchecked", parameters: [
            "count": "\(uncheckedItemsToDeleteCount)"
        ])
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
            do {
                try await appState.photoLibrary.deleteAssets(assets)
            } catch {
                CrashlyticsService.recordError(error, context: "delete_duplicate_photos")
                print("Error deleting duplicate photos: \(error)")
                return
            }
            await appState.syncDeletions()
            appState.invalidateDuplicateCache()
            checkedAssetIds.removeAll()
            startScan(forceRescan: true)
        }
    }
    
    @MainActor
    private func scan(forceRescan: Bool = false) async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }
        let startTime = ContinuousClock.now
        let minimumLoadingDisplay = Duration.milliseconds(350)
        
        // Check how many assets need hashes before showing progress
        let assetsNeedingHashes = try? appState.database.fetchAssetsWithoutAnyHash(limit: 1)
        let needsHashGeneration = (assetsNeedingHashes?.count ?? 0) > 0
        
        // If cache is valid, no new hashes needed, and not forcing rescan, use cached results
        if !forceRescan && !needsHashGeneration && appState.isDuplicateCacheValid() {
            if let cached = appState.cachedDuplicateGroups {
                print("[DuplicatesView] Using cached results")
                duplicateGroups = cached
                checkedAssetIds = []
                scanTask = nil
                return
            }
        }
        
        isLoading = true
        scanProgressDetail = "Checking for new photos..."
        await Task.yield()
        
        // Only generate hashes if there are new photos without hashes
        if needsHashGeneration {
            // Invalidate cache since we're generating new hashes
            appState.invalidateDuplicateCache()
            isGeneratingHashes = true
            await Task.yield()
            do {
                scanProgressDetail = "Generating hashes..."
                try await appState.indexingService.generateHashes(limit: 500) { processed, total in
                    if total > 0 {
                        self.scanProgressDetail = "Generating hashes \(processed) of \(total)"
                    }
                }
                try Task.checkCancellation()
            } catch is CancellationError {
                isGeneratingHashes = false
                isLoading = false
                scanTask = nil
                return
            } catch {
                CrashlyticsService.recordError(error, context: "duplicate_hash_generation")
                print("[DuplicatesView] Hash generation error: \(error)")
                if await appState.recoverDatabaseIfNeeded(for: error, context: "duplicatesHashGeneration") {
                    isGeneratingHashes = false
                    isLoading = false
                    return
                }
            }
            isGeneratingHashes = false
        }
        
        // Find duplicates using the selected algorithm
        do {
            let threshold = Int(appState.duplicateSimilarityThreshold)
            let algorithm = appState.duplicateHashAlgorithm.rawValue
            let timeWindowSeconds = appState.duplicateTimeWindowEnabled ? appState.duplicateTimeWindowSeconds : nil
            scanProgressDetail = "Comparing photos..."
            print("[DuplicatesView] Starting comparison with threshold=\(threshold), algorithm=\(algorithm)")
            try Task.checkCancellation()
            let newGroups = try await appState.database.fetchPotentialDuplicatesAsync(
                similarityThreshold: threshold,
                algorithm: algorithm,
                timeWindowSeconds: timeWindowSeconds,
                onProgress: { processed, total in
                    if total > 0 {
                        self.scanProgressDetail = "Comparing photos \(processed) of \(total)"
                    } else {
                        self.scanProgressDetail = "No eligible photos to compare"
                    }
                }
            )
            try Task.checkCancellation()
            print("[DuplicatesView] Comparison complete, found \(newGroups.count) groups")
            duplicateGroups = newGroups
            appState.updateDuplicateCache(groups: newGroups)
            checkedAssetIds = []
            AnalyticsService.trackDuplicateScanCompleted(groupsFound: newGroups.count)
        } catch is CancellationError {
            print("[DuplicatesView] Comparison cancelled")
        } catch {
            CrashlyticsService.recordError(error, context: "duplicate_comparison")
            print("[DuplicatesView] Comparison error: \(error)")
            if await appState.recoverDatabaseIfNeeded(for: error, context: "duplicatesComparison") {
                isLoading = false
                return
            }
        }
        
        let elapsed = ContinuousClock.now - startTime
        if elapsed < minimumLoadingDisplay {
            let remaining = minimumLoadingDisplay - elapsed
            try? await Task.sleep(for: remaining)
        }
        
        isLoading = false
        scanProgressDetail = "Preparing scan..."
        scanTask = nil
    }

    private func startScan(forceRescan: Bool = false) {
        scanTask?.cancel()
        scanProgressDetail = "Starting scan..."
        scanTask = Task {
            await scan(forceRescan: forceRescan)
        }
    }

    private func cancelScan() {
        scanTask?.cancel()
    }
}

private struct DuplicateScanProgressView: View {
    let detailText: String
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Scanning for duplicates...")
                .font(.headline)
            Text(detailText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Cancel", role: .cancel, action: onCancel)
                .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.thinMaterial, in: .rect(cornerRadius: 16))
        .padding()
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
    
    private let checkboxSize: CGFloat = 28
    private let rowSpacing: CGFloat = 12
    private let thumbnailSize: CGFloat = 60
    private var dividerLeadingInset: CGFloat {
        checkboxSize + (rowSpacing * 2) + thumbnailSize
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: rowSpacing) {
                // Checkbox
                Button(action: onToggleCheck) {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isChecked ? .blue : .secondary)
                }
                .buttonStyle(.plain)
                .frame(width: checkboxSize, height: checkboxSize)
                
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
                    .frame(width: thumbnailSize, height: thumbnailSize)
                    .clipShape(.rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                
                Button(action: onToggleCheck) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let date = asset.creationDate {
                            Text(date, format: .dateTime.year().month().day())
                                .font(.body)
                                .foregroundStyle(.primary)
                            
                            Text(date, format: .dateTime.hour().minute().second())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        
                        Text("Will be deleted")
                            .font(.caption)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.red)
                            .clipShape(.capsule)
                            .opacity(isPendingDelete ? 1 : 0)
                            .accessibilityHidden(!isPendingDelete)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            
            Divider()
                .padding(.leading, dividerLeadingInset)
        }
        .listRowBackground(
            isPendingDelete ? Color.red.opacity(0.15) : nil
        )
        .listRowSeparator(.hidden)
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
