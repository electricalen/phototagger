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

    @Environment(\.dismiss) private var dismiss

    init(appState: AppState) {
        self.appState = appState
        _model = State(initialValue: InboxSprintModel(appState: appState))
    }

    var body: some View {
        VStack {
            InboxSprintHeader(
                processedCount: model.processedCount,
                totalCount: model.totalCount,
                remainingCount: model.remainingCount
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
                            isLoading: isImageLoading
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
                .disabled(model.totalCount == 0)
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
    let processedCount: Int
    let totalCount: Int
    let remainingCount: Int

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Label("Finish Line", systemImage: "flag.checkered")
                    .font(.headline)
                Spacer()
                Text("\(remainingCount) left")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: progressValue, total: progressTotal)

            Text("\(processedCount) of \(totalCount) processed")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var progressValue: Double {
        Double(processedCount)
    }

    private var progressTotal: Double {
        Double(max(totalCount, 1))
    }
}

private struct InboxSprintImageCard: View {
    let image: UIImage?
    let isLoading: Bool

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
        }
        .containerRelativeFrame(.vertical, count: 5, span: 2, spacing: 0)
        .frame(maxWidth: .infinity)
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

#Preview {
    InboxSprintView(appState: try! AppState())
}
