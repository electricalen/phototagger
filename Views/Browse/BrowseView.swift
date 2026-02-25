//
//  BrowseView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// Browse view for searching photos by description and tags
/// Features instant FTS5-powered search with near-zero latency
/// Use #tagname to filter by tags, free text searches descriptions
struct BrowseView: View {
    @Bindable var appState: AppState
    
    @State private var searchText = ""
    @State private var assets: [IndexedAsset] = []
    @State private var taggedAssetIds: Set<Int64> = []
    @State private var selectedAsset: IndexedAsset?
    @State private var showingTagSheet = false
    @State private var showingAllTags = false
    @State private var matchingTags: [Tag] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var hasSearched = false
    
    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 150), spacing: 2)
    ]
    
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
                        hasSearched = false
                    }
                )
                .onChange(of: searchText) { _, newValue in
                    performInstantSearch(query: newValue)
                }
                
                // Tag suggestions when typing #tags
                if !matchingTags.isEmpty {
                    BrowseTagAutocompleteSuggestions(
                        tags: matchingTags,
                        onTagSelected: { tag in
                            insertTagIntoSearch(tag)
                        }
                    )
                }
                
                // Results
                ZStack {
                    if !hasSearched && searchText.isEmpty {
                        BrowseUnifiedPromptView(
                            taggedAssets: appState.statistics.taggedAssets,
                            tagCount: appState.tags.count,
                            topTags: appState.topTags,
                            onTagSelected: { tag in
                                searchText = "#\(tag.name) "
                            }
                        )
                    } else if hasSearched && assets.isEmpty {
                        BrowseNoResultsView {
                            searchText = ""
                            assets = []
                            hasSearched = false
                        }
                    } else {
                        resultsGrid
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
            .task {
                await appState.refreshTags()
            }
        }
    }
    
    // MARK: - Results Grid
    
    private var resultsGrid: some View {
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
                    
                    if !appState.isInSelectionMode {
                        Button {
                            appState.enterSelectionMode()
                        } label: {
                            Image(systemName: "checkmark.circle")
                                .foregroundStyle(.blue)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(assets) { asset in
                        PhotoGridItem(
                            asset: asset,
                            isSelected: appState.selectedAssetIds.contains(asset.id ?? 0),
                            isSelectionMode: appState.isInSelectionMode,
                            photoLibrary: appState.photoLibrary,
                            isTagged: taggedAssetIds.contains(asset.id ?? -1),
                            deEmphasizeTagged: false
                        )
                        .onTapGesture {
                            handleTap(on: asset)
                        }
                        .onLongPressGesture {
                            handleLongPress(on: asset)
                        }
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
                Label("All Tags", systemImage: "tag")
            }
        }
        
        ToolbarItem(placement: .topBarTrailing) {
            if appState.isInSelectionMode {
                Button("Select All") {
                    appState.selectAll(assets.compactMap { $0.id })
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
        guard !trimmed.isEmpty else {
            assets = []
            matchingTags = []
            hasSearched = false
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
                hasSearched = true
                
                // Get tagged status for display
                let assetIds = assets.compactMap { $0.id }
                if !assetIds.isEmpty {
                    let counts = try appState.database.fetchTagCounts(for: assetIds)
                    taggedAssetIds = Set(counts.filter { $0.value > 0 }.keys)
                } else {
                    taggedAssetIds = []
                }
            } catch {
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
}

#Preview {
    BrowseView(appState: try! AppState())
}
