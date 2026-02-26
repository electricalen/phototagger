//
//  LibraryStatistics.swift
//  Phototagger
//
//  Created by dsawyer on 2/26/26.
//

import Foundation

/// Comprehensive statistics about the user's photo library
struct LibraryStatistics: Sendable {
    // MARK: - Basic Counts
    
    /// Total number of indexed assets
    let totalAssets: Int
    
    /// Number of assets with at least one tag
    let taggedAssets: Int
    
    /// Number of assets without any tags
    let untaggedAssets: Int
    
    /// Total number of tags created
    let totalTags: Int
    
    // MARK: - Media Type Breakdown
    
    /// Number of photos (mediaType == 1, excluding screenshots)
    let photoCount: Int
    
    /// Number of videos (mediaType == 2)
    let videoCount: Int
    
    /// Number of screenshots (mediaSubtypes contains screenshot flag)
    let screenshotCount: Int
    
    /// Number of Live Photos (mediaSubtypes contains Live Photo flag)
    let livePhotoCount: Int
    
    // MARK: - Favorites
    
    /// Number of favorited assets (from PhotoKit)
    let favoritedCount: Int
    
    /// Number of non-favorited assets
    var unfavoritedCount: Int {
        totalAssets - favoritedCount
    }
    
    // MARK: - Storage Usage
    
    /// Total storage used by photos in bytes
    let photoStorageBytes: Int64
    
    /// Total storage used by videos in bytes
    let videoStorageBytes: Int64
    
    /// Total storage used by all assets in bytes
    var totalStorageBytes: Int64 {
        photoStorageBytes + videoStorageBytes
    }
    
    // MARK: - Descriptions
    
    /// Number of assets with user-provided descriptions
    let withDescriptionCount: Int
    
    /// Number of assets without descriptions
    var withoutDescriptionCount: Int {
        totalAssets - withDescriptionCount
    }
    
    // MARK: - Formatted Helpers
    
    /// Formats bytes as a human-readable string (e.g., "1.2 GB")
    static func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
    
    var formattedPhotoStorage: String {
        Self.formatBytes(photoStorageBytes)
    }
    
    var formattedVideoStorage: String {
        Self.formatBytes(videoStorageBytes)
    }
    
    var formattedTotalStorage: String {
        Self.formatBytes(totalStorageBytes)
    }
    
    // MARK: - Default
    
    static let empty = LibraryStatistics(
        totalAssets: 0,
        taggedAssets: 0,
        untaggedAssets: 0,
        totalTags: 0,
        photoCount: 0,
        videoCount: 0,
        screenshotCount: 0,
        livePhotoCount: 0,
        favoritedCount: 0,
        photoStorageBytes: 0,
        videoStorageBytes: 0,
        withDescriptionCount: 0
    )
}
