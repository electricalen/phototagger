//
//  BrowseView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

// Free function outside any @MainActor context so the closure passed to
// performChanges is not implicitly @MainActor-isolated.
private func deleteAssetsFromPhotoLibrary(
    identifiers: [String],
    completion: @escaping @Sendable (Bool, (any Error)?) -> Void
) {
    let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
    guard fetchResult.count > 0 else {
        completion(false, nil)
        return
    }
    PHPhotoLibrary.shared().performChanges({
        PHAssetChangeRequest.deleteAssets(fetchResult)
    }, completionHandler: completion)
}

/// Browse view for searching photos by description and tags
/// Features instant FTS5-powered search with near-zero latency
/// Use #tagname to filter by tags, free text searches descriptions
struct BrowseView: View {
    @Bindable var appState: AppState
    
    @State private var searchText = ""
    @State private var assets: [IndexedAsset] = []
    @State private var assetTagsMap: [Int64: [Tag]] = [:]
    @State private var selectedAsset: IndexedAsset?
    @State private var showingTagSheet = false
    @State private var showingAllTags = false
    @State private var matchingTags: [Tag] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var isSearching = false  // True while user is actively typing
    @State private var searchCommitted = false  // True after user commits search (e.g., presses return or stops typing)
    @State private var showingDeleteConfirmation = false
    @State private var permissionIssue: PhotoPermissionIssue?
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Unified search bar
                BrowseUnifiedSearchBar(
                    searchText: $searchText,
                    onClear: {
                        searchText = ""
                        assets = []
                        matchingTags = []
                        isSearching = false
                        searchCommitted = false
                    },
                    onCommit: {
                        // User pressed return - commit the search
                        searchCommitted = true
                        isSearching = false
                        AnalyticsService.trackSearchPerformed(resultCount: assets.count)
                    }
                )
                .onChange(of: searchText) { _, newValue in
                    isSearching = true
                    searchCommitted = false
                    performInstantSearch(query: newValue)
                }
                
                // Tag suggestions when typing # or matching tags
                if shouldShowTagSuggestions {
                    BrowseTagAutocompleteSuggestions(
                        tags: tagsToSuggest,
                        onTagSelected: { tag in
                            insertTagIntoSearch(tag)
                        }
                    )
                }
                
