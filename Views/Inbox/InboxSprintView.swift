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

                        InboxSprintTagList(tags: model.quickTags) { tag in
                            Task { await model.applyTag(tag) }
                        } onAddTag: {
                            showingCreateTag = true
                        }
                    }
                }
                .scrollIndicators(.hidden)

                InboxSprintActionRow {
                    Task { await model.dismissCurrentAsset() }
                }
            }
        }
        .padding()
        .navigationTitle("Inbox Sprint")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Restart", systemImage: "arrow.clockwise") {
                    Task { await model.restart() }
                }
                .disabled(model.initialCount == 0)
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

private struct InboxSprintHeader: View {
    let currentPosition: Int
    let remainingToCategorize: Int
    let categorizedCount: Int
    let initialCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Progress toward completion
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label("Progress", systemImage: "flag.checkered")
                        .font(.headline)
                    Spacer()
                    Text("\(categorizedCount) of \(initialCount) done")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ProgressView(value: progressValue, total: progressTotal)
            }

            // Current browsing position
            if remainingToCategorize > 0 {
                HStack {
                    Text("Viewing")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(currentPosition) of \(remainingToCategorize)")
                        .font(.subheadline.monospacedDigit())
                        .fontWeight(.medium)
                    Spacer()
                    Text("\(remainingToCategorize) to go")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var progressValue: Double {
        Double(categorizedCount)
    }

    private var progressTotal: Double {
        Double(max(initialCount, 1))
    }
}

private struct InboxSprintImageCard: View {
    let image: UIImage?
    let isLoading: Bool
    @Binding var swipeOffset: CGFloat
    let canGoBack: Bool
    let canGoForward: Bool
    let onTap: () -> Void
    let onSwipeLeft: () -> Void
    let onSwipeRight: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(.thinMaterial)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 16))
            } else if isLoading {
                ProgressView()
            } else {
                ContentUnavailableView(
                    "Image Unavailable",
                    systemImage: "photo",
                    description: Text("We could not load this photo")
                )
            }

            // Swipe indicator overlays
            if swipeOffset != 0 {
                HStack {
                    if swipeOffset > 0 {
                        Spacer()
                    }
                    
                    // Show back arrow when swiping right, forward arrow when swiping left
                    Image(systemName: swipeOffset > 0 ? "chevron.left.circle.fill" : "chevron.right.circle.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.white)
                        .shadow(radius: 4)
                        .opacity(min(Double(abs(swipeOffset)) / 100, 1))
                    
                    if swipeOffset < 0 {
                        Spacer()
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .containerRelativeFrame(.vertical, count: 5, span: 2, spacing: 0)
        .frame(maxWidth: .infinity)
        .offset(x: swipeOffset)
        .gesture(
            DragGesture()
                .onChanged { value in
                    // Only allow swipe if there's somewhere to go in that direction
                    let translation = value.translation.width
                    if translation > 0 && !canGoBack {
                        // Trying to go back but can't - apply resistance
                        swipeOffset = translation * 0.2
                    } else if translation < 0 && !canGoForward {
                        // Trying to go forward but can't - apply resistance
                        swipeOffset = translation * 0.2
                    } else {
                        swipeOffset = translation
                    }
                }
                .onEnded { value in
                    let threshold: CGFloat = 100
                    let translation = value.translation.width
                    
                    if translation > threshold && canGoBack {
                        // Swipe right to go back
                        withAnimation(.easeOut(duration: 0.15)) {
                            swipeOffset = 400
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            swipeOffset = 0
                            onSwipeRight()
                        }
                    } else if translation < -threshold && canGoForward {
                        // Swipe left to go forward
                        withAnimation(.easeOut(duration: 0.15)) {
                            swipeOffset = -400
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            swipeOffset = 0
                            onSwipeLeft()
                        }
                    } else {
                        // Snap back
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            swipeOffset = 0
                        }
                    }
                }
        )
        .onTapGesture {
            onTap()
        }
    }
}

private struct InboxSprintTagList: View {
    let tags: [Tag]
    let onTagSelected: (Tag) -> Void
    let onAddTag: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Quick Tags")
                    .font(.headline)
                Spacer()
                Button("New Tag", systemImage: "plus") {
                    onAddTag()
                }
                .font(.subheadline)
            }

            if tags.isEmpty {
                ContentUnavailableView {
                    Label("No tags yet", systemImage: "tag")
                } description: {
                    Text("Create a tag to start the sprint")
                } actions: {
                    Button("Create Tag", systemImage: "plus") {
                        onAddTag()
                    }
                }
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(tags) { tag in
                        Button(tag.name, systemImage: "tag") {
                            onTagSelected(tag)
                        }
                        .buttonStyle(.bordered)
                        .tint(Color(hex: tag.colorHex))
                    }
                }
            }
        }
    }
}

private struct InboxSprintActionRow: View {
    let onOuttake: () -> Void

    var body: some View {
        HStack {
            Button("Outtake", systemImage: "eye.slash") {
                onOuttake()
            }
            .buttonStyle(.bordered)

            Spacer()

            Text("Outtakes are skipped from the inbox")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct InboxSprintFinishView: View {
    let onRestart: () -> Void
    let onExit: () -> Void

    var body: some View {
        VStack {
            ContentUnavailableView(
                "Finish Line Reached",
                systemImage: "trophy.fill",
                description: Text("Inbox Sprint complete. You cleared every unprocessed item.")
            )

            HStack {
                Button("Run Again", systemImage: "arrow.clockwise") {
                    onRestart()
                }
                .buttonStyle(.bordered)

                Button("Back to Inbox", systemImage: "chevron.left") {
                    onExit()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct FullScreenImageView: View {
    let image: UIImage?
    let onDismiss: () -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    scale = lastScale * value
                                }
                                .onEnded { _ in
                                    lastScale = scale
                                    if scale < 1 {
                                        withAnimation {
                                            scale = 1
                                            lastScale = 1
                                            offset = .zero
                                            lastOffset = .zero
                                        }
                                    }
                                }
                        )
                        .simultaneousGesture(
                            DragGesture()
                                .onChanged { value in
                                    if scale > 1 {
                                        offset = CGSize(
                                            width: lastOffset.width + value.translation.width,
                                            height: lastOffset.height + value.translation.height
                                        )
                                    } else if value.translation.height > 0 {
                                        // Allow drag down to dismiss when not zoomed
                                        offset = CGSize(width: 0, height: value.translation.height)
                                    }
                                }
                                .onEnded { value in
                                    if scale > 1 {
                                        lastOffset = offset
                                    } else if value.translation.height > 100 {
                                        onDismiss()
                                    } else {
                                        withAnimation {
                                            offset = .zero
                                        }
                                    }
                                }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation {
                                if scale > 1 {
                                    scale = 1
                                    lastScale = 1
                                    offset = .zero
                                    lastOffset = .zero
                                } else {
                                    scale = 2
                                    lastScale = 2
                                }
                            }
                        }
                } else {
                    ProgressView()
                        .tint(.white)
                }

                // Close button
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            onDismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title)
                                .foregroundStyle(.white.opacity(0.8))
                                .padding()
                        }
                    }
                    Spacer()
                }
            }
        }
    }
}

#Preview {
    InboxSprintView(appState: try! AppState())
}
