//
//  CleanupView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos
import AVKit

/// The cleanup view for finding duplicates, screenshots, and large files
struct CleanupView: View {
    @Bindable var appState: AppState
    @State private var selectedModule: CleanupModule = .duplicates
    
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
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Storage stats header
                    StorageStatsCard(appState: appState)
                    
                    // Cleanup modules
                    VStack(spacing: 16) {
                        ForEach(CleanupModule.allCases) { module in
                            CleanupModuleCard(
                                module: module,
                                isSelected: selectedModule == module
                            ) {
                                selectedModule = module
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Cleanup")
            .navigationDestination(for: CleanupModule.self) { module in
                moduleDetailView(for: module)
            }
        }
    }
    
    @ViewBuilder
    private func moduleDetailView(for module: CleanupModule) -> some View {
        switch module {
        case .duplicates:
            DuplicatesView(appState: appState)
        case .screenshots:
            ScreenshotsView(appState: appState)
        case .largeVideos:
            LargeVideosView(appState: appState)
        case .untagged:
            UntaggedView(appState: appState)
        }
    }
}

// MARK: - Storage Stats Card

private struct StorageStatsCard: View {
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

private struct StatIndicator: View {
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

private struct CleanupModuleCard: View {
    let module: CleanupView.CleanupModule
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

// MARK: - Duplicates View

private struct DuplicateFullScreenSelection: Identifiable {
    let asset: IndexedAsset
    let group: [IndexedAsset]
    
    var id: Int64 { asset.id ?? 0 }
}

struct DuplicatesView: View {
    @Bindable var appState: AppState
    @State private var duplicateGroups: [[IndexedAsset]] = []
    @State private var isLoading = true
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
                    
                    SimilarityThresholdControl(value: $appState.duplicateSimilarityThreshold)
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
                if isGeneratingHashes {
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
        .onChange(of: appState.duplicateSimilarityThreshold) {
            Task { await scan() }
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
    
    private func scan() async {
        isLoading = true
        
        // First generate hashes if needed
        isGeneratingHashes = true
        try? await appState.indexingService.generateHashes(limit: 500)
        isGeneratingHashes = false
        
        // Then find duplicates
        do {
            duplicateGroups = try appState.database.fetchPotentialDuplicates(similarityThreshold: Int(appState.duplicateSimilarityThreshold))
        } catch {
            print("Error fetching duplicates: \(error)")
        }
        
        isLoading = false
    }
}

private struct SimilarityThresholdControl: View {
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Similarity Threshold")
                Spacer()
                Text("\(Int(value))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Slider(value: $value, in: 0...16, step: 1)

            Text("Lower values find near-identical images. Higher values include more loosely similar photos.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Similarity threshold")
        .accessibilityValue("\(Int(value))")
    }
}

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
                                isSelected: selectedForDeletion.contains(asset.id ?? 0),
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
            screenshots = try appState.database.fetchAssets(ofType: .screenshot)
        } catch {
            print("Error loading screenshots: \(error)")
        }
        isLoading = false
    }
    
    private func deleteSelected() {
        let identifiers = screenshots
            .filter { selectedForDeletion.contains($0.id ?? 0) }
            .map { $0.localIdentifier }
        
        let fetchResult = appState.photoLibrary.fetchAssets(identifiers: identifiers)
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        
        Task {
            try? await appState.photoLibrary.deleteAssets(assets)
            await appState.syncDeletions()
            await loadScreenshots()
            selectedForDeletion.removeAll()
        }
    }
}

private struct ScreenshotGridItem: View {
    let asset: IndexedAsset
    let isSelected: Bool
    let photoLibrary: PhotoLibraryService
    let onTap: () -> Void
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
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
        .onTapGesture(perform: onTap)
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

// MARK: - Large Videos View

private struct LargeVideoSelection: Identifiable {
    let video: PHAsset
    var id: String { video.localIdentifier }
}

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
        .alert("Delete Selected Videos?", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete \(selectedForDeletion.count) Videos", role: .destructive) {
                deleteSelectedVideos()
            }
        } message: {
            Text("Selected videos will be moved to Recently Deleted. This action cannot be undone.")
        }
        .fullScreenCover(item: $fullScreenVideo) { selection in
            LargeVideoPlayerView(
                video: selection.video,
                photoLibrary: appState.photoLibrary,
                onDismiss: { fullScreenVideo = nil }
            )
        }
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
        let identifiers = Array(selectedForDeletion)
        let fetchResult = appState.photoLibrary.fetchAssets(identifiers: identifiers)
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        
        Task {
            try? await appState.photoLibrary.deleteAssets(assets)
            await appState.syncDeletions()
            selectedForDeletion.removeAll()
            await loadVideos()
        }
    }
    
    private func loadVideos() async {
        videos = appState.photoLibrary.fetchLargeVideos(overMB: 100)
        isLoading = false
    }
}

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

// MARK: - Large Video Player View

private struct LargeVideoPlayerView: View {
    let video: PHAsset
    let photoLibrary: PhotoLibraryService
    let onDismiss: () -> Void
    
    @State private var player: AVPlayer?
    @State private var isLoading = true
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else if let player {
                    VideoPlayerView(player: player)
                        .ignoresSafeArea()
                }
            }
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
            }
        }
        .task {
            await loadVideo()
        }
        .onDisappear {
            player?.pause()
        }
    }
    
    private func loadVideo() async {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        
        await withCheckedContinuation { continuation in
            PHImageManager.default().requestPlayerItem(forVideo: video, options: options) { playerItem, _ in
                Task { @MainActor in
                    if let playerItem {
                        self.player = AVPlayer(playerItem: playerItem)
                        self.player?.play()
                    }
                    self.isLoading = false
                    continuation.resume()
                }
            }
        }
    }
}

private struct VideoPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer
    
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = true
        return controller
    }
    
    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        uiViewController.player = player
    }
}

// MARK: - Untagged View

struct UntaggedView: View {
    @Bindable var appState: AppState
    @State private var untaggedAssets: [IndexedAsset] = []
    @State private var isLoading = true
    
    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 150), spacing: 2)
    ]
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading...")
            } else if untaggedAssets.isEmpty {
                ContentUnavailableView(
                    "All Tagged!",
                    systemImage: "checkmark.circle",
                    description: Text("All your photos have been tagged")
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 2) {
                        ForEach(untaggedAssets) { asset in
                            PhotoGridItem(
                                asset: asset,
                                isSelected: appState.selectedAssetIds.contains(asset.id ?? 0),
                                isSelectionMode: appState.isInSelectionMode,
                                photoLibrary: appState.photoLibrary
                            )
                            .onTapGesture {
                                if appState.isInSelectionMode {
                                    if let id = asset.id {
                                        appState.toggleSelection(for: id)
                                    }
                                }
                            }
                            .onLongPressGesture {
                                if !appState.isInSelectionMode {
                                    appState.enterSelectionMode()
                                }
                                if let id = asset.id {
                                    appState.toggleSelection(for: id)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Untagged (\(untaggedAssets.count))")
        .toolbar {
            if !untaggedAssets.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(appState.isInSelectionMode ? "Done" : "Select") {
                        if appState.isInSelectionMode {
                            appState.exitSelectionMode()
                        } else {
                            appState.enterSelectionMode()
                        }
                    }
                }
            }
        }
        .task {
            await loadUntagged()
        }
    }
    
    private func loadUntagged() async {
        do {
            untaggedAssets = try appState.database.fetchUntaggedAssets()
        } catch {
            print("Error loading untagged: \(error)")
        }
        isLoading = false
    }
}

#Preview {
    CleanupView(appState: try! AppState())
}
