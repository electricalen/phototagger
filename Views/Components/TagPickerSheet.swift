//
//  TagPickerSheet.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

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
                // Add Tag option at the top
                if searchText.isEmpty {
                    Button {
                        showingCreateTag = true
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(.blue)
                            
                            Text("Add Tag")
                                .foregroundStyle(.blue)
                            
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                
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
                            .contentShape(Rectangle())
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
                                description: Text("Tap Add Tag to create your first tag")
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
                                .contentShape(Rectangle())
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
