//
//  BrowseViewComponents.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

// MARK: - Unified Search Bar (supports #tags and description search)

struct BrowseUnifiedSearchBar: View {
    @Binding var searchText: String
    let onClear: () -> Void
    var onCommit: (() -> Void)? = nil
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            
            TextField("Search photos... #tag or description", text: $searchText)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit {
                    onCommit?()
                }
            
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

// MARK: - Tag Autocomplete Suggestions

struct BrowseTagAutocompleteSuggestions: View {
    let tags: [Tag]
    let onTagSelected: (Tag) -> Void
    
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(tags.prefix(8)) { tag in
                    Button {
                        onTagSelected(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Text("#")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.blue)
                            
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
                        .background(Color.blue.opacity(0.1))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal)
    }
}

// MARK: - Browse Tag Search Bar (legacy, kept for compatibility)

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
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal)
    }
}

// MARK: - Browse Selection Toolbar

struct BrowseSelectionToolbar: View {
    let selectedCount: Int
    let onTag: () -> Void
    var onDelete: (() -> Void)? = nil
    let onCancel: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack(spacing: 0) {
                // Tag button
                Button(action: onTag) {
                    VStack(spacing: 4) {
                        Image(systemName: "tag")
                            .font(.title2)
                        Text("Tag")
                            .font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(selectedCount == 0)
                
                // Delete button
                if let onDelete {
                    Button(action: onDelete) {
                        VStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.title2)
                            Text("Delete")
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(.red)
                    }
                    .disabled(selectedCount == 0)
                }
                
                // Selected count in center
                Text("\(selectedCount) selected")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                
                // Cancel button
                Button(action: onCancel) {
                    VStack(spacing: 4) {
                        Image(systemName: "xmark.circle")
                            .font(.title2)
                        Text("Cancel")
                            .font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
        }
        .background(.ultraThinMaterial)
    }
}

// MARK: - Browse Prompt View (legacy)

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

// MARK: - Unified Prompt View (new)

struct BrowseUnifiedPromptView: View {
    let taggedAssets: Int
    let tagCount: Int
    let topTags: [Tag]
    let onTagSelected: (Tag) -> Void
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Search hints
                VStack(spacing: 16) {
                    Image(systemName: "magnifyingglass.circle")
                        .font(.system(size: 50))
                        .foregroundStyle(.blue.opacity(0.7))
                    
                    VStack(spacing: 8) {
                        Text("Search Your Photos")
                            .font(.title2.weight(.semibold))
                        
                        Text("Find photos by description or tags")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 32)
                
                // Search syntax hints
                VStack(alignment: .leading, spacing: 12) {
                    SearchHintRow(
                        icon: "text.quote",
                        example: "beach sunset",
                        description: "Search descriptions"
                    )
                    
                    SearchHintRow(
                        icon: "tag",
                        example: "#vacation",
                        description: "Filter by tag"
                    )
                    
                    SearchHintRow(
                        icon: "sparkles",
                        example: "#family beach",
                        description: "Combine both"
                    )
                }
                .padding(.horizontal, 32)
                
                // Top tags quick access
                if !topTags.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Popular Tags")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                        
                        FlowLayout(spacing: 8) {
                            ForEach(topTags.prefix(12)) { tag in
                                Button {
                                    onTagSelected(tag)
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(Color(hex: tag.colorHex))
                                            .frame(width: 8, height: 8)
                                        
                                        Text(tag.name)
                                            .font(.subheadline)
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
                    }
                }
                
                // Stats
                HStack(spacing: 24) {
                    StatBadge(value: taggedAssets, label: "tagged photos")
                    StatBadge(value: tagCount, label: "tags")
                }
                .padding(.top, 8)
            }
            .padding(.bottom, 32)
        }
    }
}

// MARK: - Search Hint Row

private struct SearchHintRow: View {
    let icon: String
    let example: String
    let description: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(.blue)
                .frame(width: 24)
            
            Text(example)
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.primary)
            
            Spacer()
            
            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Stat Badge

private struct StatBadge: View {
    let value: Int
    let label: String
    
    var body: some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
            
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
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

// MARK: - Browse Asset Row

import Photos

struct BrowseAssetRow: View {
    let asset: IndexedAsset
    let tags: [Tag]
    let highlightText: String
    let photoLibrary: PhotoLibraryService
    let isSelected: Bool
    let isSelectionMode: Bool
    
