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
        var insertionError: Error?
        
        fetchResult.enumerateObjects { [weak self] asset, _, _ in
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
                do {
                    try self.database.insertAssets(batchToInsert)
                } catch {
                    insertionError = error
                }
            }
            
            processed += 1
            if processed % 100 == 0 {
                self.onProgress?(processed, total)
            }
        }
        
        // Insert remaining batch
        if !batch.isEmpty {
            try database.insertAssets(batch)
        }
        
        if let insertionError {
            throw insertionError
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
        
        // Get existing identifiers to avoid inserting duplicates
        // (fetchAssets(after:) returns both new AND modified assets)
        let existingAssets = try database.fetchAllAssets()
        let existingIdentifiers = Set(existingAssets.map { $0.localIdentifier })
        
        var batch: [IndexedAsset] = []
        var insertionError: Error?
        
        fetchResult.enumerateObjects { [weak self] asset, _, _ in
            guard let self = self else { return }
            
            // Skip assets that already exist in the database
            // (they would have been updated by syncModifiedPhotos)
            if existingIdentifiers.contains(asset.localIdentifier) {
                processed += 1
                return
            }
            
            let indexedAsset = self.photoLibrary.createIndexedAsset(from: asset)
            batch.append(indexedAsset)
            
            if batch.count >= self.batchSize {
                let batchToInsert = batch
                batch = []
                do {
                    try self.database.insertAssets(batchToInsert)
                } catch {
                    insertionError = error
                }
            }
            
            processed += 1
        }
        
        if !batch.isEmpty {
            try database.insertAssets(batch)
        }
        
        if let insertionError {
            throw insertionError
        }
        
        onProgress?(total, total)
    }
    
    // MARK: - Sync Deletions
    
    /// Remove assets from our database that no longer exist in the photo library
    func syncDeletions() async throws -> Int {
        let libraryIdentifiers = photoLibrary.getAllLocalIdentifiers()
        return try database.deleteAssets(notIn: libraryIdentifiers)
    }
    
    // MARK: - Sync Modifications
    
    /// Updates indexed assets whose underlying PHAsset has been modified since indexing
    /// Returns the number of assets that were updated
    @discardableResult
    func syncModifiedPhotos() async throws -> Int {
        let indexedAssets = try database.fetchAllAssets()
        guard !indexedAssets.isEmpty else { return 0 }
        
        // Batch fetch PHAssets for all indexed identifiers
        let identifiers = indexedAssets.map { $0.localIdentifier }
        let fetchResult = photoLibrary.fetchAssets(identifiers: identifiers)
        
        // Create a map of localIdentifier to PHAsset for quick lookup
        var phAssetMap: [String: PHAsset] = [:]
        fetchResult.enumerateObjects { asset, _, _ in
            phAssetMap[asset.localIdentifier] = asset
        }
        
        var updatedCount = 0
        
        for var indexedAsset in indexedAssets {
            guard let phAsset = phAssetMap[indexedAsset.localIdentifier] else {
                // Asset no longer exists - will be handled by syncDeletions
                continue
            }
            
            // Check if the photo was modified after it was indexed
            // Also check if favorite status changed
            let favoriteChanged = indexedAsset.isFavorite != phAsset.isFavorite
            let wasModified = if let phModDate = phAsset.modificationDate,
                                 let indexedModDate = indexedAsset.modificationDate {
                phModDate > indexedModDate
            } else {
                false
            }
            
            if wasModified || favoriteChanged {
                // Check if the image content actually changed by comparing dimensions
                // iOS Photos updates modificationDate for metadata-only changes (albums, iCloud sync, etc.)
                // We only want to clear hashes if the actual image content changed
                let contentChanged = indexedAsset.pixelWidth != phAsset.pixelWidth ||
                                     indexedAsset.pixelHeight != phAsset.pixelHeight
                
                // Update the indexed asset with current metadata
                indexedAsset.modificationDate = phAsset.modificationDate
                indexedAsset.pixelWidth = phAsset.pixelWidth
                indexedAsset.pixelHeight = phAsset.pixelHeight
                indexedAsset.duration = phAsset.duration
                indexedAsset.mediaSubtypes = Int(phAsset.mediaSubtypes.rawValue)
                indexedAsset.isFavorite = phAsset.isFavorite
                
                // Clear hashes only if image content actually changed (dimensions changed)
                if contentChanged {
                    print("[IndexingService] Content changed for asset \(indexedAsset.localIdentifier) - clearing hashes")
                    indexedAsset.perceptualHash = nil
                    indexedAsset.featurePrintData = nil
                    indexedAsset.pHashDCT = nil
                }
                
                try database.saveAsset(&indexedAsset)
                updatedCount += 1
            }
        }
        
        return updatedCount
    }
    
    // MARK: - Caption Sync
    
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
    func generateHashes(limit: Int = 100, onProgress: ((Int, Int) -> Void)? = nil) async throws {
        // Generates both Vision feature prints and DCT-based pHash
        try await generateFeaturePrints(limit: limit, onProgress: onProgress)
    }
    
    /// Generate Vision feature prints and pHash for accurate duplicate detection
    /// This method generates BOTH hash types for each asset that's missing either one
    func generateFeaturePrints(limit: Int = 100, onProgress: ((Int, Int) -> Void)? = nil) async throws {
        // Fetch assets missing any hash type (Vision OR pHash)
        let assetsNeedingHashes = try database.fetchAssetsWithoutAnyHash(limit: limit)
        
        print("[IndexingService] Found \(assetsNeedingHashes.count) assets needing hash generation")
        
        let totalCount = assetsNeedingHashes.count
        var processedCount = 0
        onProgress?(processedCount, totalCount)
        for var asset in assetsNeedingHashes {
            try Task.checkCancellation()
            if let phAsset = photoLibrary.fetchAsset(identifier: asset.localIdentifier),
               let image = await requestImageForFeaturePrint(asset: phAsset) {
                
                var updated = false
                
                // Generate Vision feature print if missing
                if asset.featurePrintData == nil {
                    if let featurePrintData = await generateFeaturePrint(for: image) {
                        asset.featurePrintData = featurePrintData
                        updated = true
                    }
                }
                
                // Generate DCT-based pHash if missing
                if asset.pHashDCT == nil {
                    if let pHash = generatePHashDCT(for: image) {
                        asset.pHashDCT = pHash
                        updated = true
                    }
                }
                
                if updated {
                    try database.saveAsset(&asset)
                }
            }
            processedCount += 1
            if processedCount % 5 == 0 || processedCount == totalCount {
                onProgress?(processedCount, totalCount)
            }
        }
        
        print("[IndexingService] Generated hashes for \(processedCount) assets")
    }
    
    // MARK: - pHash (Perceptual Hash via DCT) Implementation
    
    /// Generate a 64-bit perceptual hash using Discrete Cosine Transform (DCT)
    /// This is the classic pHash algorithm that's robust against resizing, compression, and minor edits
    private func generatePHashDCT(for image: UIImage) -> String? {
        guard let cgImage = image.cgImage else { return nil }
        
        // Step 1: Resize to 32x32 grayscale
        let size = 32
        let colorSpace = CGColorSpaceCreateDeviceGray()
        var pixels = [UInt8](repeating: 0, count: size * size)
        
        guard let context = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
        
        // Step 2: Convert to Double array for DCT
        var matrix = [[Double]](repeating: [Double](repeating: 0, count: size), count: size)
        for y in 0..<size {
            for x in 0..<size {
                matrix[y][x] = Double(pixels[y * size + x])
            }
        }
        
        // Step 3: Apply 2D DCT
        let dctMatrix = dct2D(matrix)
        
        // Step 4: Extract top-left 8x8 (low frequencies only, excluding DC component)
        var lowFreq = [Double]()
        for y in 0..<8 {
            for x in 0..<8 {
                if y == 0 && x == 0 { continue } // Skip DC component
                lowFreq.append(dctMatrix[y][x])
            }
        }
        
        // Step 5: Calculate median of low frequency values
        let sorted = lowFreq.sorted()
        let median = sorted[sorted.count / 2]
        
        // Step 6: Generate hash: 1 if above median, 0 if below
        var hash: UInt64 = 0
        var bitPosition = 0
        for y in 0..<8 {
            for x in 0..<8 {
                if y == 0 && x == 0 { continue } // Skip DC component
                if dctMatrix[y][x] > median {
                    hash |= (1 << bitPosition)
                }
                bitPosition += 1
                if bitPosition >= 64 { break }
            }
            if bitPosition >= 64 { break }
        }
        
        // Return as 16-character hex string (64 bits = 16 hex digits)
        return String(format: "%016llx", hash)
    }
    
    /// Apply 2D Discrete Cosine Transform to a matrix
    private func dct2D(_ matrix: [[Double]]) -> [[Double]] {
        let n = matrix.count
        var result = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        
        // Apply 1D DCT to rows
        var temp = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        for i in 0..<n {
            temp[i] = dct1D(matrix[i])
        }
        
        // Apply 1D DCT to columns
        for j in 0..<n {
            var column = [Double](repeating: 0, count: n)
            for i in 0..<n {
                column[i] = temp[i][j]
            }
            let dctColumn = dct1D(column)
            for i in 0..<n {
                result[i][j] = dctColumn[i]
            }
        }
        
        return result
    }
    
    /// Apply 1D Discrete Cosine Transform to an array
    private func dct1D(_ input: [Double]) -> [Double] {
        let n = input.count
        var output = [Double](repeating: 0, count: n)
        let factor = Double.pi / Double(n)
        
        for k in 0..<n {
            var sum = 0.0
            for i in 0..<n {
                sum += input[i] * cos(factor * (Double(i) + 0.5) * Double(k))
            }
            // Apply normalization
            let alpha = k == 0 ? sqrt(1.0 / Double(n)) : sqrt(2.0 / Double(n))
            output[k] = alpha * sum
        }
        
        return output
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
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                let error = info?[PHImageErrorKey] as? Error
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                
                guard !hasResumed else { return }
                
                if let error = error {
                    print("  Image request error: \(error)")
                    hasResumed = true
                    continuation.resume(returning: nil)
                    return
                }
                
                if cancelled {
                    hasResumed = true
                    continuation.resume(returning: nil)
                    return
                }
                
                if !isDegraded {
                    hasResumed = true
                    continuation.resume(returning: image)
                    return
                }
                
                if image == nil {
                    hasResumed = true
                    continuation.resume(returning: nil)
                }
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
