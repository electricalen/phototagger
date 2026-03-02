//
//  PhotoLibraryService.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
import Photos
import PhotosUI
import UIKit

/// Service for interacting with the system Photos library via PhotoKit
@MainActor
final class PhotoLibraryService: NSObject, Sendable {
    enum PhotoLibraryError: Error {
        case encodingFailed
    }
    
    /// The current authorization status
    private(set) var authorizationStatus: PHAuthorizationStatus = .notDetermined
    
    /// Whether we have full or limited access
    var hasFullAccess: Bool {
        authorizationStatus == .authorized
    }
    
    var hasLimitedAccess: Bool {
        authorizationStatus == .limited
    }
    
    var hasAnyAccess: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }
    
    /// Callback for when the library changes
    var onLibraryChange: (() -> Void)?

    private var isObservingChanges = false
    
    override init() {
        super.init()
        updateAuthorizationStatus()
    }
    
    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }
    
    private func updateAuthorizationStatus() {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }
    
    // MARK: - Authorization
    
    /// Request authorization to access the photo library
    func requestAuthorization() async -> PHAuthorizationStatus {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        authorizationStatus = status
        if hasAnyAccess {
            startObservingLibraryChanges()
        }
        return status
    }

    func startObservingLibraryChanges() {
        guard !isObservingChanges else { return }
        PHPhotoLibrary.shared().register(self)
        isObservingChanges = true
    }

    func stopObservingLibraryChanges() {
        guard isObservingChanges else { return }
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
        isObservingChanges = false
    }
    
    /// Present the limited library picker to add more photos
    func presentLimitedLibraryPicker(from viewController: UIViewController) {
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: viewController)
    }
    
    // MARK: - Fetching Assets
    
    /// Fetch all assets from the photo library
    func fetchAllAssets() -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.includeHiddenAssets = false
        return PHAsset.fetchAssets(with: options)
    }
    
    /// Fetch assets with specific media type
    func fetchAssets(mediaType: PHAssetMediaType) -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType = %d", mediaType.rawValue)
        return PHAsset.fetchAssets(with: options)
    }
    
    /// Fetch screenshots
    func fetchScreenshots() -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue)
        return PHAsset.fetchAssets(with: options)
    }
    
    /// Fetch assets by local identifiers
    func fetchAssets(identifiers: [String]) -> PHFetchResult<PHAsset> {
        PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
    }
    
    /// Fetch a single asset by identifier
    func fetchAsset(identifier: String) -> PHAsset? {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        return result.firstObject
    }
    
    /// Fetch assets created after a specific date
    func fetchAssets(after date: Date) -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "creationDate > %@", date as NSDate)
        return PHAsset.fetchAssets(with: options)
    }
    
    /// Fetch large videos (over specified size in MB)
    func fetchLargeVideos(overMB: Int = 100) -> [PHAsset] {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType = %d", PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: options)
        
        var largeVideos: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            let assetResources = PHAssetResource.assetResources(for: asset)
            for resource in assetResources {
                if let fileSize = resource.value(forKey: "fileSize") as? Int64 {
                    if fileSize > Int64(overMB * 1024 * 1024) {
                        largeVideos.append(asset)
                        break
                    }
                }
            }
        }
        
        return largeVideos
    }
    
    // MARK: - Thumbnails
    
    /// Request a thumbnail image for an asset
    /// Wait for the high-quality (non-degraded) image, with a timeout fallback
    func requestThumbnail(
        for asset: PHAsset,
        targetSize: CGSize,
        contentMode: PHImageContentMode = .aspectFill
    ) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.resizeMode = .fast
            
            var hasResumed = false
            
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: contentMode,
                options: options
            ) { image, info in
                // Ensure we only resume the continuation once
                guard !hasResumed else { return }
                hasResumed = true
                continuation.resume(returning: image)
            }
        }
    }
    
    /// Request a full-size image for an asset
    func requestFullSizeImage(for asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.isSynchronous = false
            
            var hasResumed = false
            
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { image, info in
                // Ensure we only resume the continuation once
                guard !hasResumed else { return }
                hasResumed = true
                continuation.resume(returning: image)
            }
        }
    }
    
    // MARK: - Asset Operations
    
    /// Delete assets (requires user confirmation via system dialog)
    func deleteAssets(_ assets: [PHAsset]) async throws {
        let identifiers = assets.map { $0.localIdentifier }
        try await Self.performAssetDeletion(identifiers: identifiers)
    }

    /// Runs performChanges outside @MainActor so the closure is not
    /// implicitly @MainActor-isolated (PHPhotoLibrary runs it on a background queue).
    private nonisolated static func performAssetDeletion(identifiers: [String]) async throws {
        let _: Void = try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
                PHAssetChangeRequest.deleteAssets(fetchResult)
            }, completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume()
                }
            })
        }
    }
    
    /// Save an image to the photo library
    func saveImage(_ image: UIImage) async throws -> String? {
        guard let imageData = image.jpegData(compressionQuality: 0.9) ?? image.pngData() else {
            throw PhotoLibraryError.encodingFailed
        }

        return try await Self.saveImageDataToPhotoLibrary(imageData)
    }

    private nonisolated static func saveImageDataToPhotoLibrary(_ imageData: Data) async throws -> String? {
        try await withCheckedThrowingContinuation { continuation in
            nonisolated(unsafe) var localIdentifier: String?

            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: imageData, options: nil)
                localIdentifier = request.placeholderForCreatedAsset?.localIdentifier
            }) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                if success {
                    continuation.resume(returning: localIdentifier)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
    
    // MARK: - Indexing Helpers
    
    /// Convert a PHAsset to an IndexedAsset for database storage
    func createIndexedAsset(from phAsset: PHAsset) -> IndexedAsset {
        IndexedAsset(
            localIdentifier: phAsset.localIdentifier,
            creationDate: phAsset.creationDate,
            modificationDate: phAsset.modificationDate,
            mediaType: phAsset.mediaType.rawValue,
            mediaSubtypes: Int(phAsset.mediaSubtypes.rawValue),
            pixelWidth: phAsset.pixelWidth,
            pixelHeight: phAsset.pixelHeight,
            duration: phAsset.duration,
            isFavorite: phAsset.isFavorite,
            indexedAt: Date()
        )
    }
    
    /// Get all local identifiers from the photo library
    func getAllLocalIdentifiers() -> Set<String> {
        let fetchResult = fetchAllAssets()
        var identifiers = Set<String>()
        fetchResult.enumerateObjects { asset, _, _ in
            identifiers.insert(asset.localIdentifier)
        }
        return identifiers
    }
}

// MARK: - PHPhotoLibraryChangeObserver

extension PhotoLibraryService: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            onLibraryChange?()
        }
    }
}