                // Results
                ZStack {
                    if searchText.isEmpty {
                        BrowseUnifiedPromptView(
                            taggedAssets: appState.statistics.taggedAssets,
                            tagCount: appState.tags.count,
                            topTags: appState.topTags,
                            onTagSelected: { tag in
                                searchText = "#\(tag.name) "
                            }
                        )
                    } else if isSearching && !searchCommitted && !assets.isEmpty {
                        // Show live results while typing
                        liveResultsList
                    } else if searchCommitted && assets.isEmpty {
                        BrowseNoResultsView {
                            searchText = ""
                            assets = []
                            isSearching = false
                            searchCommitted = false
                        }
                    } else if searchCommitted {
                        // Show full results after search is committed
                        resultsRows
                    } else if assets.isEmpty && !searchText.isEmpty {
                        // Still searching but no results yet
                        ContentUnavailableView {
                            Label("No Matches", systemImage: "magnifyingglass")
                        } description: {
                            Text("Keep typing or try different search terms")
                        }
                    } else {
                        // Default: show live results as rows
                        liveResultsList
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .navigationTitle("Browse")
            .toolbar {
                toolbarContent
            }
            .sheet(item: $selectedAsset) { asset in
                PhotoDetailView(asset: asset, appState: appState)
            }
            .sheet(isPresented: $showingTagSheet) {
                QuickTagSheet(appState: appState, onDone: {
                    showingTagSheet = false
                    appState.exitSelectionMode()
                    performInstantSearch(query: searchText)
                })
            }
            .sheet(isPresented: $showingAllTags) {
                NavigationStack {
                    TagsView(appState: appState)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Done") {
                                    showingAllTags = false
                                }
                            }
                        }
                }
            }
            .alert("Delete Photos", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    deleteSelectedPhotos()
                }
            } message: {
                Text("Are you sure you want to delete \(appState.selectedAssetIds.count) photo\(appState.selectedAssetIds.count == 1 ? "" : "s")? This will move them to Recently Deleted in Photos.")
            }
            .task {
                checkPermissionsAndLoad()
            }
            .photoPermissionAlert(issue: $permissionIssue)
            .trackScreen("BrowseView")
        }
    }
    
    private func checkPermissionsAndLoad() {
        if let issue = appState.checkPhotoPermission() {
            permissionIssue = issue
        } else {
            Task {
                await appState.refreshTags()
            }
        }
    }
    
    // MARK: - Computed Properties
    
    /// Determine if we should show tag suggestions
    private var shouldShowTagSuggestions: Bool {
        // Show when typing just "#" or when there are matching tags
        let trimmed = searchText.trimmingCharacters(in: .whitespaces)
        if trimmed == "#" {
            return true
        }
        return !matchingTags.isEmpty
    }
    
    /// Tags to suggest - pinned/top when just "#", matching tags otherwise
    private var tagsToSuggest: [Tag] {
        let trimmed = searchText.trimmingCharacters(in: .whitespaces)
        if trimmed == "#" {
            // Show pinned tags first, then top tags
            let pinned = appState.pinnedTags
            let top = appState.topTags.filter { tag in
                !pinned.contains { $0.id == tag.id }
            }
            return Array((pinned + top).prefix(10))
        }
        return matchingTags
    }
    
    /// Get the search term to highlight in results
    private var highlightTerm: String {
        let parsed = appState.database.parseSearchQuery(searchText)
        return parsed.descriptionTerms
    }
    
    // MARK: - Live Results List (while typing)
    
    private var liveResultsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(assets.prefix(20)) { asset in
                    BrowseAssetRow(
                        asset: asset,
                        tags: asset.id.flatMap { assetTagsMap[$0] } ?? [],
                        highlightText: highlightTerm,
                        photoLibrary: appState.photoLibrary,
                        isSelected: asset.id.map { appState.selectedAssetIds.contains($0) } ?? false,
                        isSelectionMode: appState.isInSelectionMode
                    )
                    .onTapGesture {
                        handleTap(on: asset)
                    }
                    
                    Divider()
                        .padding(.leading, 76)
                }
                
                if assets.count > 20 {
                    Text("Press return to see all \(assets.count) results")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding()
                }
            }
        }
    }
    
    // MARK: - Results Rows (after search committed)
    
    private var resultsRows: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                // Results count and parsed query info
                HStack {
                    let parsed = appState.database.parseSearchQuery(searchText)
                    if !parsed.tags.isEmpty || !parsed.descriptionTerms.isEmpty {
                        HStack(spacing: 4) {
                            Text("\(assets.count) photos")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            
                            if !parsed.tags.isEmpty {
                                Text("•")
                                    .foregroundStyle(.tertiary)
                                ForEach(parsed.tags, id: \.self) { tagName in
                                    Text("#\(tagName)")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.blue)
                                }
                            }
                            
                            if !parsed.descriptionTerms.isEmpty {
                                Text("•")
                                    .foregroundStyle(.tertiary)
                                Text("\"\(parsed.descriptionTerms)\"")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        Text("\(assets.count) photos")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 8)
                
                LazyVStack(spacing: 0) {
                    ForEach(assets) { asset in
                        BrowseAssetRow(
                            asset: asset,
                            tags: asset.id.flatMap { assetTagsMap[$0] } ?? [],
                            highlightText: highlightTerm,
                            photoLibrary: appState.photoLibrary,
                            isSelected: asset.id.map { appState.selectedAssetIds.contains($0) } ?? false,
                            isSelectionMode: appState.isInSelectionMode
                        )
                        .onTapGesture {
                            handleTap(on: asset)
                        }
                        .onLongPressGesture {
                            handleLongPress(on: asset)
                        }
                        
                        Divider()
                            .padding(.leading, 76)
                    }
                }
            }
            .padding(.bottom, appState.isInSelectionMode ? 80 : 0)
        }
        .overlay(alignment: .bottom) {
            if appState.isInSelectionMode {
                BrowseSelectionToolbar(
                    selectedCount: appState.selectedAssetIds.count,
                    onTag: { showingTagSheet = true },
                    onDelete: {
                        showingDeleteConfirmation = true
                    },
                    onCancel: { appState.exitSelectionMode() }
                )
            }
        }
    }
    
    // MARK: - Toolbar
    
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                showingAllTags = true
            } label: {
                Text("Edit Tags")
            }
        }
        
        ToolbarItem(placement: .topBarTrailing) {
            if appState.isInSelectionMode {
                Button("Select All") {
                    appState.selectAll(assets.compactMap { $0.id })
                }
            } else if searchCommitted && !assets.isEmpty {
                Button("Select") {
                    appState.enterSelectionMode()
                }
            }
        }
    }
    
    // MARK: - Actions
    
    private func handleTap(on asset: IndexedAsset) {
        if appState.isInSelectionMode {
            if let id = asset.id {
                appState.toggleSelection(for: id)
            }
        } else {
            selectedAsset = asset
        }
    }
    
    private func handleLongPress(on asset: IndexedAsset) {
        if !appState.isInSelectionMode {
            appState.enterSelectionMode()
        }
        if let id = asset.id {
            appState.toggleSelection(for: id)
        }
    }
    
    /// Instant search with minimal debounce for high performance
    private func performInstantSearch(query: String) {
        searchTask?.cancel()
        
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        
        // Handle empty search
        guard !trimmed.isEmpty else {
            assets = []
            matchingTags = []
            assetTagsMap = [:]
            isSearching = false
            return
        }
        
        // Handle just "#" - show tag suggestions but no asset search
        if trimmed == "#" {
            assets = []
            matchingTags = []
            return
        }
        
        searchTask = Task {
            // Minimal debounce (30ms) for very fast typing without lag
            try? await Task.sleep(for: .milliseconds(30))
            
            guard !Task.isCancelled else { return }
            
            do {
                let result = try appState.database.instantSearch(trimmed, limit: 200)
                
                guard !Task.isCancelled else { return }
                
                assets = result.assets
                matchingTags = result.matchingTags
                
                // Fetch tags for each asset to display in rows
                var tagsMap: [Int64: [Tag]] = [:]
                for asset in assets.prefix(50) {  // Limit tag fetching for performance
                    guard let assetId = asset.id else { continue }
                    let assetTags = try appState.database.fetchTags(for: assetId)
                    tagsMap[assetId] = assetTags
                }
                assetTagsMap = tagsMap
            } catch {
                CrashlyticsService.recordError(error, context: "instant_search")
                print("Error in instant search: \(error)")
            }
        }
    }
    
    /// Insert a selected tag into the search text
    private func insertTagIntoSearch(_ tag: Tag) {
        let parsed = appState.database.parseSearchQuery(searchText)
        
        // Replace the last incomplete tag with the full tag
        var newTags = parsed.tags.dropLast()
        newTags.append(tag.name)
        
        // Rebuild search text
        var newSearchText = newTags.map { "#\($0)" }.joined(separator: " ")
        if !parsed.descriptionTerms.isEmpty {
            newSearchText += " \(parsed.descriptionTerms)"
        }
        newSearchText += " "
        
        searchText = newSearchText
        matchingTags = []
    }
    
    /// Delete selected photos
    private func deleteSelectedPhotos() {
        AnalyticsService.trackPhotosDeleted(context: "browse", count: appState.selectedAssetIds.count)
        CrashlyticsService.logAction("browse_delete_photos", parameters: [
            "count": "\(appState.selectedAssetIds.count)"
        ])
        let selectedIds = appState.selectedAssetIds
        let selectedAssets = assets.filter { asset in
            guard let id = asset.id else { return false }
            return selectedIds.contains(id)
        }

        let localIdentifiers = selectedAssets.map { $0.localIdentifier }
        deleteAssetsFromPhotoLibrary(identifiers: localIdentifiers) { success, error in
            Task { @MainActor in
                if success {
                    assets.removeAll { asset in
                        guard let id = asset.id else { return false }
                        return selectedIds.contains(id)
                    }
                    appState.exitSelectionMode()
                } else if let error {
                    CrashlyticsService.recordError(error, context: "browse_delete_photos")
                    print("Error deleting photos: \(error)")
                }
            }
        }
    }
}

#Preview {
    BrowseView(appState: try! AppState())
}
