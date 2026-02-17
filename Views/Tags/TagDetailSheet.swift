//
//  TagDetailSheet.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

// MARK: - Tag Detail Sheet

struct TagDetailSheet: View {
    @State private var tag: Tag
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    
    @State private var assets: [IndexedAsset] = []
    @State private var isLoading = true
    @State private var didStripWhitespace = false
    
    init(tag: Tag, appState: AppState) {
        self._tag = State(initialValue: tag)
        self.appState = appState
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Edit section
                Section {
                    HStack {
                        TextField("Name", text: $tag.name)
                            .onChange(of: tag.name) { _, newValue in
                                let sanitized = sanitizedTagName(newValue)
                                if sanitized != newValue {
                                    tag.name = sanitized
                                    didStripWhitespace = true
                                }
                            }
                        
                        Circle()
                            .fill(Color(hex: tag.colorHex))
                            .frame(width: 24, height: 24)
                    }
                    
                    if didStripWhitespace {
                        Text("Tag names cannot include spaces.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    TextField("Group", text: Binding(
                        get: { tag.groupName ?? "" },
                        set: { tag.groupName = $0.isEmpty ? nil : $0 }
                    ))
                    
                    Toggle("Pinned", isOn: $tag.isPinned)
                }
                
                // Photos with this tag
                Section("Photos (\(assets.count))") {
                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if assets.isEmpty {
                        Text("No photos with this tag")
                            .foregroundStyle(.secondary)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 8) {
                                ForEach(assets.prefix(20)) { asset in
                                    TagDetailThumbnail(
                                        asset: asset,
                                        photoLibrary: appState.photoLibrary
                                    )
                                }
                                
                                if assets.count > 20 {
                                    Text("+\(assets.count - 20) more")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 80, height: 80)
                                        .background(Color(.tertiarySystemFill))
                                        .clipShape(.rect(cornerRadius: 8))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }
                }
                
                // Delete section
                Section {
                    Button(role: .destructive) {
                        deleteTag()
                    } label: {
                        HStack {
                            Spacer()
                            Text("Delete Tag")
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Edit Tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveTag()
                    }
                }
            }
            .task {
                await loadAssets()
            }
        }
    }
    
    private func loadAssets() async {
        guard let tagId = tag.id else {
            isLoading = false
            return
        }
        
        do {
            assets = try appState.database.fetchAssets(withTagId: tagId)
        } catch {
            print("Error loading assets: \(error)")
        }
        isLoading = false
    }
    
    private func saveTag() {
        Task {
            try? await appState.updateTag(tag)
            dismiss()
        }
    }
    
    private func deleteTag() {
        Task {
            try? await appState.deleteTag(tag)
            dismiss()
        }
    }
    
    private func sanitizedTagName(_ name: String) -> String {
        name.filter { !$0.isWhitespace }
    }
}

// MARK: - Tag Detail Thumbnail

private struct TagDetailThumbnail: View {
    let asset: IndexedAsset
    let photoLibrary: PhotoLibraryService
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(Color(.systemGray5))
            }
        }
        .frame(width: 80, height: 80)
        .clipShape(.rect(cornerRadius: 8))
        .task {
            await loadThumbnail()
        }
    }
    
    private func loadThumbnail() async {
        guard let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier) else {
            return
        }
        thumbnail = await photoLibrary.requestThumbnail(for: phAsset, targetSize: CGSize(width: 160, height: 160))
    }
}
