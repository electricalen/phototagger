//
//  BrowseView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// Browse view for searching and viewing tagged photos
/// Features instant tag-based search as you type
struct BrowseView: View {
    @Bindable var appState: AppState
    
    @State private var searchText = ""
    @State private var assets: [IndexedAsset] = []
    @State private var taggedAssetIds: Set<Int64> = []
    @State private var isLoading = false
    @State private var selectedAsset: IndexedAsset?
    @State private var showingTagSheet = false
    @State private var showingAllTags = false
    @State private var matchingTags: [Tag] = []
    @State private var selectedTags: [Tag] = []
    @State private var searchTask: Task<Void, Never>?
    
    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 150), spacing: 2)
    ]
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Tag search input
                BrowseTagSearchBar(
                    searchText: $searchText,
                    onSubmit: {
                        if let firstTag = matchingTags.first {
                            addTag(firstTag)
                        }
                    },
                    onClear: {
                        searchText = ""
                        matchingTags = []
                    }
                )
                .onChange(of: searchText) { _, newValue in
                    searchTagsInstant(query: newValue)
                }
                
                // Selected tags chips
                if !selectedTags.isEmpty {
                    BrowseSelectedTagsBar(
                        selectedTags: selectedTags,
                        onRemoveTag: { removeTag($0) },
                        onClearAll: {
                            selectedTags.removeAll()
                            assets = []
                        }
                    )
                }
                
                // Tag suggestions (when typing or showing top tags)
                if shouldShowTagSuggestions {
                    BrowseTagSuggestions(
                        tags: suggestionTags,
                        excludedTags: selectedTags,
                        onTagSelected: { addTag($0) }
                    )
                }
                
                // Results
                ZStack {
                    if isLoading {
                        ProgressView()
                            .scaleEffect(1.2)
                    } else if selectedTags.isEmpty {
                        BrowsePromptView(
                            taggedAssets: appState.statistics.taggedAssets,
                            tagCount: appState.tags.count
                        )
                    } else if assets.isEmpty {
                        BrowseNoResultsView {
                            selectedTags.removeAll()
                            assets = []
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
                    Task { await performSearch() }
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
                // Results count
                HStack {
                    Text("\(assets.count) photos")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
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
    
    // MARK: - Computed Properties
    
    private var shouldShowTagSuggestions: Bool {
        !suggestionTags.isEmpty
    }

    private var suggestionTags: [Tag] {
        searchText.isEmpty ? appState.topTags : matchingTags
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
    
    /// Instant tag search as user types (debounced)
    private func searchTagsInstant(query: String) {
        searchTask?.cancel()
        
        guard !query.isEmpty else {
            matchingTags = []
            return
        }
        
        searchTask = Task {
            // Small delay for debouncing rapid typing
            try? await Task.sleep(for: .milliseconds(50))
            
            guard !Task.isCancelled else { return }
            
            do {
                matchingTags = try appState.database.searchTagsByName(query)
            } catch {
                print("Error searching tags: \(error)")
            }
        }
    }
    
    private func addTag(_ tag: Tag) {
        guard !selectedTags.contains(tag) else { return }
        
        selectedTags.append(tag)
        searchText = ""
        matchingTags = []
        
        Task {
            await performSearch()
        }
    }
    
    private func removeTag(_ tag: Tag) {
        selectedTags.removeAll { $0.id == tag.id }
        
        if selectedTags.isEmpty {
            assets = []
        } else {
            Task {
                await performSearch()
            }
        }
    }
    
    private func performSearch() async {
        guard !selectedTags.isEmpty else {
            assets = []
            return
        }
        
        isLoading = true
        
        do {
            let tagNames = selectedTags.map { $0.name }
            assets = try appState.database.searchAssetsByTagNames(tagNames)
            
            // Get tagged status
            let assetIds = assets.compactMap { $0.id }
            if !assetIds.isEmpty {
                let counts = try appState.database.fetchTagCounts(for: assetIds)
                taggedAssetIds = Set(counts.filter { $0.value > 0 }.keys)
            }
        } catch {
            print("Error searching: \(error)")
        }
        
        isLoading = false
    }
}

#Preview {
    BrowseView(appState: try! AppState())
}
