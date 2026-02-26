//
//  TagChip.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import SwiftUI

// MARK: - Tag Chip

/// A removable tag chip showing the tag name with a remove button
struct TagChip: View {
    let tag: Tag
    let onRemove: () -> Void
    
    var body: some View {
        HStack(spacing: 4) {
            Text(tag.name)
                .font(.caption)
            
            Image(systemName: "xmark.circle.fill")
                .font(.caption)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(hex: tag.colorHex).opacity(0.2))
        .foregroundStyle(Color(hex: tag.colorHex))
        .clipShape(.capsule)
        .contentShape(.capsule)
        .onTapGesture {
            onRemove()
        }
    }
}
