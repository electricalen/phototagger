//
//  InboxView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// The inbox view focused on tagging untagged photos
/// De-emphasizes already tagged photos and provides quick tagging workflow
struct InboxView: View {
    @Bindable var appState: AppState

    private enum InboxRoute: Hashable {
        case sprint
    }

    @State private var assets: [IndexedAsset] = []
    @State private var taggedAssetIds: Set<Int64> = []
    @State private var outtakeAssetIds: Set<Int64> = []
    @State private var isLoading = true
    @State private var selectedAsset: IndexedAsset?
    @State private var showingTagSheet = false
    @State private var showTaggedPhotos = false
    @State private var navigationPath: [InboxRoute] = []
    
    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 150), spacing: 2)
    ]
    
    private var untaggedAssets: [IndexedAsset] {
        assets.filter { asset in
            guard let id = asset.id else { return true }
            return !taggedAssetIds.contains(id) && !outtakeAssetIds.contains(id)
        }
    }

    private var taggedAssets: [IndexedAsset] {
        assets.filter { asset in
            guard let id = asset.id else { return false }
            return taggedAssetIds.contains(id) && !outtakeAssetIds.contains(id)
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                if isLoading {
                    loadingView
                } else if assets.isEmpty {
                    emptyLibraryView
                } else if untaggedAssets.isEmpty {
                    allDoneView
                } else {
                    inboxContent
                }
            }
            .navigationTitle("Inbox")
            .toolbar {
                toolbarContent
            }
            .navigationDestination(for: InboxRoute.self) { route in
                switch route {
                case .sprint:
                    InboxSprintView(appState: appState)
                }
            }
            .sheet(item: $selectedAsset) { asset in
                PhotoDetailView(asset: asset, appState: appState)
            }
            .sheet(isPresented: $showingTagSheet) {
                QuickTagSheet(appState: appState, onDone: {
                    showingTagSheet = false
                    appState.exitSelectionMode()
                    Task { await loadAssets() }
                })
            }
            .onChange(of: navigationPath) { _, newValue in
                if newValue.isEmpty {
                    Task { await loadAssets() }
                }
            }
            .task {
                await loadAssets()
            }
            .refreshable {
                await refresh()
            }
        }
    }
    
    // MARK: - Inbox Content
    
    private var inboxContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Inbox header with count
                inboxHeader

                InboxSprintCallout(remainingCount: untaggedAssets.count) {
                    navigationPath.append(.sprint)
                }

                // Photo grid showing untagged first
                LazyVGrid(columns: columns, spacing: 2) {
                    // Untagged photos (prominent)
                    ForEach(untaggedAssets) { asset in
                        PhotoGridItem(
                            asset: asset,
                            isSelected: appState.selectedAssetIds.contains(asset.id ?? 0),
                            isSelectionMode: appState.isInSelectionMode,
                            photoLibrary: appState.photoLibrary,
                            isTagged: false,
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
                
                // Show tagged photos section (collapsed by default)
                if !taggedAssets.isEmpty {
                    taggedPhotosSection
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
    
    // MARK: - Inbox Header
    
    private var inboxHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(untaggedAssets.count)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                
                Text("photos to tag")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            // Quick select all untagged
            if !untaggedAssets.isEmpty && !appState.isInSelectionMode {
                Button {
                    appState.enterSelectionMode()
                    appState.selectAll(untaggedAssets.compactMap { $0.id })
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle")
                        Text("Select All")
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.blue.opacity(0.1))
                    .foregroundStyle(.blue)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    // MARK: - Tagged Photos Section
    
    private var taggedPhotosSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showTaggedPhotos.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: showTaggedPhotos ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20)
                    
                    Text("Already Tagged")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    
                    Text("(\(taggedAssets.count))")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                    
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            .padding(.top, 16)
            
            if showTaggedPhotos {
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(taggedAssets) { asset in
                        PhotoGridItem(
                            asset: asset,
                            isSelected: appState.selectedAssetIds.contains(asset.id ?? 0),
                            isSelectionMode: appState.isInSelectionMode,
                            photoLibrary: appState.photoLibrary,
                            isTagged: true,
                            deEmphasizeTagged: true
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
                    appState.selectAll(untaggedAssets.compactMap { $0.id })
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
    
    // MARK: - State Views
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            
            if appState.isIndexing && appState.indexingProgress.total > 0 {
                VStack(spacing: 8) {
                    Text("Indexing photos...")
                        .font(.headline)
                    
                    ProgressView(value: Double(appState.indexingProgress.processed), total: Double(appState.indexingProgress.total))
                        .frame(width: 200)
                    
                    Text("\(appState.indexingProgress.processed) of \(appState.indexingProgress.total)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Loading...")
                    .font(.headline)
            }
        }
    }
    
    private var emptyLibraryView: some View {
        ContentUnavailableView {
            Label("No Photos Yet", systemImage: "photo.on.rectangle.angled")
        } description: {
            Text("Your photos will appear here once indexed. Pull down to refresh.")
        } actions: {
            Button("Refresh") {
                Task { await refresh() }
            }
            .buttonStyle(.bordered)
        }
    }
    
    private var allDoneView: some View {
        ContentUnavailableView {
            Label("All Caught Up!", systemImage: "checkmark.circle.fill")
        } description: {
            Text("All your photos have been tagged. Great job!")
        } actions: {
            if !taggedAssets.isEmpty {
                Button("View Tagged Photos") {
                    showTaggedPhotos = true
                }
                .buttonStyle(.bordered)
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
    
    private func loadAssets() async {
        isLoading = true
        do {
            assets = try appState.database.fetchAllAssets()

            // Get tagged status for all assets
            let assetIds = assets.compactMap { $0.id }
            if !assetIds.isEmpty {
                let counts = try appState.database.fetchTagCounts(for: assetIds)
                taggedAssetIds = Set(counts.filter { $0.value > 0 }.keys)
            }

            outtakeAssetIds = try appState.database.fetchOuttakeAssetIds()
        } catch {
            print("Error loading assets: \(error)")
        }
        isLoading = false
    }
    
    private func refresh() async {
        await appState.startIndexing()
        await loadAssets()
    }
}

private struct InboxSprintCallout: View {
    let remainingCount: Int
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Label("Inbox Sprint", systemImage: "flag.checkered")
                    .font(.headline)
                Spacer()
                Button("Start Sprint", systemImage: "play.fill") {
                    onStart()
                }
                .buttonStyle(.borderedProminent)
            }

            Text("Race through \(remainingCount) unprocessed photos and reach the finish line.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(.thinMaterial, in: .rect(cornerRadius: 16))
    }
}

#Preview {
    InboxView(appState: try! AppState())
}
