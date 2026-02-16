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
                        Button {
                            toggleTag(tag)
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 8, height: 8)
                                
                                Text(tag.name)
                                    .font(.subheadline)
                                
                                if let tagId = tag.id, selectedTagIds.contains(tagId) {
                                    Image(systemName: "checkmark")
                                        .font(.caption)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                selectedTagIds.contains(tag.id ?? 0)
                                ? Color(hex: tag.colorHex).opacity(0.2)
                                : Color(.tertiarySystemFill)
                            )
                            .foregroundStyle(
                                selectedTagIds.contains(tag.id ?? 0)
                                ? Color(hex: tag.colorHex)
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
    
    // MARK: - Pinned Tags Section
    
    private var pinnedTagsSection: some View {
        Section("Favorites") {
            FlowLayout(spacing: 8) {
                ForEach(appState.pinnedTags) { tag in
                    Button {
                        toggleTag(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: tag.colorHex))
                                .frame(width: 8, height: 8)
                            
                            Text(tag.name)
                                .font(.subheadline)
                            
                            if let tagId = tag.id, selectedTagIds.contains(tagId) {
                                Image(systemName: "checkmark")
                                    .font(.caption)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            selectedTagIds.contains(tag.id ?? 0)
                            ? Color(hex: tag.colorHex).opacity(0.2)
                            : Color(.tertiarySystemFill)
                        )
                        .foregroundStyle(
                            selectedTagIds.contains(tag.id ?? 0)
                            ? Color(hex: tag.colorHex)
                            : .primary
                        )
                        .clipShape(.capsule)
                    }
                    .buttonStyle(.plain)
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

// MARK: - Tag Picker Sheet

struct TagPickerSheet: View {
    @Bindable var appState: AppState
    @Binding var selectedTags: [Tag]
    let onSave: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var localSelection: Set<Int64> = []
    @State private var showingCreateTag = false
    
    private var filteredTags: [Tag] {
        if searchText.isEmpty {
            return appState.tags
        }
        return appState.tags.filter { $0.name.localizedStandardContains(searchText) }
    }
    
    /// Whether the search text matches an existing tag name exactly
    private var searchMatchesExactTag: Bool {
        let sanitized = sanitizedTagName(searchText).lowercased()
        return appState.tags.contains { $0.name.lowercased() == sanitized }
    }
    
    private var searchHasWhitespace: Bool {
        searchText.contains { $0.isWhitespace }
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Quick create option when searching for a tag that doesn't exist
                if !sanitizedTagName(searchText).isEmpty && !searchMatchesExactTag {
                    Section {
                        Button {
                            createTagFromSearch()
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.blue)
                                
                                Text("Create \"\(sanitizedTagName(searchText))\"")
                                    .foregroundStyle(.blue)
                                
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        
                        if searchHasWhitespace {
                            Text("Spaces are removed from tag names.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                // Existing tags
                Section(filteredTags.isEmpty && searchText.isEmpty ? "" : "Tags") {
                    if filteredTags.isEmpty {
                        if searchText.isEmpty {
                            ContentUnavailableView(
                                "No Tags",
                                systemImage: "tag",
                                description: Text("Tap + to create your first tag")
                            )
                        }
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
                                    
                                    if let tagId = tag.id, localSelection.contains(tagId) {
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
            .searchable(text: $searchText, prompt: "Search or create tags")
            .navigationTitle("Select Tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingCreateTag = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        selectedTags = appState.tags.filter { tag in
                            guard let id = tag.id else { return false }
                            return localSelection.contains(id)
                        }
                        onSave()
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingCreateTag) {
                CreateTagSheet(appState: appState, onTagCreated: { newTag in
                    // Auto-select the newly created tag
                    if let tagId = newTag.id {
                        localSelection.insert(tagId)
                    }
                })
            }
            .onAppear {
                localSelection = Set(selectedTags.compactMap { $0.id })
            }
        }
    }
    
    private func toggleTag(_ tag: Tag) {
        guard let tagId = tag.id else { return }
        
        if localSelection.contains(tagId) {
            localSelection.remove(tagId)
        } else {
            localSelection.insert(tagId)
        }
    }
    
    private func createTagFromSearch() {
        let tagName = sanitizedTagName(searchText)
        guard !tagName.isEmpty else { return }
        
        Task {
            if let newTag = try? await appState.createTag(
                name: tagName,
                groupName: nil,
                colorHex: "#007AFF",
                isPinned: false
            ) {
                // Auto-select the newly created tag
                if let tagId = newTag.id {
                    localSelection.insert(tagId)
                }
                searchText = ""
            }
        }
    }
    
    private func sanitizedTagName(_ name: String) -> String {
        name.filter { !$0.isWhitespace }
    }
}

// MARK: - Type Picker Sheet

struct TypePickerSheet: View {
    @Binding var selectedType: AssetType
    let onSave: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(AssetType.allCases) { type in
                    Button {
                        selectedType = type
                    } label: {
                        HStack {
                            Image(systemName: type.icon)
                                .frame(width: 30)
                            
                            Text(type.displayName)
                            
                            Spacer()
                            
                            if selectedType == type {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Select Type")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onSave()
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Filter Sheet

struct FilterSheet: View {
    @Bindable var appState: AppState
    let onApply: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                // Type filters
                Section("Types") {
                    ForEach(AssetType.allCases) { type in
                        Button {
                            toggleTypeFilter(type)
                        } label: {
                            HStack {
                                Image(systemName: type.icon)
                                    .frame(width: 30)
                                
                                Text(type.displayName)
                                
                                Spacer()
                                
                                if appState.selectedTypeFilters.contains(type) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.blue)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                
                // Tag filters
                Section("Tags") {
                    if appState.tags.isEmpty {
                        Text("No tags created yet")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(appState.tags) { tag in
                            Button {
                                toggleTagFilter(tag)
                            } label: {
                                HStack {
                                    Circle()
                                        .fill(Color(hex: tag.colorHex))
                                        .frame(width: 12, height: 12)
                                    
                                    Text(tag.name)
                                    
                                    Spacer()
                                    
                                    if let id = tag.id, appState.selectedTagFilters.contains(id) {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.blue)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                
                // Clear filters
                if !appState.selectedTypeFilters.isEmpty || !appState.selectedTagFilters.isEmpty {
                    Section {
                        Button(role: .destructive) {
                            appState.clearSearch()
                            onApply()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Clear All Filters")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply()
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func toggleTypeFilter(_ type: AssetType) {
        if appState.selectedTypeFilters.contains(type) {
            appState.selectedTypeFilters.remove(type)
        } else {
            appState.selectedTypeFilters.insert(type)
        }
    }
    
    private func toggleTagFilter(_ tag: Tag) {
        guard let tagId = tag.id else { return }
        
        if appState.selectedTagFilters.contains(tagId) {
            appState.selectedTagFilters.remove(tagId)
        } else {
            appState.selectedTagFilters.insert(tagId)
        }
    }
}

#Preview {
    QuickTagSheet(appState: try! AppState(), onDone: {})
}
