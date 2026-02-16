//
//  TagsView.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

/// The tags management view
struct TagsView: View {
    @Bindable var appState: AppState
    @State private var showingCreateTag = false
    @State private var selectedTag: Tag?
    @State private var tagUsageCounts: [Int64: Int] = [:]
    @State private var searchText = ""
    
    private var filteredTags: [Tag] {
        if searchText.isEmpty {
            return appState.tags
        }
        return appState.tags.filter { $0.name.localizedStandardContains(searchText) }
    }
    
    private var groupedTags: [(String?, [Tag])] {
        let grouped = Dictionary(grouping: filteredTags) { $0.groupName }
        return grouped.sorted { ($0.key ?? "") < ($1.key ?? "") }
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Stats section
                statsSection
                
                // Pinned tags section
                if !appState.pinnedTags.isEmpty && searchText.isEmpty {
                    pinnedSection
                }
                
                // All tags by group
                ForEach(groupedTags, id: \.0) { group, tags in
                    Section(group ?? "Uncategorized") {
                        ForEach(tags) { tag in
                            TagRow(
                                tag: tag,
                                usageCount: tagUsageCounts[tag.id ?? 0] ?? 0,
                                onTap: { selectedTag = tag }
                            )
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    deleteTag(tag)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                
                                Button {
                                    togglePinned(tag)
                                } label: {
                                    Label(
                                        tag.isPinned ? "Unpin" : "Pin",
                                        systemImage: tag.isPinned ? "pin.slash" : "pin"
                                    )
                                }
                                .tint(.orange)
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search tags")
            .navigationTitle("Tags")
            .toolbar {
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
            .sheet(item: $selectedTag) { tag in
                TagDetailSheet(tag: tag, appState: appState)
            }
            .task {
                await loadTagUsage()
            }
            .refreshable {
                await appState.refreshTags()
                await loadTagUsage()
            }
        }
    }
    
    // MARK: - Stats Section
    
    private var statsSection: some View {
        Section {
            HStack(spacing: 16) {
                StatCard(
                    icon: "tag.fill",
                    value: "\(appState.tags.count)",
                    label: "Tags"
                )
                
                StatCard(
                    icon: "photo.fill",
                    value: "\(appState.statistics.taggedAssets)",
                    label: "Tagged"
                )
                
                StatCard(
                    icon: "questionmark.circle",
                    value: "\(appState.statistics.untaggedAssets)",
                    label: "Untagged"
                )
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .padding(.vertical, 8)
        }
    }
    
    // MARK: - Pinned Section
    
    private var pinnedSection: some View {
        Section("Pinned") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(appState.pinnedTags) { tag in
                        PinnedTagCard(
                            tag: tag,
                            usageCount: tagUsageCounts[tag.id ?? 0] ?? 0
                        ) {
                            selectedTag = tag
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
    }
    
    // MARK: - Actions
    
    private func loadTagUsage() async {
        do {
            tagUsageCounts = try appState.database.fetchTagUsageCounts()
        } catch {
            print("Error loading tag usage: \(error)")
        }
    }
    
    private func deleteTag(_ tag: Tag) {
        Task {
            try? await appState.deleteTag(tag)
            await loadTagUsage()
        }
    }
    
    private func togglePinned(_ tag: Tag) {
        var updatedTag = tag
        updatedTag.isPinned.toggle()
        Task {
            try? await appState.updateTag(updatedTag)
        }
    }
}

// MARK: - Tag Row

private struct TagRow: View {
    let tag: Tag
    let usageCount: Int
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color(hex: tag.colorHex))
                    .frame(width: 12, height: 12)
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(tag.name)
                            .font(.body)
                            .foregroundStyle(.primary)
                        
                        if tag.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                    }
                    
                    if let group = tag.groupName {
                        Text(group)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                Text("\(usageCount)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.tertiarySystemFill))
                    .clipShape(.capsule)
                
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pinned Tag Card

private struct PinnedTagCard: View {
    let tag: Tag
    let usageCount: Int
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Circle()
                        .fill(Color(hex: tag.colorHex))
                        .frame(width: 10, height: 10)
                    
                    Text(tag.name)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                
                Text("\(usageCount) photos")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .frame(minWidth: 100)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Stat Card

private struct StatCard: View {
    let icon: String
    let value: String
    let label: String
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.blue)
            
            Text(value)
                .font(.title2)
                .fontWeight(.bold)
            
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 12))
    }
}

// MARK: - Create Tag Sheet

struct CreateTagSheet: View {
    @Bindable var appState: AppState
    var onTagCreated: ((Tag) -> Void)?
    @Environment(\.dismiss) private var dismiss
    
    @State private var name = ""
    @State private var groupName = ""
    @State private var selectedColor = "#007AFF"
    @State private var isPinned = false
    @State private var didStripWhitespace = false
    
    private let colors = [
        "#007AFF", "#34C759", "#FF9500", "#FF2D55",
        "#AF52DE", "#5856D6", "#FF3B30", "#00C7BE"
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tag name", text: $name)
                        .onChange(of: name) { _, newValue in
                            let sanitized = sanitizedTagName(newValue)
                            if sanitized != newValue {
                                name = sanitized
                                didStripWhitespace = true
                            }
                        }
                    TextField("Group (optional)", text: $groupName)
                    
                    if didStripWhitespace {
                        Text("Tags cannot include spaces. We'll remove them as you type.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                        ForEach(colors, id: \.self) { color in
                            Circle()
                                .fill(Color(hex: color))
                                .frame(width: 44, height: 44)
                                .overlay {
                                    if selectedColor == color {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.white)
                                            .fontWeight(.bold)
                                    }
                                }
                                .onTapGesture {
                                    selectedColor = color
                                }
                        }
                    }
                    .padding(.vertical, 8)
                }
                
                Section {
                    Toggle("Pin to favorites", isOn: $isPinned)
                }
            }
            .navigationTitle("New Tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        createTag()
                    }
                    .disabled(sanitizedTagName(name).isEmpty)
                }
            }
        }
    }
    
    private func createTag() {
        Task {
            let group = groupName.trimmingCharacters(in: .whitespaces)
            if let newTag = try? await appState.createTag(
                name: sanitizedTagName(name),
                groupName: group.isEmpty ? nil : group,
                colorHex: selectedColor,
                isPinned: isPinned
            ) {
                onTagCreated?(newTag)
            }
            dismiss()
        }
    }

    private func sanitizedTagName(_ name: String) -> String {
        name.filter { !$0.isWhitespace }
    }
}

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
                                    PhotoThumbnail(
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

// MARK: - Photo Thumbnail

private struct PhotoThumbnail: View {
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

#Preview {
    TagsView(appState: try! AppState())
}
