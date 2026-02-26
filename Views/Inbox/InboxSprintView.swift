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
    @State private var preloadedImages: [Int64: UIImage] = [:]
    @State private var showingCreateTag = false
    @State private var showingFullScreen = false
    @State private var swipeOffset: CGFloat = 0
    @FocusState private var isDescriptionFocused: Bool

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
                .onAppear {
                    AnalyticsService.trackSprintCompleted(
                        tagged: model.categorizedCount,
                        skipped: model.initialCount - model.categorizedCount
                    )
                }
            } else {
                InboxSprintImageCard(
                    image: currentImage,
                    swipeOffset: $swipeOffset,
                    canGoBack: model.canGoBack,
                    canGoForward: model.canGoForward,
                    onTap: { showingFullScreen = true },
                    onSwipeLeft: { model.goToNext() },
                    onSwipeRight: { model.goToPrevious() }
                )
                
                // Description field
                TextField("Description (optional)", text: $model.currentDescription)
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(.rect(cornerRadius: 12))
                    .focused($isDescriptionFocused)
                    .submitLabel(.done)
                    .onSubmit {
                        isDescriptionFocused = false
                        Task { await model.saveCurrentDescription() }
                    }

                InboxSprintActionRow(
                    selectedCount: model.selectedTags.count,
                    onApplyTags: {
                        Task { await model.applySelectedTags() }
                    },
                    onSkip: {
                        Task { await model.skipCurrentAsset() }
                    }
                )

                ScrollView {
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
                .scrollIndicators(.hidden)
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
        .trackScreen("InboxSprintView")
        .task {
            CrashlyticsService.logAction("sprint_started")
            await model.loadQueue()
            AnalyticsService.trackSprintStarted(photoCount: model.initialCount)
            preloadAdjacentImages()
        }
        .task(id: model.currentAsset?.id) {
            await loadCurrentImage()
        }
        .onChange(of: model.currentIndex) {
            preloadAdjacentImages()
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
        guard let asset = model.currentAsset, let assetId = asset.id else {
            currentImage = nil
            return
        }

        // Check if we have a preloaded image
        if let preloaded = preloadedImages[assetId] {
            currentImage = preloaded
            return
        }

        guard let phAsset = appState.photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            currentImage = nil
            return
        }

        let size = CGSize(width: 1600, height: 1600)
        if let newImage = await appState.photoLibrary.requestThumbnail(for: phAsset, targetSize: size, contentMode: .aspectFit) {
            currentImage = newImage
            preloadedImages[assetId] = newImage
        }
    }

    private func preloadAdjacentImages() {
        Task {
            // Preload next image
            if model.currentIndex + 1 < model.queue.count {
                let nextAsset = model.queue[model.currentIndex + 1]
                if let assetId = nextAsset.id, preloadedImages[assetId] == nil {
                    await preloadImage(for: nextAsset)
                }
            }

            // Preload previous image
            if model.currentIndex > 0 {
                let prevAsset = model.queue[model.currentIndex - 1]
                if let assetId = prevAsset.id, preloadedImages[assetId] == nil {
                    await preloadImage(for: prevAsset)
                }
            }

            // Clean up old preloaded images (keep only nearby ones)
            let nearbyIds = Set(
                model.queue[max(0, model.currentIndex - 2)..<min(model.queue.count, model.currentIndex + 3)]
                    .compactMap { $0.id }
            )
            preloadedImages = preloadedImages.filter { nearbyIds.contains($0.key) }
        }
    }

    private func preloadImage(for asset: IndexedAsset) async {
        guard let assetId = asset.id,
              let phAsset = appState.photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }

        let size = CGSize(width: 1600, height: 1600)
        if let image = await appState.photoLibrary.requestThumbnail(for: phAsset, targetSize: size, contentMode: .aspectFit) {
            preloadedImages[assetId] = image
        }
    }
}

#Preview {
    InboxSprintView(appState: try! AppState())
}
