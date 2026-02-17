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
    @Binding var saveToPhotos: Bool
    let onSave: () -> Void
    let onCancel: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    
    private var filteredTags: [Tag] {
        if searchText.isEmpty {
            return appState.tags
        }
        return appState.tags.filter { $0.name.localizedStandardContains(searchText) }
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Selected tags
                if !selectedTags.isEmpty {
                    Section("Selected Tags") {
                        FlowLayout(spacing: 8) {
                            ForEach(selectedTags) { tag in
                                TagChip(tag: tag) {
                                    selectedTags.removeAll { $0.id == tag.id }
                                }
                            }
                        }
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
                
                // Save option
                Section {
                    Toggle("Save to Photos", isOn: $saveToPhotos)
                } footer: {
                    Text("If disabled, the photo will only be tracked in Phototagger's database.")
                }
                
                // Pinned tags
                if !appState.pinnedTags.isEmpty {
                    Section("Favorites") {
                        FlowLayout(spacing: 8) {
                            ForEach(appState.pinnedTags.filter { tag in
                                !selectedTags.contains(where: { $0.id == tag.id })
                            }) { tag in
                                Button {
                                    selectedTags.append(tag)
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
                
                // All tags
                Section("All Tags") {
                    ForEach(filteredTags.filter { tag in
                        !selectedTags.contains(where: { $0.id == tag.id })
                    }) { tag in
                        Button {
                            selectedTags.append(tag)
                        } label: {
                            HStack {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 12, height: 12)
                                
                                Text(tag.name)
                                    .foregroundStyle(.primary)
                                
                                Spacer()
                                
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.blue)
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
