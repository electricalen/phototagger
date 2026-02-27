//
//  CaptureTagSheet.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

// MARK: - Capture Tag Sheet

struct CaptureTagSheet: View {
    @Bindable var appState: AppState
    @Binding var selectedTags: [Tag]
    @Binding var descriptionText: String
    let onSave: () -> Void
    let onCancel: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isDescriptionFocused: Bool
    @State private var searchText = ""
    @State private var showingCreateTag = false

    private var filteredTags: [Tag] {
        if searchText.isEmpty {
            return appState.tags
        }
        return appState.tags.filter { $0.name.localizedStandardContains(searchText) }
    }

    private var searchMatchesExactTag: Bool {
        let sanitized = sanitizedTagName(searchText).lowercased()
        return appState.tags.contains { $0.name.lowercased() == sanitized }
    }

    private func toggleTag(_ tag: Tag) {
        if let index = selectedTags.firstIndex(where: { $0.id == tag.id }) {
            selectedTags.remove(at: index)
        } else {
            selectedTags.append(tag)
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Description
                Section("Description") {
                    TextField("Add a description...", text: $descriptionText)
                        .focused($isDescriptionFocused)
                        .submitLabel(.done)
                        .onSubmit {
                            isDescriptionFocused = false
                        }
                }
                
                // Pinned tags
                if !appState.pinnedTags.isEmpty {
                    Section("Favorites") {
                        FlowLayout(spacing: 8) {
                            ForEach(appState.pinnedTags, id: \.id) { tag in
                                let isSelected = selectedTags.contains(where: { $0.id == tag.id })
                                CaptureTagChipView(
                                    tag: tag,
                                    isSelected: isSelected,
                                    onTap: { toggleTag(tag) }
                                )
                                .id(tag.id)
                            }
                        }
                    }
                }
                
                // Add tag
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

                // Quick create when search doesn't match an existing tag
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

                        if searchText.contains(where: { $0.isWhitespace }) {
                            Text("Spaces are removed from tag names.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // All tags
                Section("All Tags") {
                    ForEach(filteredTags) { tag in
                        let isSelected = selectedTags.contains(where: { $0.id == tag.id })
                        Button {
                            toggleTag(tag)
                        } label: {
                            HStack {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 12, height: 12)
                                
                                Text(tag.name)
                                    .foregroundStyle(.primary)
                                
                                Spacer()
                                
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.blue)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search or create tags")
            .navigationTitle("Tag Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave()
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingCreateTag) {
                CreateTagSheet(appState: appState, onTagCreated: { newTag in
                    selectedTags.append(newTag)
                })
            }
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
                selectedTags.append(newTag)
                searchText = ""
            }
        }
    }

    private func sanitizedTagName(_ name: String) -> String {
        name.filter { !$0.isWhitespace }
    }
}
// MARK: - Capture Tag Chip View

private struct CaptureTagChipView: View {
    let tag: Tag
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        HStack(spacing: 4) {
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption2)
            }
            Text(tag.name)
                .font(.caption)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(hex: tag.colorHex).opacity(isSelected ? 0.4 : 0.2))
        .foregroundStyle(Color(hex: tag.colorHex))
        .clipShape(.capsule)
        .contentShape(.capsule)
        .onTapGesture {
            onTap()
        }
    }
}

