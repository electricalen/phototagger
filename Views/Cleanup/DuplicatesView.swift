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
    @State private var isScanning = false
    @State private var scanTask: Task<Void, Never>?
    @State private var scanProgressDetail = ""
    @State private var checkedAssetIds: Set<Int64> = []
    @State private var showingDeleteConfirmation = false
    @State private var fullScreenSelection: DuplicateFullScreenSelection?
    @State private var hasCompletedInitialScan = false
    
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

            if duplicateGroups.isEmpty && !isScanning && hasCompletedInitialScan {
                ContentUnavailableView(
                    "No Duplicates Found",
                    systemImage: "checkmark.circle",
                    description: Text("Your library appears to be duplicate-free!")
                )
            } else {
                List {
                    // Scanning banner as first row so it stays at top and scrolls with content
                    if isScanning {
                        Section {
                            scanningBanner
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                    }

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
        .navigationTitle("Duplicates")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isScanning {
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

    // MARK: - Scanning Banner

    private var scanningBanner: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text(scanProgressDetail.isEmpty ? "Scanning..." : scanProgressDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button("Cancel") { cancelScan() }
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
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
    private func scan(forceRescan: Bool = false) {
        guard !isScanning else { return }
        isScanning = true

        // Check how many assets need hashes before showing progress
        let assetsNeedingHashes = try? appState.database.fetchAssetsWithoutAnyHash(limit: 1)
        let needsHashGeneration = (assetsNeedingHashes?.count ?? 0) > 0

        // If cache is valid, no new hashes needed, and not forcing rescan, use cached results
        if !forceRescan && !needsHashGeneration && appState.isDuplicateCacheValid() {
            if let cached = appState.cachedDuplicateGroups {
                print("[DuplicatesView] Using cached results")
                duplicateGroups = cached
                isScanning = false
                hasCompletedInitialScan = true
                return
            }
        }

        // Reset groups for a fresh scan
        duplicateGroups = []
        checkedAssetIds = []
        scanProgressDetail = "Preparing..."

        // Capture everything needed for the background task
        let indexingService = appState.indexingService
        let database = appState.database
        let appState = appState
        let threshold = Int(appState.duplicateSimilarityThreshold)
        let algorithm = appState.duplicateHashAlgorithm.rawValue
        let timeWindowSeconds = appState.duplicateTimeWindowEnabled ? appState.duplicateTimeWindowSeconds : nil

        // Run ALL work in the background. scan() returns immediately.
        scanTask = Task {
            // Helper: run comparison and append only NEW groups to avoid disrupting the UI.
            // Uses the first asset ID of each group as a stable key to detect existing groups.
            func compareAndUpdateGroups() async -> [[IndexedAsset]] {
                let groups = await Task.detached(priority: .userInitiated) {
                    (try? database.fetchPotentialDuplicates(
                        similarityThreshold: threshold,
                        algorithm: algorithm,
                        timeWindowSeconds: timeWindowSeconds
                    )) ?? []
                }.value
                await MainActor.run {
                    // Build a set of keys for groups already displayed
                    let existingKeys = Set(self.duplicateGroups.compactMap { $0.first?.id })
                    var newGroups: [[IndexedAsset]] = []
                    for group in groups {
                        guard let key = group.first?.id else { continue }
                        if !existingKeys.contains(key) {
                            newGroups.append(group)
                        }
                    }
                    if !newGroups.isEmpty {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            self.duplicateGroups.append(contentsOf: newGroups)
                        }
                    }
                }
                return groups
            }

            func finish(groups: [[IndexedAsset]]) async {
                await MainActor.run {
                    // Smart merge: keep groups the user has interacted with (has
                    // checkbox selections in) untouched so we don't add unseen
                    // assets that immediately show "Will be deleted". Replace or
                    // add only groups with no user selections.
                    let interactedKeys = Set(
                        self.duplicateGroups
                            .filter { self.groupHasCheckedItem(group: $0) }
                            .compactMap { $0.first?.id }
                    )
                    var merged: [[IndexedAsset]] = []
                    var usedKeys = Set<Int64>()

                    // First, preserve interacted groups in their current state
                    for group in self.duplicateGroups {
                        guard let key = group.first?.id, interactedKeys.contains(key) else { continue }
                        merged.append(group)
                        usedKeys.insert(key)
                    }

                    // Then add/replace non-interacted groups from the final results
                    for group in groups {
                        guard let key = group.first?.id, !usedKeys.contains(key) else { continue }
                        merged.append(group)
                        usedKeys.insert(key)
                    }

                    self.duplicateGroups = merged
                    appState.updateDuplicateCache(groups: groups)
                    AnalyticsService.trackDuplicateScanCompleted(groupsFound: groups.count)
                    self.isScanning = false
                    self.hasCompletedInitialScan = true
                    self.scanProgressDetail = ""
                }
            }

            func abort() async {
                await MainActor.run {
                    self.isScanning = false
                    self.hasCompletedInitialScan = true
                    self.scanProgressDetail = ""
                }
            }

            if needsHashGeneration {
                appState.invalidateDuplicateCache()

                let totalNeeding = (try? database.fetchAssetsWithoutAnyHash(limit: 100_000).count) ?? 0
                var totalHashed = 0
                let batchSize = 50

                // Hash in batches, comparing after each so groups appear early
                while !Task.isCancelled {
                    let remaining = (try? database.fetchAssetsWithoutAnyHash(limit: 1)) ?? []
                    if remaining.isEmpty { break }

                    // Hash one batch
                    do {
                        try await indexingService.generateHashes(limit: batchSize) { processed, _ in
                            let overall = totalHashed + processed
                            DispatchQueue.main.async {
                                self.scanProgressDetail = "Hashing photos \(overall) of \(totalNeeding)..."
                            }
                        }
                        totalHashed = min(totalHashed + batchSize, totalNeeding)
                    } catch is CancellationError {
                        await abort()
                        return
                    } catch {
                        CrashlyticsService.recordError(error, context: "duplicate_hash_generation")
                        print("[DuplicatesView] Hash generation error: \(error)")
                        await abort()
                        return
                    }

                    if Task.isCancelled { await abort(); return }

                    // Compare all hashed assets so far — groups appear after each batch
                    DispatchQueue.main.async {
                        self.scanProgressDetail = "Comparing photos..."
                    }
                    _ = await compareAndUpdateGroups()
                }

                if Task.isCancelled { await abort(); return }
            }

            // Final comparison (covers non-hash-generation path too)
            DispatchQueue.main.async {
                self.scanProgressDetail = "Comparing photos..."
            }
            let allGroups = await compareAndUpdateGroups()
            print("[DuplicatesView] Scan complete, found \(allGroups.count) groups")
            await finish(groups: allGroups)
        }
    }

    private func startScan(forceRescan: Bool = false) {
        scanTask?.cancel()
        scanProgressDetail = ""
        scanTask = nil
        scan(forceRescan: forceRescan)
    }

    private func cancelScan() {
        scanTask?.cancel()
        isScanning = false
        hasCompletedInitialScan = true
        scanProgressDetail = ""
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
