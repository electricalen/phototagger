//
//  BrowseViewComponents.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

// MARK: - Browse Tag Search Bar

struct BrowseTagSearchBar: View {
    @Binding var searchText: String
    let onSubmit: () -> Void
    let onClear: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            
            TextField("Search by tag name...", text: $searchText)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(onSubmit)
            
            if !searchText.isEmpty {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
        .padding(.top, 8)
    }
}

// MARK: - Browse Selected Tags Bar

struct BrowseSelectedTagsBar: View {
    let selectedTags: [Tag]
    let onRemoveTag: (Tag) -> Void
    let onClearAll: () -> Void
    
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(selectedTags) { tag in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: tag.colorHex))
                            .frame(width: 8, height: 8)
                        
                        Text(tag.name)
                            .font(.subheadline.weight(.medium))
                        
                        Button {
                            onRemoveTag(tag)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(hex: tag.colorHex).opacity(0.15))
                    .foregroundStyle(Color(hex: tag.colorHex))
                    .clipShape(Capsule())
                }
                
                if selectedTags.count > 1 {
                    Button(action: onClearAll) {
                        Text("Clear All")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Browse Tag Suggestions

struct BrowseTagSuggestions: View {
    let tags: [Tag]
    let excludedTags: [Tag]
    let onTagSelected: (Tag) -> Void
    
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(tags.filter { tag in !excludedTags.contains(tag) }.prefix(8)) { tag in
                    Button {
                        onTagSelected(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: tag.colorHex))
                                .frame(width: 8, height: 8)
                            
                            Text(tag.name)
                                .font(.subheadline)
                            
                            if tag.isPinned {
                                Image(systemName: "star.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.tertiarySystemFill))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(.secondarySystemBackground))
        .scrollIndicators(.hidden)
    }
}

// MARK: - Browse Selection Toolbar

struct BrowseSelectionToolbar: View {
    let selectedCount: Int
    let onTag: () -> Void
    let onCancel: () -> Void
    
    var body: some View {
        HStack(spacing: 24) {
            Button(action: onTag) {
                VStack(spacing: 4) {
                    Image(systemName: "tag")
                        .font(.title2)
                    Text("Tag")
                        .font(.caption)
                }
            }
            .disabled(selectedCount == 0)
            
            Spacer()
            
            Text("\(selectedCount) selected")
                .font(.headline)
            
            Spacer()
            
            Button(action: onCancel) {
                VStack(spacing: 4) {
                    Image(systemName: "xmark.circle")
                        .font(.title2)
                    Text("Cancel")
                        .font(.caption)
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
    }
}

// MARK: - Browse Prompt View

struct BrowsePromptView: View {
    let taggedAssets: Int
    let tagCount: Int
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "tag.circle")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            
            VStack(spacing: 8) {
                Text("Search by Tags")
                    .font(.title2.weight(.semibold))
                
                Text("Type tag names above to find your photos")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            // Stats
            VStack(spacing: 4) {
                Text("\(taggedAssets) tagged photos")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Text("\(tagCount) tags available")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.top, 8)
        }
        .padding()
    }
}

// MARK: - Browse No Results View

struct BrowseNoResultsView: View {
    let onClearTags: () -> Void
    
    var body: some View {
        ContentUnavailableView {
            Label("No Photos Found", systemImage: "photo.on.rectangle.angled")
        } description: {
            Text("No photos match the selected tags")
        } actions: {
            Button("Clear Tags", action: onClearTags)
                .buttonStyle(.bordered)
        }
    }
}
