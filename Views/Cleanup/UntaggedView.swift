//
//  UntaggedView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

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
        .navigationBarTitleDisplayMode(.inline)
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
