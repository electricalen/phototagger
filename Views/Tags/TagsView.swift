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
                                usageCount: tag.id.flatMap { tagUsageCounts[$0] } ?? 0,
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
                TagStatCard(
                    icon: "tag.fill",
                    value: "\(appState.tags.count)",
                    label: "Tags"
                )
                
                TagStatCard(
                    icon: "photo.fill",
                    value: "\(appState.statistics.taggedAssets)",
                    label: "Tagged"
                )
                
                TagStatCard(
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
                            usageCount: tag.id.flatMap { tagUsageCounts[$0] } ?? 0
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
        AnalyticsService.trackTagPinToggled(pinned: updatedTag.isPinned)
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

// MARK: - Tag Stat Card

private struct TagStatCard: View {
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

#Preview {
    TagsView(appState: try! AppState())
}
