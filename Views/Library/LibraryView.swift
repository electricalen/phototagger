//
//  LibraryView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// The main library view showing all indexed photos
struct LibraryView: View {
    @Bindable var appState: AppState
    @State private var assets: [IndexedAsset] = []
    @State private var isLoading = true
    @State private var showingSearch = false
    @State private var showingFilters = false
    @State private var selectedAsset: IndexedAsset?
    @State private var showingTagSheet = false
    @State private var permissionIssue: PhotoPermissionIssue?
    
    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 150), spacing: 2)
    ]
    
    var body: some View {
        NavigationStack {
            ZStack {
                if isLoading {
                    LoadingView(
                        isIndexing: appState.isIndexing,
                        progress: appState.indexingProgress
                    )
                } else if assets.isEmpty {
                    EmptyLibraryView(onRefresh: refresh)
                } else {
                    photoGrid
                }
            }
            .navigationTitle("Library")
            .toolbar {
                toolbarContent
            }
            .searchable(text: $appState.searchQuery, isPresented: $showingSearch)
            .onChange(of: appState.searchQuery) {
                Task { await performSearch() }
            }
            .sheet(isPresented: $showingFilters) {
                FilterSheet(appState: appState, onApply: {
                    Task { await performSearch() }
                })
            }
            .sheet(item: $selectedAsset) { asset in
                PhotoDetailView(asset: asset, appState: appState)
            }
            .sheet(isPresented: $showingTagSheet) {
                QuickTagSheet(appState: appState, onDone: {
                    showingTagSheet = false
                    appState.exitSelectionMode()
                })
            }
            .task {
                checkPermissionsAndLoad()
            }
            .refreshable {
                await refresh()
            }
            .photoPermissionAlert(issue: $permissionIssue)
        }
    }
    
    private func checkPermissionsAndLoad() {
        if let issue = appState.checkPhotoPermission() {
            permissionIssue = issue
        } else {
            Task {
                await loadAssets()
            }
        }
    }
    
    // MARK: - Photo Grid
    
    private var photoGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(assets) { asset in
                    PhotoGridItem(
                        asset: asset,
                        isSelected: asset.id.map { appState.selectedAssetIds.contains($0) } ?? false,
                        isSelectionMode: appState.isInSelectionMode,
                        photoLibrary: appState.photoLibrary
                    )
                    .onTapGesture {
                        handleTap(on: asset)
                    }
                    .onLongPressGesture {
                        handleLongPress(on: asset)
                    }
                }
            }
            
            // Stats footer
            if !assets.isEmpty {
                statsFooter
            }
        }
        .overlay(alignment: .bottom) {
            if appState.isInSelectionMode {
                selectionToolbar
            }
        }
    }
    
    private var statsFooter: some View {
        VStack(spacing: 4) {
            Text("\(assets.count) Photos")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            if !appState.selectedTagFilters.isEmpty || !appState.selectedTypeFilters.isEmpty {
                Button("Clear Filters") {
                    appState.clearSearch()
                    Task { await loadAssets() }
                }
                .font(.caption)
            }
        }
        .padding()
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
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Button {
                    showingFilters = true
                } label: {
                    Label("Filters", systemImage: "line.3.horizontal.decrease.circle")
                }
                
                Divider()
                
                ForEach(AssetType.allCases) { type in
                    Button {
                        toggleTypeFilter(type)
                    } label: {
                        HStack {
                            Label(type.displayName, systemImage: type.icon)
                            if appState.selectedTypeFilters.contains(type) {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: appState.selectedTypeFilters.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
            }
        }
        
        ToolbarItem(placement: .topBarTrailing) {
            if appState.isInSelectionMode {
                Button("Select All") {
                    appState.selectAll(assets.compactMap { $0.id })
                }
            } else {
                Button {
                    appState.enterSelectionMode()
                } label: {
                    Image(systemName: "checkmark.circle")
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
    
    private func toggleTypeFilter(_ type: AssetType) {
        if appState.selectedTypeFilters.contains(type) {
            appState.selectedTypeFilters.remove(type)
        } else {
            appState.selectedTypeFilters.insert(type)
        }
        Task { await performSearch() }
    }
    
    private func loadAssets() async {
        isLoading = true
        do {
            assets = try appState.database.fetchAllAssets()
        } catch {
            print("Error loading assets: \(error)")
        }
        isLoading = false
    }
    
    private func performSearch() async {
        isLoading = true
        do {
            if appState.searchQuery.isEmpty && appState.selectedTagFilters.isEmpty && appState.selectedTypeFilters.isEmpty {
                assets = try appState.database.fetchAllAssets()
            } else {
                assets = try await appState.searchAssets()
            }
        } catch {
            print("Error searching: \(error)")
        }
        isLoading = false
    }
    
    private func refresh() async {
        await appState.startIndexing()
        await loadAssets()
    }
}

// MARK: - Loading View

private struct LoadingView: View {
    let isIndexing: Bool
    let progress: (processed: Int, total: Int)
    
    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            
            if isIndexing && progress.total > 0 {
                VStack(spacing: 8) {
                    Text("Indexing photos...")
                        .font(.headline)
                    
                    ProgressView(value: Double(progress.processed), total: Double(progress.total))
                        .frame(width: 200)
                    
                    Text("\(progress.processed) of \(progress.total)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Loading...")
                    .font(.headline)
            }
        }
    }
}

// MARK: - Empty Library View

private struct EmptyLibraryView: View {
    let onRefresh: () async -> Void
    
    var body: some View {
        ContentUnavailableView {
            Label("No Photos Yet", systemImage: "photo.on.rectangle.angled")
        } description: {
            Text("Your indexed photos will appear here. Pull down to refresh.")
        } actions: {
            Button("Refresh") {
                Task { await onRefresh() }
            }
            .buttonStyle(.bordered)
        }
    }
}

#Preview {
    LibraryView(appState: try! AppState())
}
