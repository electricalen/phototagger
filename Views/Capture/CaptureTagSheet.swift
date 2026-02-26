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
    @Binding var selectedType: AssetType
    @Binding var descriptionText: String
    let onSave: () -> Void
    let onCancel: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isDescriptionFocused: Bool
    @State private var searchText = ""
    
    private var filteredTags: [Tag] {
        if searchText.isEmpty {
            return appState.tags
        }
        return appState.tags.filter { $0.name.localizedStandardContains(searchText) }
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
                
                // Type selection
                Section("Type") {
                    Picker("Type", selection: $selectedType) {
                        ForEach(AssetType.allCases) { type in
                            Label(type.displayName, systemImage: type.icon)
                                .tag(type)
                        }
                    }
                    .pickerStyle(.menu)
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
            .searchable(text: $searchText, prompt: "Search tags")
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
        }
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