    @State private var thumbnail: UIImage?
    
    var body: some View {
        HStack(spacing: 12) {
            // Selection indicator
            if isSelectionMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? .blue : .secondary)
                    .font(.title3)
            }
            
            // Thumbnail
            ZStack {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(.systemGray5))
                        .frame(width: 56, height: 56)
                }
            }
            
            // Description and tags
            VStack(alignment: .leading, spacing: 4) {
                // Description with highlighted text
                if let description = asset.description, !description.isEmpty {
                    HighlightedText(text: description, highlight: highlightText)
                        .font(.subheadline)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("No description")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .italic()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                
                // Tags
                if !tags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(tags.prefix(4)) { tag in
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 6, height: 6)
                                Text(tag.name)
                                    .font(.caption2)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.systemGray6))
                            .clipShape(Capsule())
                        }
                        
                        if tags.count > 4 {
                            Text("+\(tags.count - 4)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        
                        Spacer()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(isSelected ? Color.blue.opacity(0.1) : Color.clear)
        .contentShape(Rectangle())
        .task {
            await loadThumbnail()
        }
    }
    
    private func loadThumbnail() async {
        guard thumbnail == nil else { return }
        
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [asset.localIdentifier], options: nil)
        guard let phAsset = fetchResult.firstObject else { return }
        
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.resizeMode = .fast
        options.isSynchronous = false
        
        let targetSize = CGSize(width: 112, height: 112) // 2x for retina
        
        let image = await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            var hasResumed = false
            PHImageManager.default().requestImage(
                for: phAsset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: options
            ) { image, info in
                // Only resume once - requestImage can call completion multiple times
                guard !hasResumed else { return }
                
                // Check if this is the final image (not degraded)
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !isDegraded || image != nil {
                    hasResumed = true
                    continuation.resume(returning: image)
                }
            }
        }
        
        if let image {
            self.thumbnail = image
        }
    }
}

// MARK: - Highlighted Text

struct HighlightedText: View {
    let text: String
    let highlight: String
    
    var body: some View {
        if highlight.isEmpty {
            Text(text)
        } else {
            highlightedAttributedString
        }
    }
    
    private var highlightedAttributedString: Text {
        let lowercaseText = text.lowercased()
        let lowercaseHighlight = highlight.lowercased()
        
        // Split highlight into words for multi-word highlighting
        let highlightWords = lowercaseHighlight
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
        
        guard !highlightWords.isEmpty else {
            return Text(text)
        }
        
        // Find all ranges to highlight
        var ranges: [Range<String.Index>] = []
        for word in highlightWords {
            var searchStart = lowercaseText.startIndex
            while let range = lowercaseText.range(of: word, range: searchStart..<lowercaseText.endIndex) {
                // Convert to original text indices
                let originalStart = text.index(text.startIndex, offsetBy: lowercaseText.distance(from: lowercaseText.startIndex, to: range.lowerBound))
                let originalEnd = text.index(text.startIndex, offsetBy: lowercaseText.distance(from: lowercaseText.startIndex, to: range.upperBound))
                ranges.append(originalStart..<originalEnd)
                searchStart = range.upperBound
            }
        }
        
        // Sort ranges by start position
        ranges.sort { $0.lowerBound < $1.lowerBound }
        
        // Merge overlapping ranges
        var mergedRanges: [Range<String.Index>] = []
        for range in ranges {
            if let last = mergedRanges.last, last.upperBound >= range.lowerBound {
                // Merge with previous range
                let newEnd = max(last.upperBound, range.upperBound)
                mergedRanges[mergedRanges.count - 1] = last.lowerBound..<newEnd
            } else {
                mergedRanges.append(range)
            }
        }
        
        // Build attributed text
        var result = Text("")
        var currentIndex = text.startIndex
        
        for range in mergedRanges {
            // Add text before highlight
            if currentIndex < range.lowerBound {
                result = result + Text(text[currentIndex..<range.lowerBound])
            }
            
            // Add highlighted text
            result = result + Text(text[range])
                .fontWeight(.semibold)
                .foregroundColor(.blue)
            
            currentIndex = range.upperBound
        }
        
        // Add remaining text
        if currentIndex < text.endIndex {
            result = result + Text(text[currentIndex..<text.endIndex])
        }
        
        return result
    }
}
