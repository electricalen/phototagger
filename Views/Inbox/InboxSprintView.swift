//
//  InboxSprintView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// A single-photo, rapid tagging flow for the inbox
struct InboxSprintView: View {
    @Bindable var appState: AppState

    @State private var model: InboxSprintModel
    @State private var currentImage: UIImage?
    @State private var isImageLoading = false
    @State private var showingCreateTag = false
    @State private var showingFullScreen = false
    @State private var swipeOffset: CGFloat = 0

    @Environment(\.dismiss) private var dismiss

    init(appState: AppState) {
        self.appState = appState
        _model = State(initialValue: InboxSprintModel(appState: appState))
    }

    var body: some View {
        VStack {
            InboxSprintHeader(
                currentPosition: model.currentPosition,
                remainingToCategorize: model.remainingToCategorize,
                categorizedCount: model.categorizedCount,
                initialCount: model.initialCount
            )

            if model.isLoading {
                ProgressView()
                    .padding()
            } else if model.currentAsset == nil {
                InboxSprintFinishView(
                    onRestart: { Task { await model.restart() } },
                    onExit: { dismiss() }
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading) {
                        InboxSprintImageCard(
                            image: currentImage,
                            isLoading: isImageLoading,
                            swipeOffset: $swipeOffset,
                            canGoBack: model.canGoBack,
                            canGoForward: model.canGoForward,
                            onTap: { showingFullScreen = true },
                            onSwipeLeft: { model.goToNext() },
                            onSwipeRight: { model.goToPrevious() }
                        )

                        InboxSprintTagList(
                            tags: model.quickTags,
                            selectedTagIds: model.selectedTags,
                            onTagTapped: { tag in
                                model.toggleTagSelection(tag)
                            },
                            onAddTag: {
                                showingCreateTag = true
                            }
                        )
                    }
                }
                .scrollIndicators(.hidden)

                InboxSprintActionRow(
                    selectedCount: model.selectedTags.count,
                    onApplyTags: {
                        Task { await model.applySelectedTags() }
                    },
                    onSkip: {
                        Task { await model.skipCurrentAsset() }
                    }
                )
            }
        }
        .padding()
        .navigationTitle("Inbox Sprint")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Undo", systemImage: "arrow.uturn.backward") {
                    Task { await model.undo() }
                }
                .disabled(!model.canUndo)
            }
        }
        .task {
            await model.loadQueue()
        }
        .task(id: model.currentAsset?.id) {
            await loadCurrentImage()
        }
        .sheet(isPresented: $showingCreateTag) {
            CreateTagSheet(appState: appState)
        }
        .fullScreenCover(isPresented: $showingFullScreen) {
            FullScreenImageView(image: currentImage) {
                showingFullScreen = false
            }
        }
    }

    private func loadCurrentImage() async {
        currentImage = nil
        guard let asset = model.currentAsset,
              let phAsset = appState.photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }

        isImageLoading = true
        defer { isImageLoading = false }

        let size = CGSize(width: 1600, height: 1600)
        currentImage = await appState.photoLibrary.requestThumbnail(for: phAsset, targetSize: size, contentMode: .aspectFit)
    }
}

#Preview {
    InboxSprintView(appState: try! AppState())
}
