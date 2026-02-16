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
                tagSearchBar
                
                if searchText.isEmpty && selectedTags.isEmpty && !appState.topTags.isEmpty {
                    topTagHints
                }

                // Selected tags chips
                if !selectedTags.isEmpty {
                    selectedTagsBar
                }
                
                // Tag suggestions (when typing)
                if !searchText.isEmpty && !matchingTags.isEmpty {
                    tagSuggestions
                }
                
                // Results
                ZStack {
                    if isLoading {
                        ProgressView()
                            .scaleEffect(1.2)
                    } else if selectedTags.isEmpty {
                        browsePrompt
                    } else if assets.isEmpty {
                        noResultsView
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
            .task {
                await appState.refreshTags()
            }
        }
    }
    
    // MARK: - Tag Search Bar
    
    private var tagSearchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            
            TextField("Search by tag name...", text: $searchText)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onChange(of: searchText) { _, newValue in
                    searchTagsInstant(query: newValue)
                }
                .onSubmit {
                    // Add first matching tag on submit
                    if let firstTag = matchingTags.first {
                        addTag(firstTag)
                    }
                }
            
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    matchingTags = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    // MARK: - Selected Tags Bar
    
    private var selectedTagsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(selectedTags) { tag in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: tag.colorHex))
                            .frame(width: 8, height: 8)
                        
                        Text(tag.name)
                            .font(.subheadline.weight(.medium))
                        
                        Button {
                            removeTag(tag)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(hex: tag.colorHex).opacity(0.15))
                    .foregroundStyle(Color(hex: tag.colorHex))
                    .clipShape(Capsule())
                }
                
                if selectedTags.count > 1 {
                    Button {
                        selectedTags.removeAll()
                        assets = []
                    } label: {
                        Text("Clear All")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }
    
    // MARK: - Tag Suggestions
    
    private var tagSuggestions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(matchingTags.filter { tag in !selectedTags.contains(tag) }.prefix(8)) { tag in
                    Button {
                        addTag(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: tag.colorHex))
                                .frame(width: 8, height: 8)
                            
                            Text(tag.name)
                                .font(.subheadline)
                            
                            if tag.isPinned {
                                Image(systemName: "star.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.tertiarySystemFill))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(.secondarySystemBackground))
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
                selectionToolbar
            }
        }
    }
    
    // MARK: - Selection Toolbar
    
    private var selectionToolbar: some View {
        HStack(spacing: 24) {
            Button {
                showingTagSheet = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "tag")
                        .font(.title2)
                    Text("Tag")
                        .font(.caption)
                }
            }
            .disabled(appState.selectedAssetIds.isEmpty)
            
            Spacer()
            
            Text("\(appState.selectedAssetIds.count) selected")
                .font(.headline)
            
            Spacer()
            
            Button {
                appState.exitSelectionMode()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "xmark.circle")
                        .font(.title2)
                    Text("Cancel")
                        .font(.caption)
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
    }
    
    // MARK: - Toolbar
    
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if appState.isInSelectionMode {
                Button("Select All") {
                    appState.selectAll(assets.compactMap { $0.id })
                }
            }
        }
    }
    
    // MARK: - State Views
    
    private var browsePrompt: some View {
        VStack(spacing: 20) {
            Image(systemName: "tag.circle")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            
            VStack(spacing: 8) {
                Text("Search by Tags")
                    .font(.title2.weight(.semibold))
                
                Text("Type tag names above to find your photos")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            // Quick access to pinned tags
            if !appState.topTags.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Top Tags")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    
                    FlowLayout(spacing: 8) {
                        ForEach(appState.topTags.prefix(10)) { tag in
                            Button {
                                addTag(tag)
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(Color(hex: tag.colorHex))
                                        .frame(width: 8, height: 8)
                                    
                                    Text(tag.name)
                                        .font(.subheadline)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(.tertiarySystemFill))
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 32)
            }
            
            // Stats
            VStack(spacing: 4) {
                Text("\(appState.statistics.taggedAssets) tagged photos")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Text("\(appState.tags.count) tags available")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.top, 8)
        }
        .padding()
    }

    private var topTagHints: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Top Tags")
                .font(.caption)
                .foregroundStyle(.secondary)

            FlowLayout(spacing: 8) {
                ForEach(appState.topTags.prefix(8)) { tag in
                    Button {
                        addTag(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: tag.colorHex))
                                .frame(width: 8, height: 8)
                            
                            Text(tag.name)
                                .font(.subheadline)
                            
                            if tag.isPinned {
                                Image(systemName: "star.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.tertiarySystemFill))
                        .clipShape(.capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    private var noResultsView: some View {
        ContentUnavailableView {
            Label("No Photos Found", systemImage: "photo.on.rectangle.angled")
        } description: {
            Text("No photos match the selected tags")
        } actions: {
            Button("Clear Tags") {
                selectedTags.removeAll()
                assets = []
            }
            .buttonStyle(.bordered)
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
