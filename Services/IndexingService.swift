//
//  IndexingService.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
import Photos
import UIKit
import CryptoKit

/// Service responsible for indexing photos from the system library into our database
@MainActor
final class IndexingService {
    
    private let database: AppDatabase
    private let photoLibrary: PhotoLibraryService
    
    /// Progress callback: (processed, total)
    var onProgress: ((Int, Int) -> Void)?
    
    /// Whether indexing is currently in progress
    private(set) var isIndexing = false
    
    /// The batch size for indexing operations
    private let batchSize = 200
    
    init(database: AppDatabase, photoLibrary: PhotoLibraryService) {
        self.database = database
        self.photoLibrary = photoLibrary
    }
    
    // MARK: - Full Index
    
    /// Perform a full index of the photo library
    func performFullIndex() async throws {
        guard !isIndexing else { return }
        isIndexing = true
        defer { isIndexing = false }
        
        let fetchResult = photoLibrary.fetchAllAssets()
        let total = fetchResult.count
        var processed = 0
        
        // Get existing identifiers to avoid re-indexing
        let assets = try database.fetchAllAssets()
        let existingIdentifiers = Set(assets.map { $0.localIdentifier })
        
        // Process in batches
        var batch: [IndexedAsset] = []
        
        fetchResult.enumerateObjects { [weak self] asset, index, _ in
            guard let self = self else { return }
            
            // Skip already indexed assets
            if existingIdentifiers.contains(asset.localIdentifier) {
                processed += 1
                return
            }
            
            let indexedAsset = self.photoLibrary.createIndexedAsset(from: asset)
            batch.append(indexedAsset)
            
            // Insert batch when full
            if batch.count >= self.batchSize {
                let batchToInsert = batch
                batch = []
                
                Task { @MainActor [weak self] in
                    try? self?.database.insertAssets(batchToInsert)
                }
            }
            
            processed += 1
            if processed % 100 == 0 {
                Task { @MainActor [weak self] in
                    self?.onProgress?(processed, total)
                }
            }
        }
        
        // Insert remaining batch
        if !batch.isEmpty {
            try database.insertAssets(batch)
        }
        
        onProgress?(total, total)
    }
    
    // MARK: - Incremental Index
    
    /// Index only new assets since the last index date
    func performIncrementalIndex(since lastIndexDate: Date) async throws {
        guard !isIndexing else { return }
        isIndexing = true
        defer { isIndexing = false }
        
        let fetchResult = photoLibrary.fetchAssets(after: lastIndexDate)
        let total = fetchResult.count
        var processed = 0
        
        var batch: [IndexedAsset] = []
        
        fetchResult.enumerateObjects { [weak self] asset, _, _ in
            guard let self = self else { return }
            
            let indexedAsset = self.photoLibrary.createIndexedAsset(from: asset)
            batch.append(indexedAsset)
            
            if batch.count >= self.batchSize {
                let batchToInsert = batch
                batch = []
                
                Task { @MainActor [weak self] in
                    try? self?.database.insertAssets(batchToInsert)
                }
            }
            
            processed += 1
        }
        
        if !batch.isEmpty {
            try database.insertAssets(batch)
        }
        
        onProgress?(total, total)
    }
    
    // MARK: - Sync Deletions
    
    /// Remove assets from our database that no longer exist in the photo library
    func syncDeletions() async throws -> Int {
        let libraryIdentifiers = photoLibrary.getAllLocalIdentifiers()
        return try database.deleteAssets(notIn: libraryIdentifiers)
    }
    
    // MARK: - Smart Rules Processing
    
    /// Apply smart rules to an asset
    func applySmartRules(to asset: inout IndexedAsset) async throws {
        let rules = try database.fetchAllSmartRules()
        
        for rule in rules where rule.isEnabled {
            let matches = evaluateRule(rule, for: asset)
            
            if matches {
                // Apply assigned type
                if let assignedType = rule.assignedAssetType {
                    asset.assetType = assignedType
                    try database.saveAsset(&asset)
                }
                
                // Apply assigned tags
                if let assetId = asset.id, !rule.assignedTagIds.isEmpty {
                    try database.assignTags(rule.assignedTagIds, toAsset: assetId)
                }
            }
        }
    }
    
    private func evaluateRule(_ rule: SmartRule, for asset: IndexedAsset) -> Bool {
        switch rule.conditionType {
        case .isScreenshot:
            return asset.isScreenshot
            
        case .fromCamera:
            // Check if not a screenshot and is a photo
            return asset.isPhoto && !asset.isScreenshot
            
        case .mediaType:
            if rule.conditionValue == "video" {
                return asset.isVideo
            } else if rule.conditionValue == "photo" {
                return asset.isPhoto
            }
            return false
            
        case .containsText:
            // OCR would be implemented here - for now return false
            // This would require Vision framework integration
            return false
        }
    }
    
    // MARK: - Perceptual Hash Generation
    
    /// Generate perceptual hashes for assets that don't have one
    func generateHashes(limit: Int = 100) async throws {
        let assetsWithoutHash = try database.fetchAssetsWithoutHash(limit: limit)
        
        for var asset in assetsWithoutHash {
            if let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier),
               let image = await photoLibrary.requestThumbnail(for: phAsset, targetSize: CGSize(width: 64, height: 64)),
               let hash = generatePerceptualHash(for: image) {
                asset.perceptualHash = hash
                try database.saveAsset(&asset)
            }
        }
    }
    
    /// Generate a simple perceptual hash from an image
    private func generatePerceptualHash(for image: UIImage) -> String? {
        guard let cgImage = image.cgImage else { return nil }
        
        // Resize to 8x8 grayscale
        let size = CGSize(width: 8, height: 8)
        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        defer { UIGraphicsEndImageContext() }
        
        guard let context = UIGraphicsGetCurrentContext() else { return nil }
        
        context.draw(cgImage, in: CGRect(origin: .zero, size: size))
        
        guard let resizedImage = UIGraphicsGetImageFromCurrentImageContext(),
              let resizedCGImage = resizedImage.cgImage else { return nil }
        
        // Get pixel data
        guard let dataProvider = resizedCGImage.dataProvider,
              let data = dataProvider.data,
              let bytes = CFDataGetBytePtr(data) else { return nil }
        
        let bytesPerPixel = resizedCGImage.bitsPerPixel / 8
        let bytesPerRow = resizedCGImage.bytesPerRow
        
        var pixels: [UInt8] = []
        for y in 0..<8 {
            for x in 0..<8 {
                let offset = y * bytesPerRow + x * bytesPerPixel
                // Convert to grayscale using luminance
                let r = Double(bytes[offset])
                let g = Double(bytes[offset + 1])
                let b = Double(bytes[offset + 2])
                let gray = UInt8(0.299 * r + 0.587 * g + 0.114 * b)
                pixels.append(gray)
            }
        }
        
        // Calculate average
        let average = pixels.reduce(0, { $0 + Int($1) }) / pixels.count
        
        // Generate hash: 1 if pixel > average, 0 otherwise
        var hash: UInt64 = 0
        for (index, pixel) in pixels.enumerated() {
            if pixel > UInt8(average) {
                hash |= (1 << index)
            }
        }
        
        return String(hash, radix: 16)
    }
}
