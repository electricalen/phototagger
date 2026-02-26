//
//  InboxSprintComponents.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

// MARK: - Inbox Sprint Header

struct InboxSprintHeader: View {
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

// MARK: - Inbox Sprint Image Card

struct InboxSprintImageCard: View {
    let image: UIImage?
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
                        // Swipe right to go back - animate off, then swap
                        withAnimation(.easeOut(duration: 0.2)) {
                            swipeOffset = 400
                        }
                        Task {
                            try? await Task.sleep(for: .milliseconds(200))
                            onSwipeRight()
                            swipeOffset = 0
                        }
                    } else if translation < -threshold && canGoForward {
                        // Swipe left to go forward - animate off, then swap
                        withAnimation(.easeOut(duration: 0.2)) {
                            swipeOffset = -400
                        }
                        Task {
                            try? await Task.sleep(for: .milliseconds(200))
                            onSwipeLeft()
                            swipeOffset = 0
                        }
                    } else {
                        // Snap back
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            swipeOffset = 0
                        }
                    }
                }
        )
        .overlay {
            Button(action: onTap) {
                Color.clear
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Inbox Sprint Tag List

struct InboxSprintTagList: View {
    let tags: [Tag]
    let selectedTagIds: Set<Int64>
    let onTagTapped: (Tag) -> Void
    let onAddTag: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Select Tags")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Button("New Tag", systemImage: "plus") {
                    onAddTag()
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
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
                    ForEach(tags, id: \.id) { tag in
                        let isSelected = tag.id.map { selectedTagIds.contains($0) } ?? false
                        SprintTagChip(
                            tag: tag,
                            isSelected: isSelected,
                            onTap: { onTagTapped(tag) }
                        )
                        .id(tag.id)
                    }
                }
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Inbox Sprint Action Row

struct InboxSprintActionRow: View {
    let selectedCount: Int
    let onApplyTags: () -> Void
    let onSkip: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                onApplyTags()
            } label: {
                Label(
                    selectedCount > 0 ? "Apply \(selectedCount) Tag\(selectedCount == 1 ? "" : "s")" : "Apply Tags",
                    systemImage: "checkmark"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedCount == 0)

            Button {
                onSkip()
            } label: {
                Label("Skip", systemImage: "forward.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Inbox Sprint Finish View

struct InboxSprintFinishView: View {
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

// MARK: - Full Screen Image View

struct FullScreenImageView: View {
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

// MARK: - Sprint Tag Chip

private struct SprintTagChip: View {
    let tag: Tag
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Label(tag.name, systemImage: isSelected ? "checkmark.circle.fill" : "circle")
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                isSelected ? Color(hex: tag.colorHex).opacity(0.15) : Color(.tertiarySystemFill),
                in: RoundedRectangle(cornerRadius: 8)
            )
            .foregroundStyle(isSelected ? Color(hex: tag.colorHex) : .secondary)
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture {
                onTap()
            }
    }
}
