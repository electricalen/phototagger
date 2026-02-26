//
//  IndexedAsset.swift
//  Phototagger
//
//  Created by dsawyer on 2/16/26.
//

import Foundation
@preconcurrency import GRDB

/// Represents a photo asset indexed in our local database
/// Maps to PHAsset.localIdentifier for PhotoKit integration
struct IndexedAsset: Codable, Identifiable, Hashable, Sendable {
    var id: Int64?
    var localIdentifier: String
    var creationDate: Date?
    var modificationDate: Date?
    var mediaType: Int // PHAssetMediaType raw value
    var mediaSubtypes: Int // PHAssetMediaSubtype raw value
    var pixelWidth: Int
    var pixelHeight: Int
    var duration: Double // For videos
    var assetType: AssetType
    var fileSize: Int64?
    var perceptualHash: String?
    /// Vision framework feature print data for accurate duplicate detection
    var featurePrintData: Data?
    /// DCT-based perceptual hash (pHash) for fast duplicate detection
    var pHashDCT: String?
    /// User-provided description for this photo
    var description: String?
    /// Whether this asset is marked as a favorite in Photos
    var isFavorite: Bool
    var indexedAt: Date
    var needsReindex: Bool
    
    init(
        id: Int64? = nil,
        localIdentifier: String,
        creationDate: Date? = nil,
        modificationDate: Date? = nil,
        mediaType: Int = 1,
        mediaSubtypes: Int = 0,
        pixelWidth: Int = 0,
        pixelHeight: Int = 0,
        duration: Double = 0,
        assetType: AssetType = .general,
        fileSize: Int64? = nil,
        perceptualHash: String? = nil,
        featurePrintData: Data? = nil,
        pHashDCT: String? = nil,
        description: String? = nil,
        isFavorite: Bool = false,
        indexedAt: Date = Date(),
        needsReindex: Bool = false
    ) {
        self.id = id
        self.localIdentifier = localIdentifier
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.mediaType = mediaType
        self.mediaSubtypes = mediaSubtypes
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.duration = duration
        self.assetType = assetType
        self.fileSize = fileSize
        self.perceptualHash = perceptualHash
        self.featurePrintData = featurePrintData
        self.pHashDCT = pHashDCT
        self.description = description
        self.isFavorite = isFavorite
        self.indexedAt = indexedAt
        self.needsReindex = needsReindex
    }
    
    var isScreenshot: Bool {
        // PHAssetMediaSubtype.photoScreenshot = 2
        (mediaSubtypes & 2) != 0
    }
    
    var isVideo: Bool {
        // PHAssetMediaType.video = 2
        mediaType == 2
    }
    
    var isPhoto: Bool {
        // PHAssetMediaType.image = 1
        mediaType == 1
    }
}

// MARK: - GRDB Conformance

extension IndexedAsset: FetchableRecord, PersistableRecord {
    static let databaseTableName = "indexed_assets"
    
    enum Columns {
        static let id = Column(CodingKeys.id)
        static let localIdentifier = Column(CodingKeys.localIdentifier)
        static let creationDate = Column(CodingKeys.creationDate)
        static let modificationDate = Column(CodingKeys.modificationDate)
        static let mediaType = Column(CodingKeys.mediaType)
        static let mediaSubtypes = Column(CodingKeys.mediaSubtypes)
        static let pixelWidth = Column(CodingKeys.pixelWidth)
        static let pixelHeight = Column(CodingKeys.pixelHeight)
        static let duration = Column(CodingKeys.duration)
        static let assetType = Column(CodingKeys.assetType)
        static let fileSize = Column(CodingKeys.fileSize)
        static let perceptualHash = Column(CodingKeys.perceptualHash)
        static let featurePrintData = Column(CodingKeys.featurePrintData)
        static let pHashDCT = Column(CodingKeys.pHashDCT)
        static let description = Column(CodingKeys.description)
        static let isFavorite = Column(CodingKeys.isFavorite)
        static let indexedAt = Column(CodingKeys.indexedAt)
        static let needsReindex = Column(CodingKeys.needsReindex)
    }
    
    // Relationship to tags through AssetTag
    static let assetTags = hasMany(AssetTag.self)
    static let tags = hasMany(Tag.self, through: assetTags, using: AssetTag.tag)
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
