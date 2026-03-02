//
//  PhotoDetailView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

// Free function outside any @MainActor context so the closure passed to
// performChanges is not implicitly @MainActor-isolated.
private func deleteAssetFromPhotoLibrary(
    identifier: String,
    completion: @escaping @Sendable (Bool, (any Error)?) -> Void
) {
    let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
    guard fetchResult.count > 0 else {
        completion(false, nil)
        return
    }
    PHPhotoLibrary.shared().performChanges({
        PHAssetChangeRequest.deleteAssets(fetchResult)
    }, completionHandler: completion)
}

/// Full-screen photo detail view with tagging
struct PhotoDetailView: View {
    let asset: IndexedAsset
    @Bindable var appState: AppState
    
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var assetTags: [Tag] = []
    @State private var showingTagPicker = false
    @State private var descriptionText: String = ""
    @State private var descriptionSaveTask: Task<Void, Never>?
    @State private var showingDeleteConfirmation = false
    @State private var showingShareSheet = false
    @FocusState private var isDescriptionFocused: Bool
    
    init(asset: IndexedAsset, appState: AppState) {
        self.asset = asset
        self.appState = appState
        self._descriptionText = State(initialValue: asset.description ?? "")
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Photo
                    photoView
                    
                    // Info and tags
                    VStack(spacing: 24) {
                        // Description section
                        descriptionSection

                        // Tags section
                        tagsSection
                        
                        // Metadata section
                        metadataSection
                    }
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Photo Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            sharePhoto()
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        
                        Button(role: .destructive) {
                            deletePhoto()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showingTagPicker) {
                TagPickerSheet(
                    appState: appState,
                    selectedTags: $assetTags,
                    onSave: saveTags
                )
            }
            .sheet(isPresented: $showingShareSheet) {
                if let image {
                    ShareSheet(items: [image])
                }
            }
            .alert("Delete Photo", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    performDelete()
                }
            } message: {
                Text("This will delete the photo from your photo library. This action cannot be undone.")
            }
            .trackScreen("PhotoDetailView")
            .task {
                await loadImage()
                await loadTags()
                await loadDescription()
            }
        }
    }
    
    // MARK: - Description Section
    
    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Description")
                .font(.headline)
            
            TextField("Add a description...", text: $descriptionText)
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(.rect(cornerRadius: 12))
                .focused($isDescriptionFocused)
                .submitLabel(.done)
                .onSubmit {
                    isDescriptionFocused = false
                    descriptionSaveTask?.cancel()
                    Task { await saveDescription() }
                }
                .onChange(of: descriptionText) { _, _ in
                    debounceSaveDescription()
                }
        }
    }
    
    // MARK: - Photo View
    
    private var photoView: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Rectangle()
                    .fill(Color(.systemGray5))
                    .aspectRatio(CGFloat(asset.pixelWidth) / CGFloat(max(asset.pixelHeight, 1)), contentMode: .fit)
                    .overlay {
                        ProgressView()
                    }
            }
        }
    }
    
    // MARK: - Tags Section
    
    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tags")
                    .font(.headline)
                
                Spacer()
                
                Button {
                    showingTagPicker = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
            }
            
            if assetTags.isEmpty {
                Button {
                    showingTagPicker = true
                } label: {
                    HStack {
                        Image(systemName: "tag")
                            .foregroundStyle(.secondary)
                        Text("Add tags...")
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(.rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(assetTags, id: \.id) { tag in
                        TagChip(tag: tag) {
                            removeTag(tag)
                        }
                        .id(tag.id)
                    }
                    
                    AddTagButton {
                        showingTagPicker = true
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(.rect(cornerRadius: 12))
            }
            
            // Pinned tags for quick add
            if !appState.pinnedTags.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Quick Add")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
                    FlowLayout(spacing: 8) {
                        ForEach(appState.pinnedTags.filter { tag in
                            !assetTags.contains(where: { $0.id == tag.id })
                        }, id: \.id) { tag in
                            QuickAddTagChip(tag: tag) {
                                addTag(tag)
                            }
                            .id(tag.id)
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Metadata Section
    
    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Details")
                .font(.headline)
            
            VStack(spacing: 0) {
                PhotoDetailMetadataRow(label: "Date", value: formatDate(asset.creationDate))
                Divider()
                PhotoDetailMetadataRow(label: "Dimensions", value: "\(asset.pixelWidth) × \(asset.pixelHeight)")
                
                if asset.isVideo {
                    Divider()
                    PhotoDetailMetadataRow(label: "Duration", value: formatDuration(asset.duration))
                }
                
                if let fileSize = asset.fileSize {
                    Divider()
                    PhotoDetailMetadataRow(label: "Size", value: formatFileSize(fileSize))
                }
            }
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(.rect(cornerRadius: 12))
        }
    }
    
    // MARK: - Actions
    
    private func loadImage() async {
        guard let phAsset = appState.photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }
        image = await appState.photoLibrary.requestFullSizeImage(for: phAsset)
    }
    
    private func loadTags() async {
        guard let assetId = asset.id else { return }
        do {
            assetTags = try appState.database.fetchTags(for: assetId)
        } catch {
            CrashlyticsService.recordError(error, context: "photo_detail_load_tags")
            print("Error loading tags: \(error)")
        }
    }

    private func loadDescription() async {
        do {
            if let freshAsset = try appState.database.fetchAsset(byLocalIdentifier: asset.localIdentifier) {
                descriptionText = freshAsset.description ?? ""
            }
        } catch {
            CrashlyticsService.recordError(error, context: "photo_detail_load_description")
            print("Error loading description: \(error)")
        }
    }

    private func addTag(_ tag: Tag) {
        guard let assetId = asset.id, let tagId = tag.id else { return }
        CrashlyticsService.logAction("photo_add_tag", parameters: ["tag": tag.name])

        Task {
            do {
                try appState.database.assignTag(tagId, toAsset: assetId)
                assetTags.append(tag)
            } catch {
                CrashlyticsService.recordError(error, context: "photo_detail_add_tag")
                print("Error adding tag: \(error)")
            }
        }
    }

    private func removeTag(_ tag: Tag) {
        guard let assetId = asset.id, let tagId = tag.id else { return }
        CrashlyticsService.logAction("photo_remove_tag", parameters: ["tag": tag.name])

        Task {
            do {
                try appState.database.removeTag(tagId, fromAsset: assetId)
                assetTags.removeAll { $0.id == tag.id }
            } catch {
                CrashlyticsService.recordError(error, context: "photo_detail_remove_tag")
                print("Error removing tag: \(error)")
            }
        }
    }

    private func saveTags() {
        guard let assetId = asset.id else { return }
        CrashlyticsService.logAction("photo_save_tags", parameters: ["count": "\(assetTags.count)"])

        Task {
            do {
                // Remove all existing tags
                for tag in try appState.database.fetchTags(for: assetId) {
                    if let tagId = tag.id {
                        try appState.database.removeTag(tagId, fromAsset: assetId)
                    }
                }

                // Add selected tags
                let tagIds = assetTags.compactMap { $0.id }
                try appState.database.assignTags(tagIds, toAsset: assetId)
            } catch {
                CrashlyticsService.recordError(error, context: "photo_detail_save_tags")
                print("Error saving tags: \(error)")
            }
        }
    }
    
    private func debounceSaveDescription() {
        descriptionSaveTask?.cancel()
        descriptionSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await saveDescription()
        }
    }
    
    private func saveDescription() async {
        // Fetch fresh asset from database to get latest state
        guard let freshAsset = try? appState.database.fetchAsset(byLocalIdentifier: asset.localIdentifier) else {
            print("Error saving description: asset not found")
            return
        }

        do {
            try await appState.saveDescription(descriptionText, for: freshAsset)
        } catch {
            CrashlyticsService.recordError(error, context: "photo_detail_save_description")
            print("Error saving description: \(error)")
        }
    }

    private func sharePhoto() {
        guard image != nil else { return }
        AnalyticsService.trackPhotoShared()
        CrashlyticsService.logAction("photo_share")
        showingShareSheet = true
    }

    private func deletePhoto() {
        showingDeleteConfirmation = true
    }

    private func performDelete() {
        AnalyticsService.trackPhotosDeleted(context: "detail", count: 1)
        CrashlyticsService.logAction("photo_delete")

        let identifier = asset.localIdentifier
        deleteAssetFromPhotoLibrary(identifier: identifier) { success, error in
            DispatchQueue.main.async {
                if success {
                    dismiss()
                } else if let error {
                    CrashlyticsService.recordError(error, context: "photo_detail_delete")
                    print("Error deleting photo: \(error)")
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private func formatDate(_ date: Date?) -> String {
        guard let date else { return "Unknown" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private func formatDuration(_ seconds: Double) -> String {
        let minutes = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, secs)
    }
    
    private func formatFileSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Photo Detail Metadata Row

private struct PhotoDetailMetadataRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .padding()
    }
}

// MARK: - Quick Add Tag Chip

private struct QuickAddTagChip: View {
    let tag: Tag
    let onTap: () -> Void
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "plus")
                .font(.caption2)
            Text(tag.name)
                .font(.caption)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(hex: tag.colorHex).opacity(0.2))
        .foregroundStyle(Color(hex: tag.colorHex))
        .clipShape(.capsule)
        .contentShape(.capsule)
        .onTapGesture {
            onTap()
        }
    }
}

// MARK: - Add Tag Button

private struct AddTagButton: View {
    let onTap: () -> Void
    
    var body: some View {
        Image(systemName: "plus")
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.tertiarySystemFill))
            .clipShape(.capsule)
            .contentShape(.capsule)
            .onTapGesture {
                onTap()
            }
    }
}

// MARK: - Share Sheet

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    PhotoDetailView(
        asset: IndexedAsset(localIdentifier: "test", pixelWidth: 1920, pixelHeight: 1080),
        appState: try! AppState()
    )
}
