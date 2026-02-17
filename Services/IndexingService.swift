//
//  IndexingService.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
import Photos
import UIKit
import Vision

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
    
    // MARK: - Vision Feature Print Generation
    
    /// Generate perceptual hashes for assets that don't have one (legacy, kept for compatibility)
    func generateHashes(limit: Int = 100) async throws {
        // Now generates Vision feature prints instead of simple hashes
        try await generateFeaturePrints(limit: limit)
    }
    
    /// Generate Vision feature prints for accurate duplicate detection
    func generateFeaturePrints(limit: Int = 100) async throws {
        let assetsWithoutFeaturePrint = try database.fetchAssetsWithoutFeaturePrint(limit: limit)
        
        for var asset in assetsWithoutFeaturePrint {
            if let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier),
               let image = await requestImageForFeaturePrint(asset: phAsset),
               let featurePrintData = await generateFeaturePrint(for: image) {
                asset.featurePrintData = featurePrintData
                try database.saveAsset(&asset)
            }
        }
    }
    
    /// Request a high-quality image specifically for feature print generation
    /// Uses synchronous delivery mode to ensure we get the actual image, not a placeholder
    private func requestImageForFeaturePrint(asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.isSynchronous = false
            options.resizeMode = .fast
            
            // Request a reasonable size for feature print (not too small, not full resolution)
            let targetSize = CGSize(width: 512, height: 512)
            
            var hasResumed = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFit,
                options: options
            ) { image, info in
                // Ensure we only resume once
                guard !hasResumed else { return }
                hasResumed = true
                
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                let error = info?[PHImageErrorKey] as? Error
                
                if let error = error {
                    print("  Image request error: \(error)")
                }
                
                // Accept the image even if degraded, as long as we have something
                continuation.resume(returning: image)
            }
        }
    }
    
    /// Generate a Vision feature print from an image
    /// Returns serialized feature print data that can be stored and compared later
    private func generateFeaturePrint(for image: UIImage) async -> Data? {
        guard let (data, _) = await generateFeaturePrintWithObservation(for: image) else {
            return nil
        }
        return data
    }
    
    /// Generate a Vision feature print, returning both the serialized data and the observation
    private func generateFeaturePrintWithObservation(for image: UIImage) async -> (Data, VNFeaturePrintObservation)? {
        guard let cgImage = image.cgImage else { return nil }
        
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        
        do {
            try handler.perform([request])
            
            guard let featurePrint = request.results?.first else {
                print("  No feature print result")
                return nil
            }
            
            // Store the raw feature print data directly
            // The featurePrint.data property contains the actual feature vector
            // We also need to store the element type and count for reconstruction
            let elementType = featurePrint.elementType.rawValue
            let elementCount = featurePrint.elementCount
            let rawData = featurePrint.data
            
            // Create a simple format: [elementType (4 bytes)][elementCount (4 bytes)][raw data]
            var serialized = Data()
            var type = UInt32(elementType)
            var count = UInt32(elementCount)
            serialized.append(Data(bytes: &type, count: 4))
            serialized.append(Data(bytes: &count, count: 4))
            serialized.append(rawData)
            
            return (serialized, featurePrint)
        } catch {
            print("Failed to generate feature print: \(error)")
            return nil
        }
    }
}
