//
//  PhotoDetailView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI
import Photos

/// Full-screen photo detail view with tagging
struct PhotoDetailView: View {
    let asset: IndexedAsset
    @Bindable var appState: AppState
    
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var assetTags: [Tag] = []
    @State private var showingTagPicker = false
    @State private var showingTypeSheet = false
    @State private var currentAssetType: AssetType
    
    init(asset: IndexedAsset, appState: AppState) {
        self.asset = asset
        self.appState = appState
        self._currentAssetType = State(initialValue: asset.assetType)
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Photo
                    photoView
                    
                    // Info and tags
                    VStack(spacing: 24) {
                        // Type selector
                        typeSection
                        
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
            .sheet(isPresented: $showingTypeSheet) {
                TypePickerSheet(
                    selectedType: $currentAssetType,
                    onSave: saveType
                )
            }
            .task {
                await loadImage()
                await loadTags()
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
    
    // MARK: - Type Section
    
    private var typeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Type")
                .font(.headline)
            
            Button {
                showingTypeSheet = true
            } label: {
                HStack {
                    Image(systemName: currentAssetType.icon)
                        .foregroundStyle(typeColor(currentAssetType))
                    
                    Text(currentAssetType.displayName)
                        .foregroundStyle(.primary)
                    
                    Spacer()
                    
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(.rect(cornerRadius: 12))
            }
            .buttonStyle(.plain)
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
                    ForEach(assetTags) { tag in
                        TagChip(tag: tag) {
                            removeTag(tag)
                        }
                    }
                    
                    Button {
                        showingTagPicker = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(.tertiarySystemFill))
                            .clipShape(.capsule)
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
                        }) { tag in
                            Button {
                                addTag(tag)
                            } label: {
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
                            }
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
                MetadataRow(label: "Date", value: formatDate(asset.creationDate))
                Divider()
                MetadataRow(label: "Dimensions", value: "\(asset.pixelWidth) × \(asset.pixelHeight)")
                
                if asset.isVideo {
                    Divider()
                    MetadataRow(label: "Duration", value: formatDuration(asset.duration))
                }
                
                if let fileSize = asset.fileSize {
                    Divider()
                    MetadataRow(label: "Size", value: formatFileSize(fileSize))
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
            print("Error loading tags: \(error)")
        }
    }
    
    private func addTag(_ tag: Tag) {
        guard let assetId = asset.id, let tagId = tag.id else { return }
        
        Task {
            do {
                try appState.database.assignTag(tagId, toAsset: assetId)
                assetTags.append(tag)
            } catch {
                print("Error adding tag: \(error)")
            }
        }
    }
    
    private func removeTag(_ tag: Tag) {
        guard let assetId = asset.id, let tagId = tag.id else { return }
        
        Task {
            do {
                try appState.database.removeTag(tagId, fromAsset: assetId)
                assetTags.removeAll { $0.id == tag.id }
            } catch {
                print("Error removing tag: \(error)")
            }
        }
    }
    
    private func saveTags() {
        guard let assetId = asset.id else { return }
        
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
                print("Error saving tags: \(error)")
            }
        }
    }
    
    private func saveType() {
        guard var mutableAsset = try? appState.database.fetchAsset(byLocalIdentifier: asset.localIdentifier) else {
            return
        }
        
        mutableAsset.assetType = currentAssetType
        
        Task {
            do {
                try appState.database.saveAsset(&mutableAsset)
            } catch {
                print("Error saving type: \(error)")
            }
        }
    }
    
    private func sharePhoto() {
        // Share implementation would go here
    }
    
    private func deletePhoto() {
        // Delete implementation would go here
    }
    
    // MARK: - Helpers
    
    private func typeColor(_ type: AssetType) -> Color {
        switch type {
        case .general: return .blue
        case .screenshot: return .purple
        case .note: return .orange
        case .receipt: return .green
        case .document: return .gray
        }
    }
    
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

// MARK: - Metadata Row

private struct MetadataRow: View {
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

// MARK: - Tag Chip

struct TagChip: View {
    let tag: Tag
    let onRemove: () -> Void
    
    var body: some View {
        HStack(spacing: 4) {
            Text(tag.name)
                .font(.caption)
            
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(hex: tag.colorHex).opacity(0.2))
        .foregroundStyle(Color(hex: tag.colorHex))
        .clipShape(.capsule)
    }
}

// MARK: - Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(in: proposal.width ?? 0, subviews: subviews, spacing: spacing)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(in: bounds.width, subviews: subviews, spacing: spacing)
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x,
                                       y: bounds.minY + result.positions[index].y),
                         proposal: .unspecified)
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var positions: [CGPoint] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var x: CGFloat = 0
            var y: CGFloat = 0
            var rowHeight: CGFloat = 0
            
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                
                if x + size.width > maxWidth && x > 0 {
                    x = 0
                    y += rowHeight + spacing
                    rowHeight = 0
                }
                
                positions.append(CGPoint(x: x, y: y))
                rowHeight = max(rowHeight, size.height)
                x += size.width + spacing
                
                self.size.width = max(self.size.width, x)
            }
            
            self.size.height = y + rowHeight
        }
    }
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

#Preview {
    PhotoDetailView(
        asset: IndexedAsset(localIdentifier: "test", pixelWidth: 1920, pixelHeight: 1080),
        appState: try! AppState()
    )
}
