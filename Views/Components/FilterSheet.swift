//
//  FilterSheet.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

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
