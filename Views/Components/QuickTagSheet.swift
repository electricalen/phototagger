//
//  QuickTagSheet.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

/// Sheet for quickly tagging selected photos
struct QuickTagSheet: View {
    @Bindable var appState: AppState
    let onDone: () -> Void
    
    @State private var selectedTagIds: Set<Int64> = []
    @State private var selectedAssetType: AssetType?
    @State private var showingCreateTag = false
    @State private var searchText = ""
    
    private var filteredTags: [Tag] {
        if searchText.isEmpty {
            return appState.tags
        }
        return appState.tags.filter { $0.name.localizedStandardContains(searchText) }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Header showing selection count
                selectionHeader
                
                List {
                    // Quick apply last tags
                    if !appState.recentTags.isEmpty {
                        recentTagsSection
                    }
                    
                    // Pinned tags for quick access
                    if !appState.pinnedTags.isEmpty && searchText.isEmpty {
                        pinnedTagsSection
                    }
                    
                    // Type assignment
                    typeSection
                    
                    // All tags
                    tagsSection
                }
                .searchable(text: $searchText, prompt: "Search tags")
                
                // Apply button
                applyButton
            }
            .navigationTitle("Tag Photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onDone()
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingCreateTag = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingCreateTag) {
                CreateTagSheet(appState: appState)
            }
        }
    }
    
    // MARK: - Selection Header
    
    private var selectionHeader: some View {
        HStack {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.title2)
                .foregroundStyle(.blue)
            
            Text("\(appState.selectedAssetIds.count) photos selected")
                .font(.headline)
            
            Spacer()
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
    }
    
    // MARK: - Recent Tags Section
    
    private var recentTagsSection: some View {
        Section("Recently Used") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(appState.recentTags.prefix(5)) { tag in
                        TagChipButton(
                            tag: tag,
                            isSelected: selectedTagIds.contains(tag.id ?? 0),
                            onTap: { toggleTag(tag) }
                        )
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
    }
    
    // MARK: - Pinned Tags Section
    
    private var pinnedTagsSection: some View {
        Section("Favorites") {
            FlowLayout(spacing: 8) {
                ForEach(appState.pinnedTags, id: \.id) { tag in
                    let tagId = tag.id ?? 0
                    let isSelected = selectedTagIds.contains(tagId)
                    TagChipButton(
                        tag: tag,
                        isSelected: isSelected,
                        onTap: { toggleTag(tag) }
                    )
                    .id(tagId)
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
    }
    
    // MARK: - Type Section
    
    private var typeSection: some View {
        Section("Set Type") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AssetType.allCases) { type in
                        Button {
                            if selectedAssetType == type {
                                selectedAssetType = nil
                            } else {
                                selectedAssetType = type
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: type.icon)
                                    .font(.caption)
                                
                                Text(type.displayName)
                                    .font(.subheadline)
                                
                                if selectedAssetType == type {
                                    Image(systemName: "checkmark")
                                        .font(.caption)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                selectedAssetType == type
                                ? Color.blue.opacity(0.2)
                                : Color(.tertiarySystemFill)
                            )
                            .foregroundStyle(
                                selectedAssetType == type
                                ? Color.blue
                                : .primary
                            )
                            .clipShape(.capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
    }
    
    // MARK: - Tags Section
    
    private var tagsSection: some View {
        Section("All Tags") {
            if filteredTags.isEmpty {
                ContentUnavailableView(
                    "No Tags",
                    systemImage: "tag",
                    description: Text("Create a tag to get started")
                )
            } else {
                ForEach(filteredTags) { tag in
                    Button {
                        toggleTag(tag)
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(hex: tag.colorHex))
                                .frame(width: 12, height: 12)
                            
                            Text(tag.name)
                            
                            if let group = tag.groupName {
                                Text("• \(group)")
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            if let tagId = tag.id, selectedTagIds.contains(tagId) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
    
    // MARK: - Apply Button
    
    private var applyButton: some View {
        Button {
            applyTags()
        } label: {
            HStack {
                Image(systemName: "checkmark")
                Text("Apply to \(appState.selectedAssetIds.count) Photos")
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                (selectedTagIds.isEmpty && selectedAssetType == nil)
                ? Color.gray
                : Color.blue
            )
            .clipShape(.rect(cornerRadius: 14))
        }
        .disabled(selectedTagIds.isEmpty && selectedAssetType == nil)
        .padding()
        .background(Color(.systemGroupedBackground))
    }
    
    // MARK: - Actions
    
    private func toggleTag(_ tag: Tag) {
        guard let tagId = tag.id else { return }
        
        if selectedTagIds.contains(tagId) {
            selectedTagIds.remove(tagId)
        } else {
            selectedTagIds.insert(tagId)
        }
    }
    
    private func applyTags() {
        Task {
            // Apply tags
            if !selectedTagIds.isEmpty {
                try? await appState.assignTagsToSelectedAssets(Array(selectedTagIds))
            }
            
            // Apply type if selected
            if let type = selectedAssetType {
                for assetId in appState.selectedAssetIds {
                    // Get asset and update type
                    if var asset = try? appState.database.fetchAllAssets().first(where: { $0.id == assetId }) {
                        asset.assetType = type
                        try? appState.database.saveAsset(&asset)
                    }
                }
            }
            
            await appState.refreshStatistics()
            onDone()
        }
    }
}

// MARK: - Tag Chip Button

private struct TagChipButton: View {
    let tag: Tag
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(hex: tag.colorHex))
                .frame(width: 8, height: 8)
            
            Text(tag.name)
                .font(.subheadline)
            
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            isSelected
            ? Color(hex: tag.colorHex).opacity(0.2)
            : Color(.tertiarySystemFill)
        )
        .foregroundStyle(
            isSelected
            ? Color(hex: tag.colorHex)
            : .primary
        )
        .clipShape(.capsule)
        .contentShape(.capsule)
        .onTapGesture {
            onTap()
        }
    }
}

#Preview {
    QuickTagSheet(appState: try! AppState(), onDone: {})
}
